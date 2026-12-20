using System;
using System.Collections.Generic;
using System.Reflection;
using UnityEngine;
using UnityEngine.Rendering;

namespace Ro3.MacRuntime.Rendering
{
    /// <summary>
    /// Replaces unsupported DXBC-only shaders on live materials, overrides DXBC-only ComputeShader
    /// delegates with Metal compute shaders, and rebuilds TMP font materials when needed.
    /// </summary>
    public sealed class MetalShaderPatcher
    {
        static readonly string[] AltTexProps = { "_BaseMap", "_Main_Tex", "_BaseColorMap", "_Diffuse", "_Albedo", "_Tex", "_MainTexture", "_ColorMap" };
        static readonly string[] AltColorProps = { "_BaseColor", "_Main_Col", "_TintColor", "_MainColor", "_Tint" };
        static readonly string[] TmpFloatProps =
        {
            "_GradientScale", "_TextureWidth", "_TextureHeight", "_WeightNormal", "_WeightBold",
            "_FaceDilate", "_OutlineSoftness", "_OutlineWidth", "_ScaleRatioA", "_ScaleRatioB", "_ScaleRatioC",
            "_UnderlayOffsetX", "_UnderlayOffsetY", "_UnderlayDilate", "_UnderlaySoftness",
            "_Stencil", "_StencilComp", "_StencilOp", "_StencilReadMask", "_StencilWriteMask",
            "_CullMode", "_ColorMask"
        };
        static readonly string[] TmpColorProps = { "_FaceColor", "_OutlineColor", "_UnderlayColor" };
        // AssetRipper DummyShaderTextExporter shaders compile with isSupported=true on Metal, so
        // replace them whenever the live material is not already bound to our keepalive shader.
        static readonly HashSet<string> ForceReplaceDummyNames = new HashSet<string>(StringComparer.Ordinal)
        {
            "TextMeshPro/Distance Field",
            "TextMeshPro/Mobile/Distance Field",
            "Soft Mask/TextMeshPro/Distance Field",
            "ROMeta/URP/DualKawaseBlur",
            "Hidden/Universal Render Pipeline/CopyDepth",
            "Happyengine/HUD/HudUberSDF",
        };

        readonly MetalShaderRegistry _registry;
        readonly HashSet<int> _swappedMats = new HashSet<int>();
        readonly HashSet<string> _shaderPropsLogged = new HashSet<string>();

        string _lastScanSig;
        bool _tmpFixLogged;
        ComputeShader _macBakeCS;
        bool _bakeCSMissingLogged;

        public MetalShaderPatcher(MetalShaderRegistry registry)
        {
            _registry = registry;
        }

