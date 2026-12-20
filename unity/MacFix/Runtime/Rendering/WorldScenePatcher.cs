using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using UnityEngine;

namespace Ro3.MacRuntime.Rendering
{
    /// <summary>
    /// Repairs GrassRenderer materials and GPUDrivenTerrain bakeIndex/texture bindings that may
    /// have been initialized while VFS DXBC-only shaders were still bound prior to Metal swap.
    /// </summary>
    public sealed class WorldScenePatcher
    {
        readonly HashSet<int> _repairedGrassMats = new HashSet<int>();
        readonly HashSet<int> _repairedTerrains = new HashSet<int>();

        public void RepairGrassMaterials()
        {
            try
            {
                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    var wsfT = asm.GetType("HappyEngine.WorldStream.WorldStreamTool.WorldStreamFacade");
                    if (wsfT == null) continue;
                    var wsf = wsfT.GetProperty("Instance", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null);
                    var world = wsf != null ? wsfT.GetProperty("World", BindingFlags.Public | BindingFlags.Instance)?.GetValue(wsf, null) : null;
                    var sm = world?.GetType().GetProperty("SubsceneManager")?.GetValue(world, null);
                    if (sm == null) break;

                    var gr = sm.GetType().GetProperty("GrassRenderer")?.GetValue(sm, null);
                    var lsdObj = sm.GetType().GetField("LevelStreamingData")?.GetValue(sm)
                        ?? sm.GetType().GetProperty("LevelStreamingData")?.GetValue(sm, null);
                    var assets = sm.GetType().GetProperty("Assets")?.GetValue(sm, null);
                    if (gr == null || lsdObj == null || assets == null) break;

                    var mats = gr.GetType().GetField("_materials", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(gr) as Material[];
                    var gcfg = lsdObj.GetType().GetProperty("GrassStreamingConfigData")?.GetValue(lsdObj, null)
                        ?? lsdObj.GetType().GetField("GrassStreamingConfigData")?.GetValue(lsdObj);
                    var mdatasEnum = (gcfg?.GetType().GetProperty("MaterialDatas")?.GetValue(gcfg, null)
                        ?? gcfg?.GetType().GetField("MaterialDatas")?.GetValue(gcfg)) as IEnumerable;
                    var setupM = gr.GetType().GetMethod("SetupGrassMaterialBaseProperties", BindingFlags.NonPublic | BindingFlags.Instance);
                    if (mats == null || mdatasEnum == null || setupM == null) break;

                    var mdatas = new List<object>();
                    foreach (var md in mdatasEnum) mdatas.Add(md);
                    for (int i = 0; i < mats.Length && i < mdatas.Count; i++)
                    {
                        var mat = mats[i];
                        if (mat == null || mat.shader == null || !mat.shader.isSupported) continue;
                        if (!_repairedGrassMats.Add(mat.GetInstanceID())) continue;
                        var beforeTex = mat.HasProperty("_MainTex") ? mat.GetTexture("_MainTex") : null;
                        if (beforeTex != null) continue;

                        setupM.Invoke(gr, new object[] { mat, mdatas[i], assets });
                        var afterTex = mat.HasProperty("_MainTex") ? mat.GetTexture("_MainTex") : null;
                        float cutoff = mat.HasProperty("_Cutoff") ? mat.GetFloat("_Cutoff") : -1f;
                        RuntimeLog.Info("grass-repair mat[" + i + "] _MainTex=null->"
                            + (afterTex == null ? "null" : afterTex.name + ":" + afterTex.width + "x" + afterTex.height)
                            + " cutoff=" + cutoff.ToString("F2"));
                    }
                    break;
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("grass-repair " + ex);
            }
        }

        public void RefreshTerrainsIfNeeded()
        {
            RefreshTerrains(out _, out _, out _, force: false);
        }

        public void RefreshTerrains(out Vector3 terrainOrigin, out Vector3 terrainSize, out bool hasTerrainOrigin, bool force)
        {
            terrainOrigin = Vector3.zero;
            terrainSize = Vector3.zero;
            hasTerrainOrigin = false;
            try
            {
                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    var mgrType = asm.GetType("HappyEngine.GPUDrivenTerrain.GPUDrivenTerrainManager");
                    var singType = asm.GetType("HappyEngine.GPUDrivenTerrain.TerrainSingleton`1");
                    if (mgrType == null || singType == null) continue;
                    var closed = singType.MakeGenericType(mgrType);
                    var hasInstM = closed.GetMethod("HasInstance", BindingFlags.Public | BindingFlags.Static);
                    if (hasInstM != null && !(bool)hasInstM.Invoke(null, null)) break;
                    var mgr = closed.GetProperty("Instance", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null);
                    var list = mgr != null ? mgrType.GetField("terrains", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(mgr) as IList : null;
                    if (list == null) break;

                    foreach (var ter in list)
                    {
                        if (ter == null) continue;
                        var tt = ter.GetType();
                        var bt = tt.BaseType;
                        var tMat = bt?.GetField("terrainMaterial", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter) as Material;
                        if (tMat == null || tMat.shader == null || !tMat.shader.isSupported) continue;
                        int key = tMat.GetInstanceID();
                        if (!force && !_repairedTerrains.Add(key)) continue;
                        if (force) _repairedTerrains.Add(key);

                        RefreshSingleTerrain(ter, tt, bt, tMat, ref terrainOrigin, ref terrainSize, ref hasTerrainOrigin);
                    }
                    break;
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("terrainMgr inspect " + ex);
            }
        }

        static void RefreshSingleTerrain(
            object ter, Type tt, Type bt, Material tMat,
            ref Vector3 terrainOrigin, ref Vector3 terrainSize, ref bool hasTerrainOrigin)
        {
            Vector4 tData = tMat.HasProperty("_TerrainDataSize") ? tMat.GetVector("_TerrainDataSize") : Vector4.zero;
            Matrix4x4 o2w = tMat.HasProperty("_ObjectToWorldMatrix") ? tMat.GetMatrix("_ObjectToWorldMatrix") : Matrix4x4.identity;
            if (tData.x > 1f && tData.z > 1f) terrainSize = new Vector3(tData.x, tData.y, tData.z);
            Vector3 o2wPos = new Vector3(o2w.m03, o2w.m13, o2w.m23);
            if (o2wPos.sqrMagnitude > 0.01f) { terrainOrigin = o2wPos; hasTerrainOrigin = true; }

            var bakeF = bt?.GetField("bakeIndex", BindingFlags.NonPublic | BindingFlags.Instance);
            if (bakeF != null)
            {
                string want = tMat.GetInt("_SplatCount") <= 8 ? "Bake" : "16LayersBake";
                for (int pi = 0; pi < tMat.passCount; pi++)
                {
                    if (tMat.GetPassName(pi) == want) { bakeF.SetValue(ter, pi); break; }
                }
            }

            var rpVal = bt?.GetField("renderParams", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter);
            if (rpVal != null && rpVal.GetType().GetField("localToWorldTransform")?.GetValue(rpVal) is Matrix4x4 l2w)
            {
                var utt = tt.GetMethod("UpdateTerrainTransform", BindingFlags.Public | BindingFlags.Instance);
                if (utt != null) utt.Invoke(ter, new object[] { l2w });
                else tMat.SetMatrix("_ObjectToWorldMatrix", l2w);

                var assetObj = bt?.GetField("terrainAsset", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter);
                if (assetObj != null && assetObj.GetType().GetField("terrainSize")?.GetValue(assetObj) is Vector3 aSz && aSz.x > 1f && aSz.z > 1f)
                {
                    Vector3 minW = l2w.MultiplyPoint3x4(Vector3.zero);
                    Vector3 maxW = l2w.MultiplyPoint3x4(aSz);
                    terrainOrigin = minW;
                    terrainSize = maxW - minW;
                    hasTerrainOrigin = true;
                    RuntimeLog.Info("terrainBounds minW=" + minW + " maxW=" + maxW);
                }
            }

            bt?.GetField("refreshBakeOnce", BindingFlags.Public | BindingFlags.Instance)?.SetValue(ter, true);
            bt?.GetMethod("InitRenderParams", BindingFlags.NonPublic | BindingFlags.Instance)?.Invoke(ter, null);
            tt.GetMethod("EnsureTerrainMaterial", BindingFlags.Public | BindingFlags.Instance)?.Invoke(ter, null);

            RebindNullTerrainTextures(tMat);
        }

        static void RebindNullTerrainTextures(Material tMat)
        {
            Texture fHeight = null, fNorm = null, fAtlas = null, fC1 = null, fC2 = null, fRvt0 = null;
            foreach (var tx in Resources.FindObjectsOfTypeAll<Texture>())
            {
                if (tx == null) continue;
                string tn = tx.name;
                if (fHeight == null && tn.Contains("GDTerrain_HeightMap")) fHeight = tx;
                else if (fNorm == null && tn.Contains("GDTerrain_NormalMap")) fNorm = tx;
                else if (fAtlas == null && tn == "TerrainAtlas") fAtlas = tx;
                else if (fC1 == null && tn.Contains("GDTerrain_01")) fC1 = tx;
                else if (fC2 == null && tn.Contains("GDTerrain_02")) fC2 = tx;
                else if (fRvt0 == null && tn == "RVT0") fRvt0 = tx;
            }

            int rebound = 0;
            if (TryRebind(tMat, "_HeightMap", fHeight)) rebound++;
            if (TryRebind(tMat, "_NormalMap", fNorm)) rebound++;
            if (TryRebind(tMat, "_SplatAtlas", fAtlas)) rebound++;
            if (TryRebind(tMat, "_Control", fC1)) rebound++;
            if (TryRebind(tMat, "_Control2", fC2)) rebound++;
            if (TryRebind(tMat, "_ClipmapVTs0", fRvt0)) rebound++;

            RuntimeLog.Info("terrainRebind rebound=" + rebound
                + " H=" + (tMat.GetTexture("_HeightMap") != null)
                + " N=" + (tMat.GetTexture("_NormalMap") != null)
                + " S=" + (tMat.GetTexture("_SplatAtlas") != null)
                + " C1=" + (tMat.GetTexture("_Control") != null)
                + " C2=" + (tMat.GetTexture("_Control2") != null)
                + " RVT0=" + (tMat.GetTexture("_ClipmapVTs0") != null));
        }

        static bool TryRebind(Material mat, string prop, Texture fallback)
        {
            if (fallback == null || !mat.HasProperty(prop) || mat.GetTexture(prop) != null) return false;
            mat.SetTexture(prop, fallback);
            return true;
        }
    }
}
