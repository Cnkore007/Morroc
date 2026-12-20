#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "IUnityInterface.h"
#include "IUnityGraphicsMetal.h"

/*
 * Real macOS AVFoundation backend implementing the WindowsMediaPlayer+Native C ABI
 * expected by AVProVideo.Runtime.dll (P4), with zero-copy CVMetalTextureCache
 * bridging into Unity's Metal device (via UnityPluginLoad / IUnityGraphicsMetalV1).
 *
 * Provides native H.264/HEVC MP4 decoding (metadata, playback, seek, looping,
 * volume/mute, rate), zero-copy MTLTexture exposure via GetTexturePointer, and
 * CPU readback via RO3AVPro_CopyLatestBGRAFrame for automated tests.
 */

static NSString *utf16le_to_nsstring(const uint16_t *wstr) {
    if (!wstr) return nil;
    size_t len = 0;
    while (wstr[len] != 0 && len < 4096) len++;
    return [[NSString alloc] initWithBytes:wstr
                                    length:len * sizeof(uint16_t)
                                  encoding:NSUTF16LittleEndianStringEncoding];
}

typedef struct Ro3AvPlayerState {
    AVURLAsset *asset;
    AVPlayerItem *item;
    AVPlayer *player;
    AVPlayerItemVideoOutput *videoOutput;
    id endObserver;
    bool hasVideo;
    bool hasAudio;
    bool hasMetaData;
    bool canPlay;
    bool isPlaying;
    bool isFinished;
    bool isLooping;
    bool isMuted;
    bool isSeeking;
    int width;
    int height;
    float frameRate;
    float playbackRate;
    float volume;
    double duration;
    int lastErrorCode;
    long lastExtendedErrorCode;
    int frameCount;
    int64_t lastTimeStamp;
    CVPixelBufferRef latestPixelBuffer;
    CVMetalTextureRef latestCVMetalTexture;
    id<MTLTexture> latestMetalTexture;
    bool initialized;
} Ro3AvPlayerState;

static bool g_avpro_inited = false;
static id<MTLDevice> g_metalDevice = nil;
static CVMetalTextureCacheRef g_metalTexCache = NULL;
static const char *g_metalSource = "none";

static bool ro3_set_metal_device(id<MTLDevice> dev, const char *source) {
    if (!dev) return false;
    if (g_metalDevice == dev && g_metalTexCache != NULL) return true;
    if (g_metalTexCache) {
        CFRelease(g_metalTexCache);
        g_metalTexCache = NULL;
    }
    CVMetalTextureCacheRef cache = NULL;
    CVReturn r = CVMetalTextureCacheCreate(kCFAllocatorDefault, NULL, dev, NULL, &cache);
    if (r != kCVReturnSuccess || !cache) {
        return false;
    }
    g_metalDevice = dev;
    g_metalTexCache = cache;
    g_metalSource = source ? source : "unknown";
    return true;
}

UNITY_INTERFACE_EXPORT void UNITY_INTERFACE_API UnityPluginLoad(IUnityInterfaces *unityInterfaces) {
    if (!unityInterfaces) return;
    IUnityGraphicsMetalV1 *metalV1 = UNITY_GET_INTERFACE(unityInterfaces, IUnityGraphicsMetalV1);
    if (metalV1 && metalV1->MetalDevice) {
        ro3_set_metal_device(metalV1->MetalDevice(), "unity-metal-v1");
        return;
    }
    IUnityGraphicsMetal *metalLegacy = UNITY_GET_INTERFACE(unityInterfaces, IUnityGraphicsMetal);
    if (metalLegacy && metalLegacy->MetalDevice) {
        ro3_set_metal_device(metalLegacy->MetalDevice(), "unity-metal");
    }
}

UNITY_INTERFACE_EXPORT void UNITY_INTERFACE_API UnityPluginUnload(void) {
    if (g_metalTexCache) {
        CFRelease(g_metalTexCache);
        g_metalTexCache = NULL;
    }
    g_metalDevice = nil;
    g_metalSource = "none";
}

bool RO3AVPro_AttachMetalDevice(void *mtlDevice) {
    if (!mtlDevice) return false;
    return ro3_set_metal_device((__bridge id<MTLDevice>)mtlDevice, "attached");
}

