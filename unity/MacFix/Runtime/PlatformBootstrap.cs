using System;
using System.Text;
using Ro3.MacRuntime.Video;
using UnityEngine;

namespace Ro3.MacRuntime
{
    /// <summary>
    /// Early boot initializer for the macOS runtime compatibility layer.
    /// </summary>
    public static class PlatformBootstrap
    {
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void Init()
        {
            MacRuntimeHost.EnsureInstalled();
            RuntimeLog.Info("installed v4 (layered) logDir=" + RuntimeConfig.LogDir + " diag=" + RuntimeConfig.DiagEnabled);

            CheckEncoding936();
            CheckMonoVtables();
            InitInputAndVideo();
        }

        static void CheckEncoding936()
        {
            try
            {
                var cp936 = Encoding.GetEncoding(936);
                RuntimeLog.Info("selfcheck cp936=" + cp936.GetType().FullName + " web=" + cp936.WebName);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("selfcheck cp936 FAIL: " + ex);
            }
        }

        static void CheckMonoVtables()
        {
            try
            {
                var oc = Type.GetType("Obf_H.Obf_OC, Assembly-CSharp");
                var acore = Type.GetType("HL.Windows.AcorePlugin, HL");
                bool ocOk = oc != null && oc.GetMethods().Length > 0;
                bool acoreOk = acore != null && acore.GetMethods().Length > 0;
                RuntimeLog.Info("selfcheck vtable oc=" + ocOk + " acore=" + acoreOk);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("selfcheck vtable FAIL: " + ex);
            }
        }

        static void InitInputAndVideo()
        {
            try
            {
                Input.imeCompositionMode = IMECompositionMode.Auto;
                var av = AVProMetalBridge.Initialize();
                RuntimeLog.Info("selfcheck p4 screen=" + Screen.width + "x" + Screen.height
                    + " display=" + Display.main.renderingWidth + "x" + Display.main.renderingHeight
                    + " sys=" + Display.main.systemWidth + "x" + Display.main.systemHeight
                    + " dpi=" + Screen.dpi.ToString("F1")
                    + " full=" + Screen.fullScreen + " mode=" + Screen.fullScreenMode
                    + " imeMode=" + Input.imeCompositionMode
                    + " audioDisabled=" + AudioSettings.speakerMode
                    + " avpro=" + av.Version + " avproMetal=" + av.MetalSummary);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("selfcheck p4 FAIL: " + ex);
            }
        }
    }
}