        public void ScanMaterials(bool forceReloadRegistry = false)
        {
            try
            {
                _registry.EnsureLoaded(forceReloadRegistry);
                int swapped = 0, unsupported = 0, swapFailed = 0;

                foreach (var mat in Resources.FindObjectsOfTypeAll<Material>())
                {
                    if (mat == null || mat.shader == null) continue;
                    string curName = mat.shader.name;
                    bool forceDummy = ForceReplaceDummyNames.Contains(curName);
                    if (mat.shader.isSupported && !forceDummy) continue;

                    var repl = _registry.FindReplacement(curName);
                    if (forceDummy && mat.shader.isSupported && (repl == null || repl == mat.shader)) continue;

                    unsupported++;
                    if (RuntimeConfig.DiagEnabled) LogShaderPropsOnce(mat);

                    // Capture alternate texture/color slots before swapping from an unsupported shader.
                    Texture altTex = null;
                    Color? altColor = null;
                    try
                    {
                        if (!mat.HasProperty("_MainTex") || mat.GetTexture("_MainTex") == null)
                        {
                            foreach (var prop in AltTexProps)
                            {
                                if (mat.HasProperty(prop) && mat.GetTexture(prop) != null)
                                {
                                    altTex = mat.GetTexture(prop);
                                    break;
                                }
                            }
                        }
                        foreach (var prop in AltColorProps)
                        {
                            if (mat.HasProperty(prop))
                            {
                                altColor = mat.GetColor(prop);
                                break;
                            }
                        }
                    }
                    catch { }

                    if (repl != null && repl != mat.shader)
                    {
                        string oldName = mat.shader.name;
                        mat.shader = repl;
                        _swappedMats.Add(mat.GetInstanceID());
                        swapped++;
                        if (RuntimeConfig.DiagEnabled) LogShaderPropsOnce(mat, "#swapped-from-" + oldName);

                        try
                        {
                            if (altTex != null && mat.HasProperty("_MainTex") && mat.GetTexture("_MainTex") == null)
                            {
                                mat.SetTexture("_MainTex", altTex);
                                RuntimeLog.Info("shader swap " + oldName + " -> " + repl.name + " mat=" + mat.name + " altTex=" + altTex.name);
                            }
                            if (altColor.HasValue && mat.HasProperty("_Color"))
                                mat.SetColor("_Color", altColor.Value);
                        }
                        catch { }
                    }
                    else
                    {
                        swapFailed++;
                    }
                }

                Shader[] keep = _registry.LoadedShaders;
                int keepSupported = 0;
                var keepUnsup = new List<string>();
                foreach (var ks in keep)
                {
                    if (ks == null) continue;
                    if (ks.isSupported) keepSupported++;
                    else keepUnsup.Add(ks.name);
                }

                var remainingNames = new HashSet<string>();
                foreach (var mat in Resources.FindObjectsOfTypeAll<Material>())
                {
                    if (mat != null && mat.shader != null && !mat.shader.isSupported)
                        remainingNames.Add(mat.shader.name + "|" + mat.name);
                }

                string sig = keep.Length + "/" + keepSupported + "/" + unsupported + "/" + swapped + "/" + swapFailed + "/" + string.Join(",", remainingNames);
                if (sig != _lastScanSig)
                {
                    _lastScanSig = sig;
                    RuntimeLog.Info("shader scan keepalive=" + keep.Length
                        + " keepSupported=" + keepSupported
                        + " keepUnsup=[" + string.Join(",", keepUnsup) + "]"
                        + " unsupportedMats=" + unsupported
                        + " swapped=" + swapped
                        + " swapFailed=" + swapFailed
                        + " names=" + string.Join(",", remainingNames));
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("shader scan " + ex);
            }
        }

        public void PatchColliderBakeComputeShader()
        {
            try
            {
                if (_macBakeCS == null)
                    _macBakeCS = Resources.Load<ComputeShader>("shader/TerrainColliderBake");
                if (_macBakeCS == null)
                {
                    if (!_bakeCSMissingLogged)
                    {
                        _bakeCSMissingLogged = true;
                        RuntimeLog.Warn("Resources shader/TerrainColliderBake not found");
                    }
                    return;
                }

                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    var delType = asm.GetType("HappyEngine.TerrainColliderBake.ColliderBakeContext+Delegates");
                    if (delType == null) continue;
                    var fld = delType.GetField("ComputeShader", BindingFlags.Public | BindingFlags.Static);
                    if (fld == null) continue;
                    var prevDel = fld.GetValue(null) as Func<ComputeShader>;
                    if (prevDel != null && prevDel() == _macBakeCS) return;

                    string prevInfo = "null";
                    if (prevDel != null)
                    {
                        try
                        {
                            var pcs = prevDel();
                            prevInfo = pcs == null ? "returned-null" : (pcs.name + ":hasCSMain=" + pcs.HasKernel("CSMain") + ":id=" + pcs.GetInstanceID());
                        }
                        catch (Exception ex) { prevInfo = "err:" + ex.Message; }
                    }

                    ComputeShader cs = _macBakeCS;
                    Func<ComputeShader> getter = () => cs;
                    fld.SetValue(null, getter);
                    RuntimeLog.Info("patched ColliderBakeContext.Delegates.ComputeShader prev=" + prevInfo
                        + " -> " + cs.name + ":hasCSMain=" + cs.HasKernel("CSMain") + ":id=" + cs.GetInstanceID());
                    break;
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("PatchColliderBakeComputeShader " + ex);
            }
        }

        public void FixTmpMaterials()
        {
            try
            {
                int fixedCount = 0, seen = 0, mismatch = 0;
                foreach (var mb in Resources.FindObjectsOfTypeAll<MonoBehaviour>())
                {
                    if (mb == null) continue;
                    string tn = mb.GetType().Name;
                    if (!tn.Contains("TMP_Text") && !tn.Contains("TextMeshPro")) continue;
                    var t = mb.GetType();
                    var fontProp = t.GetProperty("font");
                    var matProp = t.GetProperty("fontSharedMaterial");
                    if (fontProp == null || matProp == null) continue;
                    var font = fontProp.GetValue(mb, null) as UnityEngine.Object;
                    var mat = matProp.GetValue(mb, null) as Material;
                    if (font == null || mat == null) continue;
                    seen++;
                    if (mat.name.EndsWith("(MacFix)")) continue;
                    mismatch++;

                    var atlasProp = font.GetType().GetProperty("atlasTextures");
                    var atlases = atlasProp?.GetValue(font, null) as Array;
                    Texture2D atlas = (atlases != null && atlases.Length > 0) ? atlases.GetValue(0) as Texture2D : null;
                    if (atlas == null) continue;

                    // Resolve our compiled Metal SDF keepalive shader by exact name first, never
                    // trusting isSupported on AssetRipper's DummyShaderTextExporter copies.
                    var targetShader = _registry.FindReplacement(mat.shader != null ? mat.shader.name : "")
                        ?? _registry.FindReplacement("TextMeshPro/Distance Field")
                        ?? _registry.FindReplacement("TextMeshPro/Mobile/Distance Field");
                    if (targetShader == null || !targetShader.isSupported) continue;

                    // If the live material already uses our exact keepalive SDF shader with a valid atlas, keep it.
                    if (mat.shader == targetShader && mat.HasProperty("_MainTex") && mat.GetTexture("_MainTex") != null)
                        continue;

                    var fontMat = new Material(targetShader) { name = font.name + " SDF Material (MacFix)" };
                    fontMat.SetTexture("_MainTex", atlas);
                    foreach (var prop in TmpFloatProps)
                    {
                        if (mat.HasProperty(prop) && fontMat.HasProperty(prop))
                            fontMat.SetFloat(prop, mat.GetFloat(prop));
                    }
                    foreach (var prop in TmpColorProps)
                    {
                        if (mat.HasProperty(prop) && fontMat.HasProperty(prop))
                            fontMat.SetColor(prop, mat.GetColor(prop));
                    }
                    fontMat.shaderKeywords = mat.shaderKeywords;
                    if (fontMat.HasProperty("_TextureWidth")) fontMat.SetFloat("_TextureWidth", atlas.width);
                    if (fontMat.HasProperty("_TextureHeight")) fontMat.SetFloat("_TextureHeight", atlas.height);
                    if (fontMat.HasProperty("_ScaleRatioA") && fontMat.GetFloat("_ScaleRatioA") <= 0.001f)
                        fontMat.SetFloat("_ScaleRatioA", 1f);
                    if (fontMat.HasProperty("_GradientScale") && fontMat.GetFloat("_GradientScale") <= 0.001f)
                        fontMat.SetFloat("_GradientScale", 5f);
                    // Ensure uninitialized pre-swap _FaceColor never stays transparent black.
                    if (fontMat.HasProperty("_FaceColor"))
                    {
                        Color fc = fontMat.GetColor("_FaceColor");
                        if (fc.a < 0.01f) fontMat.SetColor("_FaceColor", Color.white);
                    }

                    if (RuntimeConfig.DiagEnabled)
                        RuntimeLog.Info("TMP fix " + mb.gameObject.name + " font=" + font.name
                            + " oldMat=" + mat.name + "/" + (mat.shader == null ? "null" : mat.shader.name)
                            + " -> " + targetShader.name + " atlas=" + atlas.width + "x" + atlas.height + ":" + atlas.format);
                    matProp.SetValue(mb, fontMat, null);
                    try { t.GetMethod("ForceMeshUpdate", Type.EmptyTypes)?.Invoke(mb, null); } catch { }
                    try { t.GetMethod("SetAllDirty", Type.EmptyTypes)?.Invoke(mb, null); } catch { }
                    fixedCount++;
                }

                if (!_tmpFixLogged && seen > 0)
                {
                    _tmpFixLogged = true;
                    RuntimeLog.Info("TMP materials seen=" + seen + " mismatch=" + mismatch + " fixed=" + fixedCount);
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("tmp fix " + ex);
            }
        }

        void LogShaderPropsOnce(Material mat, string suffix = "")
        {
            try
            {
                string sn = mat.shader.name + suffix;
                if (!_shaderPropsLogged.Add(sn)) return;
                var parts = new List<string>();
                int pc = mat.shader.GetPropertyCount();
                for (int i = 0; i < pc && i < 40; i++)
                {
                    string pn = mat.shader.GetPropertyName(i);
                    var pt = mat.shader.GetPropertyType(i);
                    string val = "";
                    try
                    {
                        if (pt == ShaderPropertyType.Texture)
                        {
                            var tex = mat.GetTexture(pn);
                            val = "=" + (tex == null ? "null" : tex.name + ":" + tex.width + "x" + tex.height);
                        }
                        else if (pt == ShaderPropertyType.Color) val = "=" + mat.GetColor(pn);
                        else if (pt == ShaderPropertyType.Float || pt == ShaderPropertyType.Range) val = "=" + mat.GetFloat(pn);
                    }
                    catch { }
                    parts.Add(pn + "(" + pt + ")" + val);
                }
                RuntimeLog.Info("shaderprops shader=" + sn + " mat=" + mat.name + " props=" + string.Join(",", parts));
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("shaderprops " + ex);
            }
        }
    }
}
