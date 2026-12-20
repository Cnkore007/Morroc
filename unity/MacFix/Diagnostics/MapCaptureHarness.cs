using System;
using System.Collections;
using System.IO;
using System.Reflection;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace Ro3.MacRuntime.Diagnostics
{
    /// <summary>
    /// Diagnostic scene loader and overview camera capture harness driven by loadmap.flag / activate.flag.
    /// Used by scripts/verify_p1.py without injecting login credentials.
    /// </summary>
    public sealed class MapCaptureHarness
    {
        readonly MonoBehaviour _runner;
        readonly SceneInspector _inspector;

        bool _mapCamDone;
        float _mapCamAt;
        float _mapShotAt;
        bool _mapShotDone;
        bool _holdMapCam;
        Vector3 _mapCamPos;
        Vector3 _mapCamLookAt;
        Camera _mapCamTarget;

        public MapCaptureHarness(MonoBehaviour runner, SceneInspector inspector)
        {
            _runner = runner;
            _inspector = inspector;
        }

        public void OnBeginCameraRendering(Camera cam)
        {
            if (_holdMapCam && _mapCamTarget != null && cam == _mapCamTarget)
                ApplyMapCameraPose();
        }

        public void LateUpdate()
        {
            if (_holdMapCam && _mapCamTarget != null)
                ApplyMapCameraPose();
        }

        public void TickFlags()
        {
            TryLoadMap();
            SetupMapCamera();
            TryActivateScene();
        }

        public void TickCapture()
        {
            CaptureMapShot();
        }

        void ApplyMapCameraPose()
        {
            _mapCamTarget.transform.position = _mapCamPos;
            _mapCamTarget.transform.LookAt(_mapCamLookAt);
            _mapCamTarget.fieldOfView = 50f;
            _mapCamTarget.nearClipPlane = 0.5f;
            _mapCamTarget.farClipPlane = 2500f;
        }

        void TryLoadMap()
        {
            try
            {
                string flag = Path.Combine(RuntimeConfig.LogDir, "loadmap.flag");
                if (!File.Exists(flag)) return;
                string scene = File.ReadAllText(flag).Trim();
                File.Delete(flag);
                RuntimeLog.Info("loadmap request " + scene);

                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    var t = asm.GetType("HappyEngine.Runtime.NewRuntimeSystem.NewResourceManager");
                    if (t == null) continue;
                    object inst = FindSingleton(t);
                    RuntimeLog.Info("NewResourceManager inst=" + (inst == null ? "null" : inst.GetType().Name));
                    if (inst == null) return;

                    var m = t.GetMethod("AsyncLoadAsset", new[] { typeof(string) });
                    var handle = m?.Invoke(inst, new object[] { scene + ".unity" });
                    RuntimeLog.Info("AsyncLoadAsset invoked handle=" + handle);
                    if (!scene.Contains("creator"))
                        _mapCamAt = Time.realtimeSinceStartup + 15f;
                    return;
                }
                RuntimeLog.Error("NewResourceManager type not found");
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("loadmap " + ex);
            }
        }

        static object FindSingleton(Type t)
        {
            for (var bt = t; bt != null; bt = bt.BaseType)
            {
                foreach (var pr in bt.GetProperties(BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.DeclaredOnly))
                {
                    if (pr.PropertyType == t || t.IsAssignableFrom(pr.PropertyType))
                    {
                        try
                        {
                            var val = pr.GetValue(null, null);
                            if (val != null) return val;
                        }
                        catch { }
                    }
                }
                foreach (var fi in bt.GetFields(BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.DeclaredOnly))
                {
                    if (fi.FieldType == t || t.IsAssignableFrom(fi.FieldType))
                    {
                        var val = fi.GetValue(null);
                        if (val != null) return val;
                    }
                }
            }
            return null;
        }

        void TryActivateScene()
        {
            try
            {
                string flag = Path.Combine(RuntimeConfig.LogDir, "activate.flag");
                if (!File.Exists(flag)) return;
                string want = File.ReadAllText(flag).Trim();
                File.Delete(flag);
                bool deep = want.StartsWith("deep:");
                string wantName = deep ? want.Substring(5) : want;

                for (int i = 0; i < SceneManager.sceneCount; i++)
                {
                    var sc = SceneManager.GetSceneAt(i);
                    RuntimeLog.Info("activate-check scene " + i + " " + sc.name + " loaded=" + sc.isLoaded + " roots=" + sc.rootCount);
                    if (!sc.name.Contains(wantName)) continue;
                    SceneManager.SetActiveScene(sc);
                    foreach (var root in sc.GetRootGameObjects())
                    {
                        RuntimeLog.Info("activate root " + root.name + " wasActive=" + root.activeSelf
                            + " children=" + root.transform.childCount
                            + " renderers=" + root.GetComponentsInChildren<Renderer>(true).Length
                            + " deep=" + deep);
                        root.SetActive(true);
                        if (deep)
                        {
                            foreach (var tr in root.GetComponentsInChildren<Transform>(true))
                                if (!tr.gameObject.activeSelf) tr.gameObject.SetActive(true);
                            foreach (var r in root.GetComponentsInChildren<Renderer>(true))
                                if (!r.gameObject.name.Contains("VideoScreen")) r.enabled = true;
                        }
                    }
                }

                if (deep)
                {
                    foreach (var canvas in Resources.FindObjectsOfTypeAll<Canvas>())
                    {
                        if (canvas != null && canvas.gameObject.activeInHierarchy)
                        {
                            canvas.gameObject.SetActive(false);
                            RuntimeLog.Info("deep-activate hid canvas " + RuntimeConfig.GoPath(canvas.gameObject));
                        }
                    }
                }

                foreach (var cam in Resources.FindObjectsOfTypeAll<Camera>())
                {
                    if (cam != null && cam.gameObject.activeInHierarchy)
                    {
                        RuntimeLog.Info("camera active " + RuntimeConfig.GoPath(cam.gameObject)
                            + " pos=" + cam.transform.position + " rot=" + cam.transform.eulerAngles
                            + " depth=" + cam.depth + " fov=" + cam.fieldOfView);
                    }
                }

                _inspector.ResetSignatures();
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("activate " + ex);
            }
        }

        void SetupMapCamera()
        {
            try
            {
                if (_mapCamAt == 0f || Time.realtimeSinceStartup < _mapCamAt || _mapCamDone) return;
                _mapCamDone = true;

                var host = MacRuntimeHost.Instance;
                host.ShaderPatcher.ScanMaterials();

                Vector3 terrainOrigin = Vector3.zero;
                bool hasTerrainOrigin = false;
                for (int i = 0; i < SceneManager.sceneCount; i++)
                {
                    var sc = SceneManager.GetSceneAt(i);
                    RuntimeLog.Info("scene " + i + " " + sc.name + " loaded=" + sc.isLoaded + " roots=" + sc.rootCount);
                    if (sc.name.StartsWith("sc_prt_") || sc.name.StartsWith("sc_fild"))
                    {
                        SceneManager.SetActiveScene(sc);
                        foreach (var root in sc.GetRootGameObjects())
                        {
                            RuntimeLog.Info("maproot " + root.name + " children=" + root.transform.childCount
                                + " renderers=" + root.GetComponentsInChildren<Renderer>(true).Length
                                + " pos=" + root.transform.position);
                            if (root.name == sc.name && !hasTerrainOrigin)
                            {
                                terrainOrigin = root.transform.position;
                                hasTerrainOrigin = true;
                            }
                        }
                    }
                }

                _inspector.LogTerrainDiagnostics("setup");
                host.WorldPatcher.RefreshTerrains(out Vector3 mgrOrigin, out Vector3 terrainSize, out bool hasMgrOrigin, force: true);
                if (hasMgrOrigin)
                {
                    terrainOrigin = mgrOrigin;
                    hasTerrainOrigin = true;
                }

                foreach (var canvas in Resources.FindObjectsOfTypeAll<Canvas>())
                {
                    if (canvas != null && canvas.gameObject.activeInHierarchy)
                    {
                        RuntimeLog.Info("hid canvas " + RuntimeConfig.GoPath(canvas.gameObject));
                        canvas.gameObject.SetActive(false);
                    }
                }

                Vector3 center = hasTerrainOrigin
                    ? terrainOrigin + (terrainSize.x > 1f ? new Vector3(terrainSize.x * 0.5f, 15f, terrainSize.z * 0.5f) : new Vector3(0f, 5f, 0f))
                    : new Vector3(202f, 10f, 202f);
                Vector3 camPos = center + new Vector3(-20f, 38f, -120f);
                Vector3 lookAt = center + new Vector3(15f, 12f, 120f);

                Camera target = Camera.main;
                if (target == null)
                {
                    var go = new GameObject("MacMapCam");
                    go.tag = "MainCamera";
                    target = go.AddComponent<Camera>();
                }

                foreach (var cam in Resources.FindObjectsOfTypeAll<Camera>())
                {
                    if (cam == null) continue;
                    RuntimeLog.Info("camera " + cam.gameObject.name + " scene=" + cam.gameObject.scene.name
                        + " pos=" + cam.transform.position + " enabled=" + cam.enabled
                        + " depth=" + cam.depth + " mask=" + cam.cullingMask + " clear=" + cam.clearFlags
                        + " rt=" + (cam.targetTexture == null ? "null" : cam.targetTexture.name) + " tag=" + cam.tag);
                    if (cam != target && cam.enabled && (cam.gameObject.name == "UI Camera" || cam.gameObject.name == "BakingCamera" || cam.gameObject.scene.name == "sc_creator_002"))
                    {
                        cam.enabled = false;
                        RuntimeLog.Info("disabled extra cam " + RuntimeConfig.GoPath(cam.gameObject));
                    }
                }

                target.enabled = true;
                target.clearFlags = CameraClearFlags.Skybox;
                target.cullingMask = ~0;
                target.targetTexture = null;
                target.fieldOfView = 50f;
                target.nearClipPlane = 0.5f;
                target.transform.position = camPos;
                target.transform.LookAt(lookAt);
                target.farClipPlane = 2500f;
                target.depth = 100f;

                host.ShaderPatcher.PatchColliderBakeComputeShader();
                _mapCamPos = camPos;
                _mapCamLookAt = lookAt;
                _holdMapCam = true;
                _mapCamTarget = target;
                _mapShotAt = Time.realtimeSinceStartup + 4f;

                RuntimeLog.Info("map camera created name=" + target.gameObject.name
                    + " pos=" + camPos + " lookAt=" + lookAt
                    + " fov=" + target.fieldOfView + " near=" + target.nearClipPlane
                    + " far=" + target.farClipPlane + " tSize=" + terrainSize);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("mapcam " + ex);
            }
        }

        void CaptureMapShot()
        {
            if (_mapShotAt == 0f || Time.realtimeSinceStartup < _mapShotAt || _mapShotDone) return;
            _mapShotDone = true;
            try
            {
                var host = MacRuntimeHost.Instance;
                host.ShaderPatcher.ScanMaterials();
                host.WorldPatcher.RepairGrassMaterials();
                _inspector.LogTerrainDiagnostics("shot");
                _inspector.LogGrassDiagnostics();

                foreach (var canvas in Resources.FindObjectsOfTypeAll<Canvas>())
                    if (canvas != null && canvas.gameObject.activeInHierarchy)
                        RuntimeLog.Info("canvas still active at mapshot: " + RuntimeConfig.GoPath(canvas.gameObject));

                string camPath = Path.Combine(RuntimeConfig.LogDir, "map-cam-shot.png");
                string scrPath = Path.Combine(RuntimeConfig.LogDir, "map-screen-shot.png");
                if (_mapCamTarget != null)
                {
                    _inspector.LogPostUberFlags();
                    _inspector.LogCameraData(_mapCamTarget);
                    RenderCameraToPng(_mapCamTarget, camPath);
                    RuntimeLog.Info("map-cam-shot -> " + camPath);
                    _runner.StartCoroutine(CaptureWindComparisonShot());
                }

                ScreenCapture.CaptureScreenshot(scrPath);
                RuntimeLog.Info("map-screen-shot -> " + scrPath);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("mapshot " + ex);
            }
        }

        IEnumerator CaptureWindComparisonShot()
        {
            yield return new WaitForSeconds(0.75f);
            try
            {
                if (_mapCamTarget == null) yield break;
                string outPath = Path.Combine(RuntimeConfig.LogDir, "map-cam-shot-wind.png");
                RenderCameraToPng(_mapCamTarget, outPath);
                var vt = Shader.Find("UI/VTDrawTexture");
                RuntimeLog.Info("wind-shot -> " + outPath + " time=" + Time.time.ToString("F2") + " vtShader=" + (vt != null && vt.isSupported));
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("wind-shot " + ex);
            }
        }

        static void RenderCameraToPng(Camera cam, string outPath)
        {
            var rt = RenderTexture.GetTemporary(1280, 720, 24, RenderTextureFormat.ARGB32);
            var prevTarget = cam.targetTexture;
            var prevActive = RenderTexture.active;
            RuntimeLog.Info("mapCamTarget at render pos=" + cam.transform.position + " rot=" + cam.transform.eulerAngles
                + " fov=" + cam.fieldOfView + " near=" + cam.nearClipPlane + " far=" + cam.farClipPlane);
            cam.targetTexture = rt;
            cam.Render();
            RenderTexture.active = rt;
            var tex = new Texture2D(1280, 720, TextureFormat.RGB24, false);
            tex.ReadPixels(new Rect(0, 0, 1280, 720), 0, 0);
            tex.Apply();
            File.WriteAllBytes(outPath, tex.EncodeToPNG());
            UnityEngine.Object.Destroy(tex);
            cam.targetTexture = prevTarget;
            RenderTexture.active = prevActive;
            RenderTexture.ReleaseTemporary(rt);
        }
    }
}