bool RO3AVPro_AttachDefaultMetalDevice(void) {
    if (g_metalTexCache != NULL) return true;
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
    return ro3_set_metal_device(dev, "system-default");
}

bool RO3AVPro_IsMetalReady(void) { return g_metalTexCache != NULL; }
const char *RO3AVPro_GetMetalSource(void) { return g_metalSource; }

static void ro3_release_item(Ro3AvPlayerState *st) {
    if (!st) return;
    if (st->endObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:st->endObserver];
        st->endObserver = nil;
    }
    if (st->player) {
        [st->player pause];
        if (st->videoOutput && st->item) {
            [st->item removeOutput:st->videoOutput];
        }
        [st->player replaceCurrentItemWithPlayerItem:nil];
    }
    st->latestMetalTexture = nil;
    if (st->latestCVMetalTexture) {
        CFRelease(st->latestCVMetalTexture);
        st->latestCVMetalTexture = NULL;
    }
    if (st->latestPixelBuffer) {
        CVPixelBufferRelease(st->latestPixelBuffer);
        st->latestPixelBuffer = NULL;
    }
    st->videoOutput = nil;
    st->item = nil;
    st->asset = nil;
    st->hasVideo = false;
    st->hasAudio = false;
    st->hasMetaData = false;
    st->canPlay = false;
    st->isPlaying = false;
    st->isFinished = false;
    st->isSeeking = false;
    st->width = 0;
    st->height = 0;
    st->frameRate = 0.0f;
    st->duration = 0.0;
    st->frameCount = 0;
    st->lastTimeStamp = 0;
}

static Ro3AvPlayerState *ro3_alloc_state(void) {
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)calloc(1, sizeof(Ro3AvPlayerState));
    if (!st) return NULL;
    st->volume = 1.0f;
    st->playbackRate = 1.0f;
    st->initialized = true;
    return st;
}

static NSArray<AVAssetTrack *> *ro3_load_tracks_sync(AVAsset *asset, AVMediaType mediaType) {
    if (!asset) return @[];
    if (@available(macOS 13.0, *)) {
        __block NSArray<AVAssetTrack *> *result = nil;
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        [asset loadTracksWithMediaType:mediaType completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *error) {
            (void)error;
            result = tracks ?: @[];
            dispatch_semaphore_signal(sem);
        }];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        return result ?: @[];
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [asset tracksWithMediaType:mediaType] ?: @[];
#pragma clang diagnostic pop
}

static void ro3_load_url(Ro3AvPlayerState *st, NSURL *url) {
    if (!st || !url) {
        if (st) st->lastErrorCode = 1;
        return;
    }
    @autoreleasepool {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:@{
            AVURLAssetPreferPreciseDurationAndTimingKey: @YES
        }];
        if (!asset) {
            st->lastErrorCode = 2;
            return;
        }
        NSArray<AVAssetTrack *> *videoTracks = ro3_load_tracks_sync(asset, AVMediaTypeVideo);
        NSArray<AVAssetTrack *> *audioTracks = ro3_load_tracks_sync(asset, AVMediaTypeAudio);
        st->hasVideo = (videoTracks.count > 0);
        st->hasAudio = (audioTracks.count > 0);
        if (st->hasVideo) {
            AVAssetTrack *vt = videoTracks.firstObject;
            CGSize sz = CGSizeApplyAffineTransform(vt.naturalSize, vt.preferredTransform);
            st->width = (int)fabs(sz.width);
            st->height = (int)fabs(sz.height);
            st->frameRate = vt.nominalFrameRate;
        }
        CMTime dur = asset.duration;
        if (CMTIME_IS_NUMERIC(dur)) {
            double s = CMTimeGetSeconds(dur);
            if (isfinite(s) && s >= 0.0) st->duration = s;
        }

        NSDictionary *pbAttrs = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferMetalCompatibilityKey: @YES,
        };
        AVPlayerItemVideoOutput *out = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:pbAttrs];
        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
        [item addOutput:out];
        AVPlayer *player = st->player ? st->player : [AVPlayer playerWithPlayerItem:item];
        if (st->player) {
            [player replaceCurrentItemWithPlayerItem:item];
        }
        player.volume = st->volume;
        player.muted = st->isMuted;
        player.actionAtItemEnd = AVPlayerActionAtItemEndNone;

        st->asset = asset;
        st->item = item;
        st->videoOutput = out;
        st->player = player;
        st->hasMetaData = (st->hasVideo || st->hasAudio || st->duration > 0.0);
        st->canPlay = (st->hasVideo || st->hasAudio);
        st->lastErrorCode = st->canPlay ? 0 : 3;

        st->endObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                        object:item
                         queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        if (st->isLooping && st->player) {
                            [st->player seekToTime:kCMTimeZero];
                            [st->player play];
                            st->player.rate = st->playbackRate;
                        } else {
                            st->isFinished = true;
                            st->isPlaying = false;
                        }
                    }];
    }
}

