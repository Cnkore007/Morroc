using System;
using System.Collections;
using System.IO;
using Ro3.MacRuntime.Video;
using UnityEngine;

namespace Ro3.MacRuntime.Diagnostics
{
    /// <summary>
    /// Flag-triggered end-to-end AVFoundation/Metal and MediaPlayer verification coroutines.
    /// </summary>
    public sealed class VideoDiagnostics
    {
        readonly MonoBehaviour _runner;

        public VideoDiagnostics(MonoBehaviour runner)
        {
            _runner = runner;
        }

        public void TickFlags()
        {
            try
            {
                string vtFlag = Path.Combine(RuntimeConfig.LogDir, "videotest.flag");
                if (File.Exists(vtFlag))
                {
                    File.Delete(vtFlag);
                    _runner.StartCoroutine(RunVideoMetalTest());
                }

                string mtFlag = Path.Combine(RuntimeConfig.LogDir, "mediatest.flag");
                if (File.Exists(mtFlag))
                {
                    File.Delete(mtFlag);
                    _runner.StartCoroutine(RunMediaPlayerTest());
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("p4-video-unity " + ex);
            }
        }

        IEnumerator RunVideoMetalTest()
        {
            IntPtr inst = IntPtr.Zero;
            try
            {
                string vPath = Path.Combine(Application.streamingAssetsPath, "VFS/Videos/pulongdelaCG.mp4");
                inst = AVProNative.BeginOpenSource(IntPtr.Zero, 0, 0, true, false, false, false, false, IntPtr.Zero, 48000, IntPtr.Zero, 0, 0);
                AVProNative.EndOpenSource(inst, vPath);
                AVProNative.SetMuted(inst, true);
                AVProNative.Play(inst);
            }
            catch (Exception vex)
            {
                RuntimeLog.Error("p4-video-unity open " + vex);
                if (inst != IntPtr.Zero) try { AVProNative.CloseSource(inst); } catch { }
                yield break;
            }

            float deadline = Time.realtimeSinceStartup + 6f;
            IntPtr mtlPtr = IntPtr.Zero;
            int vw = 0, vh = 0, frames = 0;
            double vdur = 0;
            while (Time.realtimeSinceStartup < deadline)
            {
                yield return null;
                try
                {
                    AVProNative.Update(inst);
                    vw = AVProNative.GetWidth(inst);
                    vh = AVProNative.GetHeight(inst);
                    vdur = AVProNative.GetDuration(inst);
                    frames = AVProNative.GetTextureFrameCount(inst);
                    mtlPtr = AVProNative.GetTexturePointer(inst);
                    if (mtlPtr != IntPtr.Zero && vw > 0 && vh > 0 && frames >= 2) break;
                }
                catch (Exception uex)
                {
                    RuntimeLog.Error("p4-video-unity update " + uex);
                    break;
                }
            }

            try
            {
                AVProNative.Pause(inst);
                if (mtlPtr != IntPtr.Zero && vw > 0 && vh > 0)
                {
                    var extTex = Texture2D.CreateExternalTexture(vw, vh, TextureFormat.BGRA32, false, false, mtlPtr);
                    SaveFlippedFrame(extTex, true, "p4-video-frame.png", out float mean, out string outPng);
                    RuntimeLog.Info("p4-video-unity size=" + vw + "x" + vh + " dur=" + vdur.ToString("F2")
                        + " mtlPtr=" + mtlPtr + " frames=" + frames + " mean=" + mean.ToString("F2") + " out=" + outPng);
                    UnityEngine.Object.Destroy(extTex);
                }
                else
                {
                    RuntimeLog.Warn("p4-video-unity no frame mtlPtr=" + mtlPtr + " size=" + vw + "x" + vh + " frames=" + frames + " dur=" + vdur.ToString("F2"));
                }
            }
            catch (Exception bex)
            {
                RuntimeLog.Error("p4-video-unity blit " + bex);
            }
            finally
            {
                if (inst != IntPtr.Zero) try { AVProNative.CloseSource(inst); } catch { }
            }
        }

        IEnumerator RunMediaPlayerTest()
        {
            GameObject host = null;
            Component mp = null;
            object texProd = null;
            try
            {
                Type mpType = null, mptType = null;
                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    if (mpType == null) mpType = asm.GetType("RenderHeads.Media.AVProVideo.MediaPlayer");
                    if (mptType == null) mptType = asm.GetType("RenderHeads.Media.AVProVideo.MediaPathType");
                }
                if (mpType == null || mptType == null)
                {
                    RuntimeLog.Warn("p4-mediaplayer type missing mp=" + (mpType != null) + " mpt=" + (mptType != null));
                    yield break;
                }

                string vPath = Path.Combine(Application.streamingAssetsPath, "VFS/Videos/pulongdelaCG.mp4");
                host = new GameObject("MacMediaPlayerTest");
                mp = host.AddComponent(mpType);
                var openM = mpType.GetMethod("OpenMedia", new[] { mptType, typeof(string), typeof(bool) });
                var absVal = Enum.Parse(mptType, "AbsolutePathOrURL");
                bool opened = (bool)openM.Invoke(mp, new object[] { absVal, vPath, true });
                object ctrl = mpType.GetProperty("Control")?.GetValue(mp, null);
                texProd = mpType.GetProperty("TextureProducer")?.GetValue(mp, null);
                ctrl?.GetType().GetMethod("MuteAudio", new[] { typeof(bool) })?.Invoke(ctrl, new object[] { true });

                RuntimeLog.Info("p4-mediaplayer opened=" + opened + " ctrl=" + (ctrl != null) + " texProd=" + (texProd != null));
                if (!opened || texProd == null) { UnityEngine.Object.Destroy(host); yield break; }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("p4-mediaplayer init " + ex);
                if (host != null) UnityEngine.Object.Destroy(host);
                yield break;
            }

            float deadline = Time.realtimeSinceStartup + 8f;
            Texture tex = null;
            int frames = 0;
            bool flip = false;
            var getTexM = texProd.GetType().GetMethod("GetTexture", new[] { typeof(int) });
            var getFramesM = texProd.GetType().GetMethod("GetTextureFrameCount", Type.EmptyTypes);
            var reqFlipM = texProd.GetType().GetMethod("RequiresVerticalFlip", Type.EmptyTypes);

            while (Time.realtimeSinceStartup < deadline)
            {
                yield return null;
                try
                {
                    tex = getTexM?.Invoke(texProd, new object[] { 0 }) as Texture;
                    if (getFramesM != null) frames = (int)getFramesM.Invoke(texProd, null);
                    if (reqFlipM != null) flip = (bool)reqFlipM.Invoke(texProd, null);
                    if (tex != null && frames >= 2) break;
                }
                catch (Exception uex)
                {
                    RuntimeLog.Error("p4-mediaplayer poll " + uex);
                    break;
                }
            }

            try
            {
                if (tex != null)
                {
                    SaveFlippedFrame(tex, flip, "p4-mediaplayer-frame.png", out float mean, out string outPng);
                    RuntimeLog.Info("p4-mediaplayer size=" + tex.width + "x" + tex.height + " frames=" + frames
                        + " flip=" + flip + " mean=" + mean.ToString("F2") + " out=" + outPng);
                }
                else
                {
                    RuntimeLog.Warn("p4-mediaplayer no texture frames=" + frames);
                }
            }
            catch (Exception bex)
            {
                RuntimeLog.Error("p4-mediaplayer blit " + bex);
            }
            finally
            {
                try { mp?.GetType().GetMethod("CloseMedia", Type.EmptyTypes)?.Invoke(mp, null); } catch { }
                if (host != null) UnityEngine.Object.Destroy(host);
            }
        }

        static void SaveFlippedFrame(Texture src, bool flip, string filename, out float mean, out string outPath)
        {
            var vrt = RenderTexture.GetTemporary(640, 262, 0, RenderTextureFormat.ARGB32);
            if (flip) Graphics.Blit(src, vrt, new Vector2(1f, -1f), new Vector2(0f, 1f));
            else Graphics.Blit(src, vrt);

            var prev = RenderTexture.active;
            RenderTexture.active = vrt;
            var shot = new Texture2D(640, 262, TextureFormat.RGB24, false);
            shot.ReadPixels(new Rect(0, 0, 640, 262), 0, 0);
            shot.Apply();

            outPath = Path.Combine(RuntimeConfig.LogDir, filename);
            File.WriteAllBytes(outPath, shot.EncodeToPNG());
            var px = shot.GetPixels32();
            double sum = 0;
            foreach (var c in px) sum += (c.r + c.g + c.b) / 3.0;
            mean = (float)(sum / px.Length);

            UnityEngine.Object.Destroy(shot);
            RenderTexture.active = prev;
            RenderTexture.ReleaseTemporary(vrt);
        }
    }
}
