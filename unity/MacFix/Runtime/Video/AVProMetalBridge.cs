using System;
using System.Reflection;
using UnityEngine;

namespace Ro3.MacRuntime.Video
{
    /// <summary>
    /// Initializes the macOS AVFoundation/Metal plugin and unlocks AVProVideo's WindowsMediaPlayer
    /// wrapper, which otherwise hard-rejects GraphicsDeviceType.Metal and falls back to NullMediaPlayer.
    /// </summary>
    public static class AVProMetalBridge
    {
        public readonly struct InitStatus
        {
            public readonly string Version;
            public readonly string MetalSummary;

            public InitStatus(string version, string metalSummary)
            {
                Version = version;
                MetalSummary = metalSummary;
            }
        }

        public static InitStatus Initialize()
        {
            string version = "err";
            string metal = "n/a";
            try
            {
                version = AVProNative.GetPluginVersionString();
                bool ready = AVProNative.IsMetalReady();
                string source = AVProNative.GetMetalSourceString();
                if (!ready)
                {
                    ready = AVProNative.AttachDefaultMetalDevice();
                    source = AVProNative.GetMetalSourceString();
                }
                metal = ready + "(" + source + ")";

                if (ready && AVProNative.Init(QualitySettings.activeColorSpace == ColorSpace.Linear))
                {
                    if (UnlockWindowsMediaPlayer(version))
                        metal += "+wmpUnlocked";
                }
            }
            catch (Exception ex)
            {
                version = "ex:" + ex.GetType().Name;
            }
            return new InitStatus(version, metal);
        }

        static bool UnlockWindowsMediaPlayer(string pluginVersion)
        {
            const BindingFlags StaticPrivate = BindingFlags.NonPublic | BindingFlags.Static;
            foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
            {
                var wmpType = asm.GetType("RenderHeads.Media.AVProVideo.WindowsMediaPlayer");
                if (wmpType == null) continue;
                wmpType.GetField("_isInitialised", StaticPrivate)?.SetValue(null, true);
                wmpType.GetField("_version", StaticPrivate)?.SetValue(null, pluginVersion);
                wmpType.GetField("_nativeFunction_UnityRenderEvent", StaticPrivate)?.SetValue(null, AVProNative.GetRenderEventFunc());
                return true;
            }
            return false;
        }
    }
}