const char *GetPluginVersion(void) { return "2.8.5-ro3-avfoundation"; }

const char *GetPlayerDescription(void *instance) {
    (void)instance;
    return "morroc-avfoundation";
}

bool Init(bool linearColorSpace) {
    (void)linearColorSpace;
    g_avpro_inited = true;
    return true;
}

void Deinit(void) {
    g_avpro_inited = false;
}

bool IsTrialVersion(void) { return false; }

void *BeginOpenSource(void *instance, int videoApi, int audioOutput,
                      bool useHardwareDecoding, bool generateTextureMips,
                      bool hintAlphaChannel, bool useLowLatency, bool use10BitTextures,
                      const uint16_t *forceAudioOutputDeviceName, int unitySampleRate,
                      void **preferredFilter, uint32_t numFilters, int audio360ChannelMode) {
    (void)videoApi; (void)audioOutput; (void)useHardwareDecoding;
    (void)generateTextureMips; (void)hintAlphaChannel; (void)useLowLatency;
    (void)use10BitTextures; (void)forceAudioOutputDeviceName; (void)unitySampleRate;
    (void)preferredFilter; (void)numFilters; (void)audio360ChannelMode;
    Ro3AvPlayerState *st = instance ? (Ro3AvPlayerState *)instance : ro3_alloc_state();
    if (!st) return NULL;
    ro3_release_item(st);
    st->lastErrorCode = 0;
    return st;
}

void *EndOpenSource(void *instance, const uint16_t *pathW) {
    if (!instance) return NULL;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    @autoreleasepool {
        NSString *path = utf16le_to_nsstring(pathW);
        if (!path || path.length == 0) {
            st->lastErrorCode = 1;
            return st;
        }
        NSURL *url = nil;
        if ([path hasPrefix:@"http://"] || [path hasPrefix:@"https://"] || [path hasPrefix:@"file://"]) {
            url = [NSURL URLWithString:path];
        } else {
            url = [NSURL fileURLWithPath:path];
        }
        ro3_load_url(st, url);
    }
    return st;
}

void CloseSource(void *instance) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    ro3_release_item(st);
}

void Play(void *instance) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->player) return;
    st->isFinished = false;
    st->isPlaying = true;
    [st->player play];
    st->player.rate = (st->playbackRate > 0.0f) ? st->playbackRate : 1.0f;
}

void Pause(void *instance) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->player) return;
    st->isPlaying = false;
    [st->player pause];
}

void SetMuted(void *instance, bool muted) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    st->isMuted = muted;
    if (st->player) st->player.muted = muted;
}

void SetVolume(void *instance, float volume) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    st->volume = fminf(fmaxf(volume, 0.0f), 1.0f);
    if (st->player) st->player.volume = st->volume;
}

void SetBalance(void *instance, float balance) { (void)instance; (void)balance; }

void SetLooping(void *instance, bool looping) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    st->isLooping = looping;
}

bool HasVideo(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->hasVideo : false;
}

bool HasAudio(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->hasAudio : false;
}

bool HasMetaData(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->hasMetaData : false;
}

bool CanPlay(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->canPlay : false;
}

int GetWidth(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->width : 0;
}

int GetHeight(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->height : 0;
}

float GetFrameRate(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->frameRate : 0.0f;
}

double GetDuration(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->duration : 0.0;
}

int GetLastErrorCode(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->lastErrorCode : 0;
}

