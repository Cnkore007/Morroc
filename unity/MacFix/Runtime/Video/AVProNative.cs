using System;
using System.Runtime.InteropServices;

namespace Ro3.MacRuntime.Video
{
    /// <summary>
    /// P/Invoke bindings for the universal macOS AVFoundation/Metal AVProVideo bridge (libAVProVideo.dylib).
    /// </summary>
    public static class AVProNative
    {
        const string LibName = "AVProVideo";

        [DllImport(LibName, EntryPoint = "GetPluginVersion")]
        public static extern IntPtr GetPluginVersion();

        [DllImport(LibName, EntryPoint = "Init")]
        [return: MarshalAs(UnmanagedType.I1)]
        public static extern bool Init([MarshalAs(UnmanagedType.I1)] bool linearColorSpace);

        [DllImport(LibName, EntryPoint = "GetRenderEventFunc")]
        public static extern IntPtr GetRenderEventFunc();

        [DllImport(LibName, EntryPoint = "RO3AVPro_IsMetalReady")]
        [return: MarshalAs(UnmanagedType.I1)]
        public static extern bool IsMetalReady();

        [DllImport(LibName, EntryPoint = "RO3AVPro_GetMetalSource")]
        public static extern IntPtr GetMetalSource();

        [DllImport(LibName, EntryPoint = "RO3AVPro_AttachDefaultMetalDevice")]
        [return: MarshalAs(UnmanagedType.I1)]
        public static extern bool AttachDefaultMetalDevice();

        [DllImport(LibName, EntryPoint = "BeginOpenSource")]
        public static extern IntPtr BeginOpenSource(
            IntPtr instance, int videoApi, int audioOutput,
            [MarshalAs(UnmanagedType.I1)] bool hw,
            [MarshalAs(UnmanagedType.I1)] bool mips,
            [MarshalAs(UnmanagedType.I1)] bool alpha,
            [MarshalAs(UnmanagedType.I1)] bool lowLat,
            [MarshalAs(UnmanagedType.I1)] bool tenBit,
            IntPtr devName, int sampleRate, IntPtr filters, uint numFilters, int chMode);

        [DllImport(LibName, EntryPoint = "EndOpenSource", CharSet = CharSet.Unicode)]
        public static extern IntPtr EndOpenSource(IntPtr instance, string path);

        [DllImport(LibName, EntryPoint = "CloseSource")]
        public static extern void CloseSource(IntPtr instance);

        [DllImport(LibName, EntryPoint = "Play")]
        public static extern void Play(IntPtr instance);

        [DllImport(LibName, EntryPoint = "Pause")]
        public static extern void Pause(IntPtr instance);

        [DllImport(LibName, EntryPoint = "SetMuted")]
        public static extern void SetMuted(IntPtr instance, [MarshalAs(UnmanagedType.I1)] bool muted);

        [DllImport(LibName, EntryPoint = "Update")]
        public static extern void Update(IntPtr instance);

        [DllImport(LibName, EntryPoint = "GetWidth")]
        public static extern int GetWidth(IntPtr instance);

        [DllImport(LibName, EntryPoint = "GetHeight")]
        public static extern int GetHeight(IntPtr instance);

        [DllImport(LibName, EntryPoint = "GetDuration")]
        public static extern double GetDuration(IntPtr instance);

        [DllImport(LibName, EntryPoint = "GetTexturePointer")]
        public static extern IntPtr GetTexturePointer(IntPtr instance);

        [DllImport(LibName, EntryPoint = "GetTextureFrameCount")]
        public static extern int GetTextureFrameCount(IntPtr instance);

        public static string GetPluginVersionString()
        {
            IntPtr p = GetPluginVersion();
            return p == IntPtr.Zero ? "null" : Marshal.PtrToStringAnsi(p);
        }

        public static string GetMetalSourceString()
        {
            IntPtr p = GetMetalSource();
            return p == IntPtr.Zero ? "null" : Marshal.PtrToStringAnsi(p);
        }
    }
}
