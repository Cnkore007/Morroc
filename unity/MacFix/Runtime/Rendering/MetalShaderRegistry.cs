using System.Collections.Generic;
using UnityEngine;

namespace Ro3.MacRuntime.Rendering
{
    /// <summary>
    /// Loads and caches macOS Metal replacement shaders from Resources/MacShaders (recursively)
    /// and resolves unsupported DXBC-only shader names via exact match, explicit fallback, or heuristic.
    /// </summary>
    public sealed class MetalShaderRegistry
    {
        static readonly Dictionary<string, string> ExplicitFallback = new Dictionary<string, string>
        {
            { "UI/Default Ex", "UI/Default" },
            { "HappyEngine/UIBlock", "UI/Default" },
            { "HappyEngine/UberUI/Main", "UI/Default" },
            { "HappyEngine/UberFx/Particle", "UI/Default" },
            { "Happyengine/HUD/Sprite", "Sprites/Default" },
            { "Spine/SkeletonGraphic", "UI/Default" },
            { "Spine/SkeletonGraphic Additive", "UI/Default" },
            { "Spine/SkeletonGraphic Multiply", "UI/Default" },
            { "Spine/SkeletonGraphic Screen", "UI/Default" },
            { "Spine/Blend Modes/Skeleton PMA Additive", "Spine/SkeletonGraphic Additive" },
            { "Spine/Blend Modes/Skeleton PMA Multiply", "Spine/SkeletonGraphic Multiply" },
            { "Spine/Blend Modes/Skeleton PMA Screen", "Spine/SkeletonGraphic Screen" },
            { "TextMeshPro/Sprite", "UI/Default" },
            { "RO/Model/ModelShadowShaderSrp", "Universal Render Pipeline/Lit" },
            { "RO/Scene/LightDepthShader", "Universal Render Pipeline/Lit" },
            { "ROMeta/3DCharacter/ShowBaseTransparent", "ROMeta/3DCharacter/ShowBase" },
            { "ROMeta/3DCharacter/BattleBase", "ROMeta/3DCharacter/ShowBase" },
            { "ROMeta/3DCharacter/BattleBaseAlphaBlend", "ROMeta/3DCharacter/ShowBase" },
            { "ROMeta/3DCharacter/BattleBaseSkin", "ROMeta/3DCharacter/ShowBase" },
            { "ROMeta/3DCharacter/BattleBaseSkin2", "ROMeta/3DCharacter/ShowBase" },
            { "ROMeta/3DCharacter/BattleBaseSkin4", "ROMeta/3DCharacter/ShowBase" },
            { "TextMeshPro/Distance Field", "TextMeshPro/Mobile/Distance Field" },
            { "TextMeshPro/Distance Field Overlay", "TextMeshPro/Mobile/Distance Field" },
            { "TextMeshPro/Distance Field SSD", "TextMeshPro/Mobile/Distance Field" },
            { "TextMeshPro/Mobile/Distance Field Overlay", "TextMeshPro/Mobile/Distance Field" },
            { "TextMeshPro/Mobile/Distance Field - Masking", "TextMeshPro/Mobile/Distance Field" },
            { "TextMeshPro/Mobile/Distance Field SSD", "TextMeshPro/Mobile/Distance Field" },
            { "Soft Mask/TextMeshPro/Distance Field", "TextMeshPro/Mobile/Distance Field" },
            // Safety net if a same-name replacement file is ever omitted from Resources/MacShaders.
            { "Base/ModelObject", "Base/ModelObjectShowCase" },
            { "Base/ModelObjectAlpha", "Base/ModelObjectShowCase" },
            { "Base/ModelObjectAlphaBlend", "Base/ModelObjectShowCase" },
            { "Base/ModelUnlit", "Base/ModelObjectShowCase" },
            { "Base/ModelCrystal", "Base/ModelObjectShowCase" },
            { "Base/ROMeta_PlanarReflection", "Base/ModelObjectShowCase" },
            { "Base/RoThreeWater", "Base/ModelObjectShowCase" },
        };

        readonly Dictionary<string, Shader> _cache = new Dictionary<string, Shader>();
        readonly Dictionary<string, Shader> _keepalive = new Dictionary<string, Shader>();
        Shader[] _loadedShaders = new Shader[0];

        public Shader[] LoadedShaders => _loadedShaders;

        public void EnsureLoaded(bool forceReload = false)
        {
            if (!forceReload && _loadedShaders.Length > 0) return;
            _loadedShaders = Resources.LoadAll<Shader>("MacShaders");
            _keepalive.Clear();
            _cache.Clear();
            foreach (var s in _loadedShaders)
            {
                if (s != null) _keepalive[s.name] = s;
            }
        }

        public Shader FindReplacement(string name)
        {
            if (string.IsNullOrEmpty(name)) return null;
            if (_cache.TryGetValue(name, out var cached) && cached != null && cached.isSupported)
                return cached;

            // 1) Same-name Metal replacement in Resources/MacShaders.
            if (_keepalive.TryGetValue(name, out var exact) && exact != null && exact.isSupported)
            {
                _cache[name] = exact;
                return exact;
            }

            // 2) Explicit fallback table (preferring keepalive).
            if (ExplicitFallback.TryGetValue(name, out var fb))
            {
                var resolved = ResolveByName(fb);
                if (resolved != null)
                {
                    _cache[name] = resolved;
                    return resolved;
                }
            }

            // 3) Heuristic fallback so unknown shaders render textured rather than magenta.
            string guess = GuessFallbackName(name);
            if (guess != null && guess != name)
            {
                var resolved = ResolveByName(guess);
                if (resolved != null)
                {
                    _cache[name] = resolved;
                    return resolved;
                }
            }

            // Never cache a miss: a replacement shader may become available later.
            return null;
        }

        Shader ResolveByName(string name)
        {
            if (_keepalive.TryGetValue(name, out var k) && k != null && k.isSupported)
                return k;
            var s = Shader.Find(name);
            return (s != null && s.isSupported) ? s : null;
        }

        static string GuessFallbackName(string name)
        {
            string ln = name.ToLowerInvariant();
            if (ln.Contains("skybox")) return "Skybox/Cubemap";
            if (ln.Contains("water")) return "Base/RoThreeWater";
            if (ln.Contains("ui") || ln.Contains("particle") || ln.Contains("fx") || ln.Contains("sprite") || ln.Contains("text"))
                return "UI/Default";
            if (ln.Contains("model") || ln.Contains("character") || ln.Contains("role") || ln.Contains("avatar")
                || ln.Contains("skin") || ln.Contains("toon") || ln.Contains("scene") || ln.Contains("terrain"))
                return "Base/ModelObject";
            return null;
        }
    }
}
