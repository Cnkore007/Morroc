#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern const char *GetPluginVersion(void);
extern const char *GetPlayerDescription(void *instance);
extern bool Init(bool linearColorSpace);
extern void Deinit(void);
extern void *BeginOpenSource(void *instance, int videoApi, int audioOutput,
                             bool useHardwareDecoding, bool generateTextureMips,
                             bool hintAlphaChannel, bool useLowLatency, bool use10BitTextures,
                             const uint16_t *forceAudioOutputDeviceName, int unitySampleRate,
                             void **preferredFilter, uint32_t numFilters, int audio360ChannelMode);
extern void *EndOpenSource(void *instance, const uint16_t *pathW);
extern void CloseSource(void *instance);
extern bool HasVideo(void *instance);
extern bool HasAudio(void *instance);
extern bool CanPlay(void *instance);
extern int GetWidth(void *instance);
extern int GetHeight(void *instance);
extern float GetFrameRate(void *instance);
extern double GetDuration(void *instance);
extern int GetLastErrorCode(void *instance);
extern void SetMuted(void *instance, bool muted);
extern void Play(void *instance);
extern void Pause(void *instance);
extern void Update(void *instance);
extern int GetTextureFrameCount(void *instance);
extern void *GetTexturePointer(void *instance);
extern bool RO3AVPro_AttachDefaultMetalDevice(void);
extern bool RO3AVPro_IsMetalReady(void);
extern const char *RO3AVPro_GetMetalSource(void);
extern bool RO3AVPro_GetMetalTextureInfo(void *instance, int *outWidth, int *outHeight, int *outPixelFormat);
extern int RO3AVPro_CopyLatestBGRAFrame(void *instance, uint8_t *dst, int dstBytes);

static uint16_t *utf8_to_utf16le(const char *s) {
    CFStringRef cs = CFStringCreateWithCString(NULL, s, kCFStringEncodingUTF8);
    if (!cs) return NULL;
    CFIndex n = CFStringGetLength(cs);
    uint16_t *w = (uint16_t *)calloc((size_t)n + 1, sizeof(uint16_t));
    CFStringGetCharacters(cs, CFRangeMake(0, n), (UniChar *)w);
    CFRelease(cs);
    return w;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s <video.mp4>\n", argv[0]);
        return 2;
    }
    if (!Init(false)) {
        fprintf(stderr, "Init failed\n");
        return 1;
    }
    printf("version=%s desc=%s\n", GetPluginVersion(), GetPlayerDescription(NULL));
    bool metalOk = RO3AVPro_AttachDefaultMetalDevice();
    printf("metalReady=%d source=%s\n", metalOk ? 1 : 0, RO3AVPro_GetMetalSource());
    void *inst = BeginOpenSource(NULL, 0, 0, true, false, false, false, false, NULL, 48000, NULL, 0, 0);
    uint16_t *wp = utf8_to_utf16le(argv[1]);
    EndOpenSource(inst, wp);
    free(wp);

    int w = GetWidth(inst), h = GetHeight(inst);
    printf("err=%d hasVideo=%d hasAudio=%d canPlay=%d size=%dx%d fps=%.2f dur=%.2fs\n",
           GetLastErrorCode(inst), HasVideo(inst), HasAudio(inst), CanPlay(inst),
           w, h, GetFrameRate(inst), GetDuration(inst));
    if (!CanPlay(inst) || w <= 0 || h <= 0) {
        CloseSource(inst);
        Deinit();
        return 1;
    }

    SetMuted(inst, true);
    Play(inst);
    for (int i = 0; i < 60 && GetTextureFrameCount(inst) == 0; i++) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        Update(inst);
    }
    Pause(inst);

    int frames = GetTextureFrameCount(inst);
    void *mtlPtr = GetTexturePointer(inst);
    int tw = 0, th = 0, tfmt = 0;
    bool hasMtlInfo = RO3AVPro_GetMetalTextureInfo(inst, &tw, &th, &tfmt);
    int bytes = w * h * 4;
    uint8_t *buf = (uint8_t *)calloc(1, bytes);
    int copied = RO3AVPro_CopyLatestBGRAFrame(inst, buf, bytes);
    long long sum = 0;
    for (int i = 0; i < copied; i += 97) sum += buf[i];
    printf("decodedFrames=%d copiedBytes=%d sampleSum=%lld mtlPtr=%p mtlInfo=%d(%dx%d fmt=%d)\n",
           frames, copied, sum, mtlPtr, hasMtlInfo ? 1 : 0, tw, th, tfmt);
    free(buf);

    CloseSource(inst);
    Deinit();
    return (frames > 0 && copied > 0 && sum > 0 && mtlPtr != NULL && hasMtlInfo && tw == w && th == h && tfmt == 80) ? 0 : 1;
}
