using System;
using System.Collections;
using System.Reflection;
using Ro3.MacRuntime.Rendering;
using Ro3.MacRuntime.UI;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace Ro3.MacRuntime
{
    /// <summary>
    /// Production macOS runtime coordinator. Keeps unsupported DXBC shaders swapped to Metal,
    /// preserves compute/terrain/grass/TMP bindings, clears stray raycast blockers, and registers
    /// OSXPlayer inside AssetLoadingSetting. Contains zero diagnostic or capture logic.
    /// </summary>
    public sealed class MacRuntimeHost : MonoBehaviour
    {
        public static MacRuntimeHost Instance { get; private set; }
        public static volatile int FrameCount;
        public static volatile float RealtimeSinceStartup;

        public MetalShaderRegistry ShaderRegistry { get; private set; }
        public MetalShaderPatcher ShaderPatcher { get; private set; }
        public WorldScenePatcher WorldPatcher { get; private set; }
        public UiRaycastGuard RaycastGuard { get; private set; }
        public LocalizationOverlay Localization { get; private set; }

        bool _assetSettingPatched;
        float _nextCompatTick;

        public static MacRuntimeHost EnsureInstalled()
        {
            if (Instance != null) return Instance;
            var go = new GameObject("MacPlatformFix");
            DontDestroyOnLoad(go);
            Instance = go.AddComponent<MacRuntimeHost>();
            return Instance;
        }

        void Awake()
        {
            if (Instance != null && Instance != this)
            {
                Destroy(this);
                return;
            }
            Instance = this;
            ShaderRegistry = new MetalShaderRegistry();
            ShaderPatcher = new MetalShaderPatcher(ShaderRegistry);
            WorldPatcher = new WorldScenePatcher();
            RaycastGuard = new UiRaycastGuard();
            Localization = new LocalizationOverlay();

            SceneManager.sceneLoaded += OnSceneLoaded;
            ShaderPatcher.PatchColliderBakeComputeShader();
        }

        void OnDestroy()
        {
            SceneManager.sceneLoaded -= OnSceneLoaded;
            if (Instance == this) Instance = null;
        }

        void OnSceneLoaded(Scene scene, LoadSceneMode mode)
        {
            try
            {
                ShaderPatcher.ScanMaterials(forceReloadRegistry: false);
                ShaderPatcher.PatchColliderBakeComputeShader();
                Localization?.OnSceneLoaded();
            }
            catch { }
        }

        void Update()
        {
            FrameCount = Time.frameCount;
            RealtimeSinceStartup = Time.realtimeSinceStartup;

            if (Time.realtimeSinceStartup >= _nextCompatTick)
            {
                _nextCompatTick = Time.realtimeSinceStartup + 0.5f;
                ShaderPatcher.ScanMaterials();
                ShaderPatcher.FixTmpMaterials();
                WorldPatcher.RepairGrassMaterials();
                WorldPatcher.RefreshTerrainsIfNeeded();
                RaycastGuard.FixBlockers();
            }

            Localization?.Tick();

            if (!_assetSettingPatched)
                TryPatchAssetLoadingSetting();
        }

        void TryPatchAssetLoadingSetting()
        {
            try
            {
                foreach (var obj in Resources.FindObjectsOfTypeAll<ScriptableObject>())
                {
                    if (obj == null) continue;
                    var t = obj.GetType();
                    if (t.Name != "AssetLoadingSetting") continue;
                    var list = t.GetField("settings", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(obj) as IList;
                    if (list == null || list.Count == 0) continue;

                    object winValue = null;
                    bool hasOsx = false;
                    foreach (var item in list)
                    {
                        string key = item.GetType().GetField("key").GetValue(item) as string;
                        if (key == "OSXPlayer") hasOsx = true;
                        if (key == "WindowsPlayer") winValue = item.GetType().GetField("value").GetValue(item);
                    }

                    if (!hasOsx && winValue != null)
                    {
                        var kv = Activator.CreateInstance(list[0].GetType());
                        kv.GetType().GetField("key").SetValue(kv, "OSXPlayer");
                        kv.GetType().GetField("value").SetValue(kv, winValue);
                        list.Add(kv);
                        RuntimeLog.Info("OSXPlayer asset setting added");

                        foreach (var mb in Resources.FindObjectsOfTypeAll<MonoBehaviour>())
                        {
                            if (mb != null && mb.GetType().Name == "GameMain")
                            {
                                var awake = mb.GetType().GetMethod("Awake", BindingFlags.NonPublic | BindingFlags.Instance);
                                awake?.Invoke(mb, null);
                                RuntimeLog.Info("GameMain.Awake re-invoked");
                            }
                        }
                    }

                    _assetSettingPatched = true;
                    return;
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error(ex.ToString());
                _assetSettingPatched = true;
            }
        }
    }
}
