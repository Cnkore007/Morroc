using System;
using System.IO;
using System.Threading;
using UnityEngine;
using UnityEngine.Rendering;

namespace Ro3.MacRuntime.Diagnostics
{
    /// <summary>
    /// Diagnostic harness attached only when RO3_DIAG=1. Hosts heartbeat logging, flag-driven scene
    /// capture, video smoke tests, UI/renderer inspection, and optional window-size locking.
    /// Completely isolated in MacFix.Diagnostics so production builds never execute or even ship it.
    /// </summary>
    public sealed class MacDiagnosticsHost : MonoBehaviour
    {
        SceneInspector _inspector;
        MapCaptureHarness _mapCapture;
        VideoDiagnostics _videoDiag;

        volatile bool _stopping;
        Thread _heartbeatThread;
        float _nextDiagTick;
        float _nextShot;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void Init()
        {
            if (!RuntimeConfig.DiagEnabled) return;
            var host = MacRuntimeHost.EnsureInstalled();
            if (host.GetComponent<MacDiagnosticsHost>() == null)
                host.gameObject.AddComponent<MacDiagnosticsHost>();
        }

        void Awake()
        {
            _inspector = new SceneInspector();
            _mapCapture = new MapCaptureHarness(this, _inspector);
            _videoDiag = new VideoDiagnostics(this);

            RenderPipelineManager.beginCameraRendering += OnBeginCameraRendering;
            StartHeartbeat();
        }

        void StartHeartbeat()
        {
            string hbPath = Path.Combine(RuntimeConfig.LogDir, "heartbeat.log");
            _stopping = false;
            _heartbeatThread = new Thread(() =>
            {
                int last = -1;
                int same = 0;
                while (!_stopping)
                {
                    for (int i = 0; i < 50 && !_stopping; i++)
                        Thread.Sleep(100);
                    if (_stopping) break;
                    int f = MacRuntimeHost.FrameCount;
                    if (f == last) same++;
                    else { same = 0; last = f; }
                    try
                    {
                        File.AppendAllText(hbPath,
                            DateTime.Now.ToString("HH:mm:ss") + " frame=" + f
                            + " realtime=" + MacRuntimeHost.RealtimeSinceStartup
                            + " same=" + same + "\n");
                    }
                    catch { }
                }
            })
            {
                IsBackground = true,
                Name = "Ro3DiagHeartbeat",
            };
            _heartbeatThread.Start();
        }

        void OnApplicationQuit() => _stopping = true;

        void OnDestroy()
        {
            _stopping = true;
            RenderPipelineManager.beginCameraRendering -= OnBeginCameraRendering;
        }

        void OnBeginCameraRendering(ScriptableRenderContext ctx, Camera cam)
        {
            _mapCapture?.OnBeginCameraRendering(cam);
        }

        void LateUpdate()
        {
            _mapCapture?.LateUpdate();
        }

        void Update()
        {
            _inspector.LogClickHits();
            _inspector.TickInputDiag();
            _mapCapture.TickCapture();

            if (Time.realtimeSinceStartup >= _nextDiagTick)
            {
                _nextDiagTick = Time.realtimeSinceStartup + 0.5f;
                _mapCapture.TickFlags();
                _videoDiag.TickFlags();
                _inspector.Tick();
                _inspector.TickWorldDumpFlag();

                if (RuntimeConfig.LockWindowEnabled && (Screen.fullScreen || Screen.width != 1280 || Screen.height != 720))
                {
                    Screen.SetResolution(1280, 720, false);
                    RuntimeLog.Info("forced window 1280x720 was " + Screen.width + "x" + Screen.height + " fs=" + Screen.fullScreen);
                }
            }

            if (Time.realtimeSinceStartup > 20f && Time.realtimeSinceStartup > _nextShot)
            {
                _nextShot = Time.realtimeSinceStartup + 30f;
                try
                {
                    string path = Path.Combine(RuntimeConfig.LogDir, "shot.png");
                    ScreenCapture.CaptureScreenshot(path);
                    RuntimeLog.Info("screenshot -> " + path);
                }
                catch (Exception ex)
                {
                    RuntimeLog.Error("screenshot " + ex);
                }
            }
        }
    }
}