long GetLastExtendedErrorCode(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->lastExtendedErrorCode : 0;
}

bool IsPlaybackStalled(void *instance) { (void)instance; return false; }
bool IsSeeking(void *instance) { return instance ? ((Ro3AvPlayerState *)instance)->isSeeking : false; }
bool IsPlaying(void *instance) { return instance ? ((Ro3AvPlayerState *)instance)->isPlaying : false; }
bool IsFinished(void *instance) { return instance ? ((Ro3AvPlayerState *)instance)->isFinished : false; }
bool IsBuffering(void *instance) { (void)instance; return false; }

double GetCurrentTime(void *instance) {
    if (!instance) return 0.0;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->player) return 0.0;
    CMTime t = [st->player currentTime];
    if (!CMTIME_IS_NUMERIC(t)) return 0.0;
    double s = CMTimeGetSeconds(t);
    return isfinite(s) ? s : 0.0;
}

void SetCurrentTime(void *instance, double timeSeconds, bool fast) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->player) return;
    CMTime target = CMTimeMakeWithSeconds(fmax(0.0, timeSeconds), 600);
    st->isSeeking = true;
    CMTime tol = fast ? CMTimeMakeWithSeconds(0.25, 600) : kCMTimeZero;
    [st->player seekToTime:target toleranceBefore:tol toleranceAfter:tol completionHandler:^(BOOL finished) {
        (void)finished;
        st->isSeeking = false;
    }];
}

float GetPlaybackRate(void *instance) {
    return instance ? ((Ro3AvPlayerState *)instance)->playbackRate : 0.0f;
}

void SetPlaybackRate(void *instance, float rate) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    st->playbackRate = rate;
    if (st->player && st->isPlaying) st->player.rate = rate;
}

void Update(void *instance) {
    if (!instance) return;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->videoOutput || !st->item) return;
    CMTime itemTime = [st->videoOutput itemTimeForHostTime:CACurrentMediaTime()];
    if (!CMTIME_IS_VALID(itemTime)) {
        itemTime = [st->item currentTime];
    }
    if (CMTIME_IS_VALID(itemTime) && [st->videoOutput hasNewPixelBufferForItemTime:itemTime]) {
        CMTime displayTime = kCMTimeInvalid;
        CVPixelBufferRef pb = [st->videoOutput copyPixelBufferForItemTime:itemTime itemTimeForDisplay:&displayTime];
        if (pb) {
            if (g_metalTexCache != NULL) {
                size_t pw = CVPixelBufferGetWidth(pb);
                size_t ph = CVPixelBufferGetHeight(pb);
                CVMetalTextureRef cvTex = NULL;
                CVReturn cvr = CVMetalTextureCacheCreateTextureFromImage(
                    kCFAllocatorDefault, g_metalTexCache, pb, NULL,
                    MTLPixelFormatBGRA8Unorm, pw, ph, 0, &cvTex);
                if (cvr == kCVReturnSuccess && cvTex) {
                    id<MTLTexture> mtlTex = CVMetalTextureGetTexture(cvTex);
                    st->latestMetalTexture = mtlTex;
                    if (st->latestCVMetalTexture) CFRelease(st->latestCVMetalTexture);
                    st->latestCVMetalTexture = cvTex;
                    CVMetalTextureCacheFlush(g_metalTexCache, 0);
                }
            }
            if (st->latestPixelBuffer) CVPixelBufferRelease(st->latestPixelBuffer);
            st->latestPixelBuffer = pb;
            st->frameCount++;
            if (CMTIME_IS_NUMERIC(displayTime)) {
                st->lastTimeStamp = (int64_t)(CMTimeGetSeconds(displayTime) * 10000000.0);
            }
        }
    }
}

void EndUpdate(void *instance) { (void)instance; }

/*
 * Helper for C# Texture2D upload bridge and standalone selftest.
 * Returns number of bytes copied, or 0 if no decoded frame is available yet.
 */
