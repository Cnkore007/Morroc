using System;
using System.IO;
using UnityEngine;

namespace Ro3.MacRuntime
{
    public static class RuntimeConfig
    {
        static string _logDirCached;

        public static bool DiagEnabled =>
            Environment.GetEnvironmentVariable("RO3_DIAG") == "1";

        public static bool Line1LogEnabled =>
            DiagEnabled || Environment.GetEnvironmentVariable("RO3_LINE1_LOG") == "1";

        public static bool LockWindowEnabled
        {
            get
            {
                string raw = Environment.GetEnvironmentVariable("RO3_LOCK_WINDOW");
                if (raw == "1") return true;
                if (raw == "0") return false;
                return DiagEnabled;
            }
        }

        public static string LogDir
        {
            get
            {
                if (!string.IsNullOrEmpty(_logDirCached)) return _logDirCached;
                string env = Environment.GetEnvironmentVariable("RO3_LOG_DIR");
                _logDirCached = !string.IsNullOrEmpty(env)
                    ? env
                    : Path.Combine(Application.persistentDataPath, "logs");
                try { Directory.CreateDirectory(_logDirCached); } catch { }
                return _logDirCached;
            }
        }

        public static string GoPath(GameObject go)
        {
            if (go == null) return "<null>";
            string p = go.name;
            Transform t = go.transform.parent;
            int depth = 0;
            while (t != null && depth++ < 8)
            {
                p = t.name + "/" + p;
                t = t.parent;
            }
            return go.scene.name + ":" + p;
        }
    }

    public static class RuntimeLog
    {
        const string Tag = "[MacPlatformFix] ";

        public static void Info(string message) => Debug.Log(Tag + message);
        public static void Warn(string message) => Debug.LogWarning(Tag + message);
        public static void Error(string message) => Debug.LogError(Tag + message);
    }
}