int RO3AVPro_CopyLatestBGRAFrame(void *instance, uint8_t *dst, int dstBytes) {
    if (!instance || !dst || dstBytes <= 0) return 0;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    CVPixelBufferRef pb = st->latestPixelBuffer;
    if (!pb) return 0;
    CVPixelBufferLockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
    size_t w = CVPixelBufferGetWidth(pb);
    size_t h = CVPixelBufferGetHeight(pb);
    size_t bpr = CVPixelBufferGetBytesPerRow(pb);
    size_t rowBytes = w * 4;
    size_t total = rowBytes * h;
    int copied = 0;
    if (total <= (size_t)dstBytes) {
        const uint8_t *src = (const uint8_t *)CVPixelBufferGetBaseAddress(pb);
        for (size_t y = 0; y < h; y++) {
            memcpy(dst + y * rowBytes, src + y * bpr, rowBytes);
        }
        copied = (int)total;
    }
    CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
    return copied;
}

static void UNITY_INTERFACE_API ro3_unity_render_event(int eventID) {
    (void)eventID;
}

bool RO3AVPro_GetMetalTextureInfo(void *instance, int *outWidth, int *outHeight, int *outPixelFormat) {
    if (!instance) return false;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    if (!st->latestMetalTexture) return false;
    if (outWidth) *outWidth = (int)st->latestMetalTexture.width;
    if (outHeight) *outHeight = (int)st->latestMetalTexture.height;
    if (outPixelFormat) *outPixelFormat = (int)st->latestMetalTexture.pixelFormat;
    return true;
}

/* Zero-copy id<MTLTexture> created via CVMetalTextureCache for Unity UpdateExternalTexture. */
void *GetTexturePointer(void *instance) {
    if (!instance) return NULL;
    Ro3AvPlayerState *st = (Ro3AvPlayerState *)instance;
    return (__bridge void *)st->latestMetalTexture;
}
int GetTextureFormat(void *instance) { (void)instance; return 0; }
bool IsTextureTopDown(void *instance) { (void)instance; return true; }
bool IsTextureSampleLinear(void *instance) { (void)instance; return false; }
int GetTextureFrameCount(void *instance) { return instance ? ((Ro3AvPlayerState *)instance)->frameCount : 0; }
int64_t GetTextureTimeStamp(void *instance) { return instance ? ((Ro3AvPlayerState *)instance)->lastTimeStamp : 0; }
float GetTexturePixelAspectRatio(void *instance) { (void)instance; return 1.0f; }
void *GetRenderEventFunc(void) { return (void *)&ro3_unity_render_event; }

/* Remaining Windows-specific / optional exports kept ABI-safe */
bool AddChunkToSourceBuffer(void) { return false; }
void EndOpenSourceFromBuffer(void) {}
void FlushFrameBuffering(void) {}
int GetAudioBufferedSampleCount(void) { return 0; }
int GetAudioChannelCount(void) { return 0; }
int GetAudioChannelMask(void) { return 0; }
bool GetBufferedFramesState(void) { return false; }
void *GetCurrentTextCue(void *instance) { (void)instance; return NULL; }
bool GetDecoderPerformance(void) { return false; }
int GetStereoPacking(void) { return 0; }
int GetTimeRanges(void) { return 0; }
int GetTrackCount(void) { return 0; }
bool GetTrackInfo(void) { return false; }
int GrabAudio(void) { return 0; }
bool IsChangedTextCue(void) { return false; }
bool IsChangedTracks(void) { return false; }
void *OpenSourceFromBuffer(void) { return NULL; }
void SetActiveTrack(void) {}
int SetAudioChannelMode(void) { return 0; }
void SetAudioDelayEnabled(void) {}
void SetAudioFocusEnabled(void) {}
void SetAudioFocusProps(void) {}
void SetAudioFocusRotation(void) {}
void SetCustomMovParserEnabled(void) {}
void SetDecoderHints(void) {}
void SetFacebookAudio360SupportEnabled(void) {}
void SetFrameBufferingEnabled(void) {}
void SetHapNotchLCEnabled(void) {}
void SetHeadOrientation(void) {}
void SetStereoDetectEnabled(void) {}
void SetTextTrackSupportEnabled(void) {}
void StartExtractFrame(void) {}
void *StartOpenSourceFromBuffer(void) { return NULL; }
void WaitForExtract(void) {}
void LockTextureFrame(void) {}
void ReleaseTextureFrame(void) {}
void UnlockTextureFrame(void) {}
