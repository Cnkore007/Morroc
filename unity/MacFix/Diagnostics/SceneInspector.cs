using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace Ro3.MacRuntime.Diagnostics
{
    /// <summary>
    /// On-demand runtime inspector for RO3_DIAG=1 runs: terrain, grass, PostFX, UI, TMP, atlas,
    /// renderer census, raycast probe, and click diagnostics.
    /// </summary>
    public sealed class SceneInspector
    {
        bool _tmpDumped;
        bool _atlasChecked;
        bool _uiDumped;
        string _lastCensusSig;
        string _lastProbeSig;
        int _lastMoveSig = -1;
        bool _inputDiagInit;
        Type _ismType;
        Type _kbdType;
        Type _inputSysType;
        Type _meshUiType;
        Type _myInputType;
        Type _skillInputType;
        Type _lcWorldType;
        Type _lcCursorType;

        public void ResetSignatures()
        {
            _lastCensusSig = null;
            _lastProbeSig = null;
        }

        public void Tick()
        {
            CheckAtlas();
            DumpBigUI();
            CensusRenderers();
            RaycastProbe();
            if (!_tmpDumped && Time.realtimeSinceStartup > 25f)
            {
                _tmpDumped = true;
                DumpTmp();
            }
        }

        public void LogTerrainDiagnostics(string tag)
        {
            try
            {
                foreach (var mat in Resources.FindObjectsOfTypeAll<Material>())
                {
                    if (mat == null || mat.shader == null || !mat.shader.name.Contains("GPUDrivenTerrainAtlas")) continue;
                    string hTex = TexTag(mat, "_HeightMap");
                    string nTex = TexTag(mat, "_NormalMap");
                    string sTex = TexTag(mat, "_SplatAtlas");
                    string cTex = TexTag(mat, "_Control");
                    string rvtTex = TexTag(mat, "_ClipmapVTs0");
                    string hzTex = TexTag(mat, "_HorizonTex");
                    Vector4 tData = mat.HasProperty("_TerrainDataSize") ? mat.GetVector("_TerrainDataSize") : Vector4.zero;
                    Vector4 sqSize = mat.HasProperty("_SquareTerrainSize") ? mat.GetVector("_SquareTerrainSize") : Vector4.zero;
                    Matrix4x4 o2w = mat.HasProperty("_ObjectToWorldMatrix") ? mat.GetMatrix("_ObjectToWorldMatrix") : Matrix4x4.identity;
                    float splats = mat.HasProperty("_SplatCount") ? mat.GetFloat("_SplatCount") : -1f;
                    var passNames = new List<string>();
                    for (int pi = 0; pi < mat.passCount; pi++) passNames.Add(mat.GetPassName(pi));
                    RuntimeLog.Info("terrainMat[" + tag + "] id=" + mat.GetInstanceID() + " name=" + mat.name
                        + " shader=" + mat.shader.name + " sup=" + mat.shader.isSupported
                        + " H=" + hTex + " N=" + nTex + " S=" + sTex + " C=" + cTex + " RVT0=" + rvtTex + " HZ=" + hzTex
                        + " tData=" + tData + " sqSize=" + sqSize + " o2wPos=" + o2w.GetColumn(3) + " splats=" + splats
                        + " passes=[" + string.Join(",", passNames) + "] kws=[" + string.Join(",", mat.shaderKeywords) + "]");
                }

                var tTex = new List<string>();
                foreach (var tx in Resources.FindObjectsOfTypeAll<Texture>())
                {
                    if (tx == null) continue;
                    string tn = tx.name;
                    if (tn.Contains("Terrain") || tn.Contains("RVT") || tn.Contains("horizon") || tn.Contains("Height") || tn.Contains("Control") || tn.Contains("fild08"))
                        tTex.Add(tn + ":" + tx.width + "x" + tx.height + ":" + tx.GetType().Name);
                }
                RuntimeLog.Info("terrainTex[" + tag + "] count=" + tTex.Count + " items=" + string.Join(", ", tTex.GetRange(0, Math.Min(tTex.Count, 24))));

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
                    RuntimeLog.Info("terrainMgr[" + tag + "] count=" + (list == null ? -1 : list.Count));
                    if (list != null)
                        foreach (var ter in list) LogSingleTerrain(tag, ter);
                    break;
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("terrainDiag " + ex);
            }
        }

        static void LogSingleTerrain(string tag, object ter)
        {
            var tt = ter.GetType();
            var bt = tt.BaseType;
            var tMat = bt?.GetField("terrainMaterial", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter) as Material;
            var ppBuf = tt.GetField("_PatchPositionListBuffer", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter) as IList;
            var assetObj = bt?.GetField("terrainAsset", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter);
            var rpObj = bt?.GetField("renderParams", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter);

            string ppSample = "";
            if (ppBuf != null && ppBuf.Count > 0)
            {
                var pts = new List<string>();
                float minX = 1e9f, maxX = -1e9f, minZ = 1e9f, maxZ = -1e9f;
                var lodCounts = new Dictionary<int, int>();
                for (int pi = 0; pi < ppBuf.Count; pi++)
                {
                    if (pi < 4) pts.Add(ppBuf[pi].ToString());
                    if (ppBuf[pi] is Vector4 v4)
                    {
                        if (v4.x < minX) minX = v4.x;
                        if (v4.x > maxX) maxX = v4.x;
                        if (v4.y < minZ) minZ = v4.y;
                        if (v4.y > maxZ) maxZ = v4.y;
                        int ld = Mathf.RoundToInt(v4.z);
                        lodCounts[ld] = lodCounts.ContainsKey(ld) ? lodCounts[ld] + 1 : 1;
                    }
                }
                var lodParts = new List<string>();
                foreach (var kv in lodCounts) lodParts.Add("L" + kv.Key + ":" + kv.Value);
                ppSample = string.Join(";", pts) + " localXZ=[" + minX.ToString("F0") + ".." + maxX.ToString("F0")
                    + "," + minZ.ToString("F0") + ".." + maxZ.ToString("F0") + "] lods={" + string.Join(",", lodParts) + "}";
            }

            string assetInfo = "";
            if (assetObj != null)
            {
                var at = assetObj.GetType();
                assetInfo = " size=" + at.GetField("terrainSize")?.GetValue(assetObj)
                    + " maxLOD=" + at.GetField("maxLOD")?.GetValue(assetObj)
                    + " qNum=" + at.GetField("patchQuadNum")?.GetValue(assetObj)
                    + " qAcc=" + at.GetField("quadAccuracy")?.GetValue(assetObj);
            }

            string rpInfo = "";
            if (rpObj != null && rpObj.GetType().GetField("localToWorldTransform")?.GetValue(rpObj) is Matrix4x4 m)
                rpInfo = " rpPos=" + m.GetColumn(3) + " rpScale=" + m.lossyScale;

            RuntimeLog.Info("terrainInst[" + tag + "] type=" + tt.Name
                + " matId=" + (tMat == null ? -1 : tMat.GetInstanceID())
                + " shader=" + (tMat == null || tMat.shader == null ? "null" : tMat.shader.name)
                + " H=" + (tMat != null && tMat.HasProperty("_HeightMap") && tMat.GetTexture("_HeightMap") != null ? tMat.GetTexture("_HeightMap").name : "null")
                + " S=" + (tMat != null && tMat.HasProperty("_SplatAtlas") && tMat.GetTexture("_SplatAtlas") != null ? tMat.GetTexture("_SplatAtlas").name : "null")
                + " patchPosBuf=" + (ppBuf == null ? -1 : ppBuf.Count) + " [" + ppSample + "]"
                + assetInfo + rpInfo
                + " bakeIdx=" + bt?.GetField("bakeIndex", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(ter));
        }

        public void LogGrassDiagnostics()
        {
            try
            {
                foreach (var asm in AppDomain.CurrentDomain.GetAssemblies())
                {
                    var grmT = asm.GetType("HappyEngine.CustomScene.Runtime.Grass.GrassRendererManager");
                    if (grmT == null) continue;
                    var inst = grmT.GetProperty("Instance", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null);
                    var renderers = inst != null ? grmT.GetProperty("Renderers")?.GetValue(inst, null) as IList : null;
                    if (renderers != null)
                        foreach (var gr in renderers) LogGrassRenderer(gr);
                    break;
                }

                foreach (var tx in Resources.FindObjectsOfTypeAll<Texture2D>())
                {
                    if (tx == null) continue;
                    string tn = tx.name.ToLowerInvariant();
                    if (tn.Contains("grass") || tn.Contains("hua") || tn.Contains("flower") || tn.Contains("cao"))
                        RuntimeLog.Info("grass-diag loadedTex " + tx.name + " " + tx.width + "x" + tx.height + " fmt=" + tx.format);
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("grass-diag " + ex);
            }
        }

        static void LogGrassRenderer(object gr)
        {
            var gt = gr.GetType();
            var mats = gt.GetField("_materials", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(gr) as Material[];
            var mpbs = gt.GetField("_materialPropertyBlocks", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(gr) as MaterialPropertyBlock[];
            var meshes = gt.GetField("_meshes", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(gr) as Mesh[];
            var batches = gt.GetField("_batches", BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(gr);
            int bLen = batches?.GetType().GetProperty("Length")?.GetValue(batches, null) is int l ? l : -1;

            RuntimeLog.Info("grass-diag mats=" + (mats == null ? -1 : mats.Length) + " meshes=" + (meshes == null ? -1 : meshes.Length) + " batches=" + bLen);
            RuntimeLog.Info("grass-wind-lm globalWind=" + Shader.GetGlobalVector("_GlobalWindParams")
                + " waveFactor=" + Shader.GetGlobalFloat("_WaveFactor").ToString("F3")
                + " indirectScale=" + Shader.GetGlobalFloat("_IndirectLightScale").ToString("F3")
                + " snowBlend=" + Shader.GetGlobalFloat("_SnowGrassBlend").ToString("F3"));

            if (meshes != null)
                for (int i = 0; i < meshes.Length; i++)
                {
                    var me = meshes[i];
                    if (me == null) continue;
                    var cols = me.colors;
                    string cRange = (cols != null && cols.Length > 0) ? ("c0=" + cols[0] + " cN=" + cols[cols.Length - 1]) : "noColors";
                    RuntimeLog.Info("grass-mesh[" + i + "] " + me.name + " verts=" + me.vertexCount
                        + " y=[" + me.bounds.min.y.ToString("F3") + "," + me.bounds.max.y.ToString("F3") + "] " + cRange);
                }

            if (mpbs != null)
                for (int i = 0; i < mpbs.Length; i++)
                {
                    var mpb = mpbs[i];
                    if (mpb == null) continue;
                    var lm = mpb.GetTexture("unity_Lightmap");
                    var sm = mpb.GetTexture("unity_ShadowMask");
                    var hlm = mpb.GetTexture("_HighResLightmap");
                    RuntimeLog.Info("grass-mpb[" + i + "] txy=" + mpb.GetVector("_TerrainXY")
                        + " lmst=" + mpb.GetVector("_LmST")
                        + " lm=" + (lm == null ? "null" : lm.name + ":" + lm.width + "x" + lm.height)
                        + " sm=" + (sm == null ? "null" : sm.name + ":" + sm.width + "x" + sm.height)
                        + " hlm=" + (hlm == null ? "null" : hlm.name + ":" + hlm.width + "x" + hlm.height)
                        + " hRect=" + mpb.GetVector("_HighResUVRect")
                        + " hST=" + mpb.GetVector("_HighResLightmapST"));
                }

            if (mats != null)
                for (int i = 0; i < mats.Length; i++)
                {
                    var m = mats[i];
                    if (m == null) continue;
                    var tInfo = new List<string>();
                    foreach (var tn in m.GetTexturePropertyNames())
                    {
                        var tx = m.GetTexture(tn);
                        if (tx != null || tn == "_MainTex" || tn == "_BaseMap")
                            tInfo.Add(tn + "=" + (tx == null ? "null" : tx.name + ":" + tx.width + "x" + tx.height));
                    }
                    var mpbTx = (mpbs != null && i < mpbs.Length && mpbs[i] != null) ? mpbs[i].GetTexture("_MainTex") : null;
                    string meshN = (meshes != null && i < meshes.Length && meshes[i] != null) ? meshes[i].name : "null";
                    RuntimeLog.Info("grass-diag mat[" + i + "] shader=" + (m.shader == null ? "null" : m.shader.name)
                        + " mesh=" + meshN + " tex=[" + string.Join(",", tInfo) + "]"
                        + " mpbMain=" + (mpbTx == null ? "null" : mpbTx.name)
                        + " kws=[" + string.Join(",", m.shaderKeywords) + "]");
                }
        }

        public void LogPostUberFlags()
        {
            foreach (var m in Resources.FindObjectsOfTypeAll<Material>())
            {
                if (m == null || m.shader == null || m.shader.name != "PostFX/PostUber") continue;
                RuntimeLog.Info("postUber mat=" + m.name
                    + " BLOOM=" + m.GetFloat("BLOOM_ON") + " DOF=" + m.GetFloat("DOF_ON")
                    + " STOPNAN=" + m.GetFloat("STOPNAN_ON") + " AA=" + m.GetFloat("AA_ON")
                    + " RADIAL=" + m.GetFloat("RADIALBLUR_ON") + " MB=" + m.GetFloat("MONTIONBLUR_ON")
                    + " PANINI=" + m.GetFloat("PANINI_ON") + " kws=[" + string.Join(",", m.shaderKeywords) + "]");
            }
        }

        public void LogCameraData(Camera cam)
        {
            var uacd = cam.GetComponent("UniversalAdditionalCameraData");
            if (uacd == null) return;
            var ut = uacd.GetType();
            var rppP = ut.GetProperty("renderPostProcessing");
            var aaP = ut.GetProperty("antialiasing");
            var rtP = ut.GetProperty("renderType");
            var csP = ut.GetProperty("cameraStack");
            bool origRpp = rppP != null && (bool)rppP.GetValue(uacd, null);
            var origAA = aaP?.GetValue(uacd, null);
            var csList = csP?.GetValue(uacd, null) as IList;
            RuntimeLog.Info("uacd renderType=" + (rtP != null ? rtP.GetValue(uacd, null) : "?")
                + " postProc=" + origRpp + " aa=" + (origAA ?? "?")
                + " stack=" + (csList == null ? -1 : csList.Count));
        }

        void EnsureInputDiagTypes()
        {
            if (_inputDiagInit) return;
            _inputDiagInit = true;
            try
            {
                var asmCS = System.Reflection.Assembly.Load("Assembly-CSharp");
                if (asmCS != null)
                {
                    _ismType = asmCS.GetType("InputSystemManager");
                    _meshUiType = asmCS.GetType("HUDUber.MeshUIManager");
                    _myInputType = asmCS.GetType("MyInput");
                    _skillInputType = asmCS.GetType("SkillInputManager");
                    _lcWorldType = asmCS.GetType("LC_WorldManager");
                    _lcCursorType = asmCS.GetType("LC_CursorManager");
                }
                _inputSysType = Type.GetType("UnityEngine.InputSystem.InputSystem, Unity.InputSystem");
                _kbdType = Type.GetType("UnityEngine.InputSystem.Keyboard, Unity.InputSystem");
            }
            catch { }
        }

        static bool ReadNewKeyPressed(object kbd, string propName)
        {
            if (kbd == null) return false;
            try
            {
                var keyCtrl = kbd.GetType().GetProperty(propName)?.GetValue(kbd, null);
                if (keyCtrl == null) return false;
                return keyCtrl.GetType().GetProperty("isPressed")?.GetValue(keyCtrl, null) is bool b && b;
            }
            catch { return false; }
        }

        public void TickInputDiag()
        {
            try
            {
                EnsureInputDiagTypes();
                int legacyMask = (Input.GetKey(KeyCode.W) ? 1 : 0)
                    | (Input.GetKey(KeyCode.S) ? 2 : 0)
                    | (Input.GetKey(KeyCode.A) ? 4 : 0)
                    | (Input.GetKey(KeyCode.D) ? 8 : 0)
                    | (Input.GetKey(KeyCode.UpArrow) ? 16 : 0)
                    | (Input.GetKey(KeyCode.DownArrow) ? 32 : 0)
                    | (Input.GetKey(KeyCode.LeftArrow) ? 64 : 0)
                    | (Input.GetKey(KeyCode.RightArrow) ? 128 : 0);

                object kbd = _kbdType?.GetProperty("current", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null);
                int newMask = (ReadNewKeyPressed(kbd, "wKey") ? 1 : 0)
                    | (ReadNewKeyPressed(kbd, "sKey") ? 2 : 0)
                    | (ReadNewKeyPressed(kbd, "aKey") ? 4 : 0)
                    | (ReadNewKeyPressed(kbd, "dKey") ? 8 : 0)
                    | (ReadNewKeyPressed(kbd, "upArrowKey") ? 16 : 0)
                    | (ReadNewKeyPressed(kbd, "downArrowKey") ? 32 : 0)
                    | (ReadNewKeyPressed(kbd, "leftArrowKey") ? 64 : 0)
                    | (ReadNewKeyPressed(kbd, "rightArrowKey") ? 128 : 0);

                int actMask = 0;
                if (_ismType != null)
                {
                    var ism = FindMonoSingleton(_ismType);
                    var ln = _ismType.GetMethod("Obf_Ln", BindingFlags.Public | BindingFlags.Instance);
                    if (ism != null && ln != null)
                    {
                        if (ln.Invoke(ism, new object[] { "MoveForward" }) is bool f && f) actMask |= 1;
                        if (ln.Invoke(ism, new object[] { "MoveBackward" }) is bool b && b) actMask |= 2;
                        if (ln.Invoke(ism, new object[] { "MoveLeft" }) is bool l && l) actMask |= 4;
                        if (ln.Invoke(ism, new object[] { "MoveRight" }) is bool r && r) actMask |= 8;
                    }
                }

                int combined = legacyMask | (newMask << 8) | (actMask << 16);
                if (combined != _lastMoveSig)
                {
                    int prev = _lastMoveSig;
                    _lastMoveSig = combined;
                    if (prev != -1 || combined != 0)
                    {
                        RuntimeLog.Info($"inputDiag legacy=0x{legacyMask:X2} newKbd=0x{newMask:X2} act=0x{actMask:X} kbdNull={(kbd == null)} focused={Application.isFocused} ime={Input.imeIsSelected}");
                    }
                }
            }
            catch { }
        }

        public void LogClickHits()
        {
            try
            {
                bool lDown = Input.GetMouseButtonDown(0);
                bool rDown = Input.GetMouseButtonDown(1);
                if (!lDown && !rDown) return;
                EnsureInputDiagTypes();
                var sp = Input.mousePosition;
                string uiHits = QueryUiHits(sp, 8);
                string physHits = QueryPhysicsHits(sp, 8);
                string extra = "";
                try
                {
                    object meshClick = null;
                    if (_meshUiType != null)
                    {
                        var mui = FindMonoSingleton(_meshUiType);
                        var m = _meshUiType.GetMethod("OnClick", BindingFlags.Public | BindingFlags.Instance);
                        if (mui != null && m != null)
                        {
                            var ps = m.GetParameters();
                            meshClick = ps.Length == 1 && ps[0].ParameterType == typeof(Vector2)
                                ? m.Invoke(mui, new object[] { (Vector2)sp })
                                : m.Invoke(mui, new object[] { sp });
                        }
                    }
                    object overUi = null;
                    object oj = null, Oj = null, hj = null, jj = null, lj = null, Fj = null;
                    if (_myInputType != null)
                    {
                        var bf = BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic;
                        overUi = _myInputType.GetMethod("Obf_pN", bf)?.Invoke(null, new object[] { null });
                        oj = _myInputType.GetField("Obf_oj", bf)?.GetValue(null);
                        Oj = _myInputType.GetField("Obf_Oj", bf)?.GetValue(null);
                        hj = _myInputType.GetField("Obf_hj", bf)?.GetValue(null);
                        jj = _myInputType.GetField("Obf_jj", bf)?.GetValue(null);
                        lj = _myInputType.GetField("Obf_lj", bf)?.GetValue(null);
                        Fj = _myInputType.GetField("Obf_Fj", bf)?.GetValue(null);
                    }
                    object skillMode = null;
                    if (_skillInputType != null)
                    {
                        var si = FindMonoSingleton(_skillInputType);
                        if (si != null) skillMode = _skillInputType.GetMethod("Obf_Bo", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance)?.Invoke(si, null);
                    }
                    object curAllow = null, curDrag = null, wBlock = null;
                    if (_lcCursorType != null)
                    {
                        var lc = FindMonoSingleton(_lcCursorType);
                        if (lc != null)
                        {
                            curAllow = _lcCursorType.GetField("Obf_oK", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(lc);
                            curDrag = _lcCursorType.GetField("Obf_NK", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance)?.GetValue(lc);
                        }
                    }
                    if (_lcWorldType != null)
                    {
                        var lw = FindMonoSingleton(_lcWorldType);
                        if (lw != null) wBlock = _lcWorldType.GetMethod("Obf_kq", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance)?.Invoke(lw, null);
                    }
                    extra = $" btn={(lDown ? "L" : "R")} overUI={overUi} meshUI={meshClick} skillMode={skillMode} wBlock={wBlock} curAllow={curAllow} curDrag={curDrag} Fj={Fj} lj={lj} jj={jj} hj={hj} oj={oj} Oj={Oj}";
                }
                catch (Exception ex2) { extra = " extraErr=" + ex2.Message; }
                RuntimeLog.Info("click pos=" + sp + " screen=" + Screen.width + "x" + Screen.height
                    + extra + " ui=[" + uiHits + "] phys=[" + physHits + "]");
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("click " + ex);
            }
        }

        void DumpTmp()
        {
            try
            {
                int n = 0;
                foreach (var mb in Resources.FindObjectsOfTypeAll<MonoBehaviour>())
                {
                    if (mb == null || !mb.gameObject.activeInHierarchy) continue;
                    string tn = mb.GetType().Name;
                    if (!tn.Contains("TMP_Text") && !tn.Contains("TextMeshPro")) continue;
                    if (++n > 60) continue;

                    var t = mb.GetType();
                    string text = SafeGetProp(t, mb, "text") as string;
                    var font = SafeGetProp(t, mb, "font") as UnityEngine.Object;
                    var mat = SafeGetProp(t, mb, "fontSharedMaterial") as Material;
                    RuntimeLog.Info("TMP " + tn + " go=" + mb.gameObject.name
                        + " active=" + mb.gameObject.activeInHierarchy + " enabled=" + mb.enabled
                        + " textLen=" + (text == null ? -1 : text.Length)
                        + " font=" + (font == null ? "<null>" : font.name)
                        + " mat=" + (mat == null ? "<null>" : mat.name + "/" + (mat.shader == null ? "?" : mat.shader.name) + " supported=" + (mat.shader != null && mat.shader.isSupported))
                        + " color=" + SafeGetProp(t, mb, "color") + " alpha=" + SafeGetProp(t, mb, "alpha"));
                }
                RuntimeLog.Info("TMP total=" + n);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("tmp dump " + ex);
            }
        }

        void CheckAtlas()
        {
            if (_atlasChecked || Time.realtimeSinceStartup < 30f) return;
            if (Environment.GetEnvironmentVariable("RO3_ATLAS_CHECK") != "1") { _atlasChecked = true; return; }
            _atlasChecked = true;
            try
            {
                foreach (var tex in Resources.FindObjectsOfTypeAll<Texture2D>())
                {
                    if (tex == null || !tex.name.Contains("Atlas")) continue;
                    var tmp = BlitRead(tex, 256, 256);
                    var px = tmp.GetPixels32();
                    int nz = 0, maxA = 0, maxR = 0;
                    foreach (var c in px) { if (c.a > 0) nz++; if (c.a > maxA) maxA = c.a; if (c.r > maxR) maxR = c.r; }
                    RuntimeLog.Info("atlascheck " + tex.name + " " + tex.width + "x" + tex.height
                        + " fmt=" + tex.format + " nzAlpha=" + nz + "/" + px.Length + " maxA=" + maxA + " maxR=" + maxR);
                    UnityEngine.Object.Destroy(tmp);
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("atlascheck " + ex);
            }
        }

        void DumpBigUI()
        {
            if (_uiDumped || Time.realtimeSinceStartup < 35f) return;
            _uiDumped = true;
            try
            {
                foreach (var g in Resources.FindObjectsOfTypeAll<Graphic>())
                {
                    if (g == null || !g.gameObject.activeInHierarchy) continue;
                    var rt = g.rectTransform;
                    if (rt.rect.width < 400f && rt.rect.height < 400f) continue;
                    var mat = g.material;
                    RuntimeLog.Info("bigui " + g.GetType().Name + " go=" + g.gameObject.name
                        + " rect=" + rt.rect + " scale=" + rt.lossyScale
                        + " mat=" + (mat == null ? "null" : mat.name + "/" + mat.shader.name)
                        + " color=" + g.color
                        + " tex=" + (g.mainTexture == null ? "null" : g.mainTexture.name));
                }

                int csCount = 0, tmpInputCount = 0;
                var csList = new List<string>();
                foreach (var cs in Resources.FindObjectsOfTypeAll<CanvasScaler>())
                {
                    if (cs == null || !cs.gameObject.activeInHierarchy) continue;
                    csCount++;
                    if (csList.Count < 6)
                        csList.Add(cs.gameObject.name + ":" + cs.uiScaleMode + "@" + cs.referenceResolution.x + "x" + cs.referenceResolution.y + "/sf=" + cs.scaleFactor.ToString("F2"));
                }
                foreach (var mb in Resources.FindObjectsOfTypeAll<MonoBehaviour>())
                    if (mb != null && mb.gameObject.activeInHierarchy && mb.GetType().Name == "TMP_InputField") tmpInputCount++;
                RuntimeLog.Info("p4-ui canvasScalers=" + csCount + " [" + string.Join(",", csList) + "] tmpInputs=" + tmpInputCount
                    + " imeMode=" + Input.imeCompositionMode + " imeSelected=" + Input.imeIsSelected);

                LogLoginCloudHueDiagnostic();
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("bigui " + ex);
            }
        }

        static void LogLoginCloudHueDiagnostic()
        {
            var texSeen = new HashSet<string>();
            foreach (var tx in Resources.FindObjectsOfTypeAll<Texture2D>())
            {
                if (tx == null) continue;
                string tn = tx.name;
                if (!tn.StartsWith("Fx_Tex_cloud_") && tn != "Fx_Tex_bg_01" && !tn.StartsWith("Fx_Tex_blur_") && tn != "Tx_Tile_195_1") continue;
                if (!texSeen.Add(tn)) continue;
                try
                {
                    var tmp = BlitRead(tx, 32, 32);
                    var px = tmp.GetPixels32();
                    double rs = 0, gs = 0, bs = 0, ws = 0;
                    foreach (var c in px) { double w = c.a / 255.0; rs += c.r * w; gs += c.g * w; bs += c.b * w; ws += w; }
                    if (ws > 0.01)
                        RuntimeLog.Info("logintex " + tn + " " + tx.width + "x" + tx.height + " fmt=" + tx.format
                            + " awRGB=(" + (rs / ws).ToString("F1") + "," + (gs / ws).ToString("F1") + "," + (bs / ws).ToString("F1") + ") cov=" + (ws / px.Length).ToString("F2"));
                    UnityEngine.Object.Destroy(tmp);
                }
                catch { }
            }
        }

        void CensusRenderers()
        {
            try
            {
                int smr = 0, mr = 0, psr = 0, other = 0, active = 0;
                var shaderUse = new Dictionary<string, int>();
                foreach (var r in Resources.FindObjectsOfTypeAll<Renderer>())
                {
                    if (r == null) continue;
                    string tn = r.GetType().Name;
                    if (tn == "SkinnedMeshRenderer") smr++;
                    else if (tn == "MeshRenderer") mr++;
                    else if (tn == "ParticleSystemRenderer") psr++;
                    else other++;
                    if (r.gameObject.activeInHierarchy && r.enabled) active++;
                    var mats = r.sharedMaterials;
                    if (mats == null) continue;
                    foreach (var m in mats)
                    {
                        if (m == null || m.shader == null) continue;
                        string key = m.shader.name + (m.shader.isSupported ? "" : " [UNSUPPORTED]");
                        shaderUse[key] = shaderUse.ContainsKey(key) ? shaderUse[key] + 1 : 1;
                    }
                }
                var useParts = new List<string>();
                foreach (var kv in shaderUse) useParts.Add(kv.Key + " x" + kv.Value);
                useParts.Sort();
                string sig = smr + "/" + mr + "/" + psr + "/" + other + "/" + active + "|" + string.Join(",", useParts);
                if (sig == _lastCensusSig) return;
                _lastCensusSig = sig;
                RuntimeLog.Info("census SMR=" + smr + " MR=" + mr + " PSR=" + psr + " other=" + other + " activeEnabled=" + active + " shaders=" + string.Join(",", useParts));
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("census " + ex);
            }
        }

        void RaycastProbe()
        {
            try
            {
                var es = EventSystem.current;
                var lines = new List<string>();
                int raycasters = 0, raycastersOn = 0;
                foreach (var gr in Resources.FindObjectsOfTypeAll<GraphicRaycaster>())
                {
                    raycasters++;
                    if (gr.enabled && gr.gameObject.activeInHierarchy) raycastersOn++;
                }
                lines.Add("eventSystem=" + (es == null ? "null" : RuntimeConfig.GoPath(es.gameObject)) + " graphicRaycasters=" + raycastersOn + "/" + raycasters);

                var points = new[]
                {
                    new Vector2(0.5f, 0.5f), new Vector2(0.25f, 0.5f), new Vector2(0.75f, 0.5f),
                    new Vector2(0.32f, 0.44f), new Vector2(0.68f, 0.44f), new Vector2(0.5f, 0.38f)
                };
                foreach (var p in points)
                {
                    var sp = new Vector2(p.x * Screen.width, p.y * Screen.height);
                    lines.Add("pt=" + p + " ui=[" + QueryUiHits(sp, 5) + "] phys=[" + QueryPhysicsHits(sp, 5) + "]");
                }
                string sig = string.Join("\n", lines);
                if (sig == _lastProbeSig) return;
                _lastProbeSig = sig;
                foreach (var l in lines) RuntimeLog.Info("rayprobe " + l);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("rayprobe " + ex);
            }
        }

        static string QueryUiHits(Vector2 sp, int limit)
        {
            var es = EventSystem.current;
            if (es == null) return "no-EventSystem";
            var ped = new PointerEventData(es) { position = sp };
            var results = new List<RaycastResult>();
            es.RaycastAll(ped, results);
            if (results.Count == 0) return "none";
            var parts = new List<string>();
            for (int i = 0; i < results.Count && i < limit; i++)
                parts.Add(RuntimeConfig.GoPath(results[i].gameObject) + " d=" + results[i].depth);
            return string.Join(" > ", parts);
        }

        static string QueryPhysicsHits(Vector2 sp, int limit)
        {
            var cam = Camera.main;
            if (cam == null) return "no-camera";
            var hits = Physics.RaycastAll(cam.ScreenPointToRay(sp), 500f);
            if (hits.Length == 0) return "none";
            Array.Sort(hits, (a, b) => a.distance.CompareTo(b.distance));
            var parts = new List<string>();
            for (int i = 0; i < hits.Length && i < limit; i++)
                parts.Add(RuntimeConfig.GoPath(hits[i].collider.gameObject) + " dist=" + hits[i].distance.ToString("F1"));
            return string.Join(" > ", parts);
        }

        public void TickWorldDumpFlag()
        {
            string flag = System.IO.Path.Combine(RuntimeConfig.LogDir, "worlddump.flag");
            if (!System.IO.File.Exists(flag)) return;
            try { System.IO.File.Delete(flag); } catch { }
            var sb = new System.Text.StringBuilder();
            try
            {
                sb.AppendLine("=== SCENES ===");
                var active = UnityEngine.SceneManagement.SceneManager.GetActiveScene();
                for (int i = 0; i < UnityEngine.SceneManagement.SceneManager.sceneCount; i++)
                {
                    var sc = UnityEngine.SceneManagement.SceneManager.GetSceneAt(i);
                    sb.AppendLine($"scene[{i}] name={sc.name} loaded={sc.isLoaded} roots={sc.rootCount} active={sc == active}");
                }

                sb.AppendLine("=== RENDER SETTINGS ===");
                sb.AppendLine($"fog={RenderSettings.fog} mode={RenderSettings.fogMode} color={RenderSettings.fogColor} density={RenderSettings.fogDensity} start={RenderSettings.fogStartDistance} end={RenderSettings.fogEndDistance}");
                sb.AppendLine($"skybox={(RenderSettings.skybox == null ? "null" : RenderSettings.skybox.name + "/" + (RenderSettings.skybox.shader == null ? "null" : RenderSettings.skybox.shader.name))}");
                sb.AppendLine($"ambientMode={RenderSettings.ambientMode} ambientLight={RenderSettings.ambientLight}");

                sb.AppendLine("=== CAMERAS ===");
                foreach (var cam in Resources.FindObjectsOfTypeAll<Camera>())
                {
                    if (cam == null || !cam.gameObject.activeInHierarchy) continue;
                    sb.AppendLine($"cam {RuntimeConfig.GoPath(cam.gameObject)} en={cam.enabled} pos={cam.transform.position} rot={cam.transform.eulerAngles} fov={cam.fieldOfView} near={cam.nearClipPlane} far={cam.farClipPlane} clear={cam.clearFlags} bg={cam.backgroundColor} depth={cam.depth} mask=0x{cam.cullingMask:X} rt={(cam.targetTexture == null ? "screen" : cam.targetTexture.name + ":" + cam.targetTexture.width + "x" + cam.targetTexture.height)}");
                }

                sb.AppendLine("=== TERRAIN MATS ===");
                foreach (var mat in Resources.FindObjectsOfTypeAll<Material>())
                {
                    if (mat == null || mat.shader == null || !mat.shader.name.Contains("GPUDrivenTerrainAtlas")) continue;
                    var o2w = mat.HasProperty("_ObjectToWorldMatrix") ? mat.GetMatrix("_ObjectToWorldMatrix") : Matrix4x4.identity;
                    var tData = mat.HasProperty("_TerrainDataSize") ? mat.GetVector("_TerrainDataSize") : Vector4.zero;
                    var sq = mat.HasProperty("_SquareTerrainSize") ? mat.GetVector("_SquareTerrainSize") : Vector4.zero;
                    int clipCount = mat.HasProperty("_ClipmapCount") ? mat.GetInt("_ClipmapCount") : -1;
                    float splats = mat.HasProperty("_SplatCount") ? mat.GetFloat("_SplatCount") : -1f;
                    sb.AppendLine($"tMat id={mat.GetInstanceID()} name={mat.name} sh={mat.shader.name} sup={mat.shader.isSupported} H={TexTag(mat,"_HeightMap")} N={TexTag(mat,"_NormalMap")} S={TexTag(mat,"_SplatAtlas")} C1={TexTag(mat,"_Control")} C2={TexTag(mat,"_Control2")} RVT0={TexTag(mat,"_ClipmapVTs0")} HZ={TexTag(mat,"_HorizonTex")} Hole={TexTag(mat,"_TerrainHoleMap")} tData={tData} sq={sq} o2wPos={o2w.GetColumn(3)} clipCount={clipCount} splats={splats} kws=[{string.Join(",", mat.shaderKeywords)}]");
                }

                sb.AppendLine("=== ACTIVE RENDERERS (KEY/WHITE/TERRAIN/WATER/CLOUD/HUD/FX) ===");
                int rCount = 0;
                foreach (var r in Resources.FindObjectsOfTypeAll<Renderer>())
                {
                    if (r == null || !r.gameObject.activeInHierarchy || !r.enabled) continue;
                    var mats = r.sharedMaterials;
                    if (mats == null) continue;
                    string path = RuntimeConfig.GoPath(r.gameObject);
                    string pl = path.ToLowerInvariant();
                    bool interesting = pl.Contains("bobo") || pl.Contains("hud") || pl.Contains("meshui") || pl.Contains("water") || pl.Contains("cloud") || pl.Contains("fire") || pl.Contains("camp") || pl.Contains("terrain") || pl.Contains("sky");
                    foreach (var m in mats)
                    {
                        if (m == null || m.shader == null) { interesting = true; continue; }
                        string sn = m.shader.name;
                        if (sn.Contains("CloudSea") || sn.Contains("RoThreeWater") || sn.Contains("HudUber") || sn.Contains("HUD/") || sn.Contains("Terrain") || sn.Contains("Sky") || !m.shader.isSupported)
                            interesting = true;
                        else if (sn.Contains("ShowBase") && m.HasProperty("_BaseMap") && m.GetTexture("_BaseMap") == null)
                            interesting = true;
                    }
                    if (!interesting && rCount > 80) continue;
                    if (!interesting) continue;
                    rCount++;
                    if (rCount > 120) continue;
                    var mp = new List<string>();
                    foreach (var m in mats)
                    {
                        if (m == null) { mp.Add("null"); continue; }
                        string sn = m.shader == null ? "null" : m.shader.name + (m.shader.isSupported ? "" : "[UNSUP]");
                        string tx = "";
                        if (m.HasProperty("_SpriteTex")) tx += " sp=" + TexTag(m, "_SpriteTex");
                        if (m.HasProperty("_FontTex1")) tx += " f1=" + TexTag(m, "_FontTex1");
                        if (m.HasProperty("_BaseMap")) tx += " bm=" + TexTag(m, "_BaseMap");
                        if (m.HasProperty("_MainTex")) tx += " mt=" + TexTag(m, "_MainTex");
                        if (m.HasProperty("_Color")) tx += " c=" + m.GetColor("_Color");
                        if (m.HasProperty("_BaseColor")) tx += " bc=" + m.GetColor("_BaseColor");
                        mp.Add($"{m.name}({sn} rq={m.renderQueue}{tx})");
                    }
                    sb.AppendLine($"rnd {r.GetType().Name} {path} layer={r.gameObject.layer} pos={r.transform.position} bc={r.bounds.center} bs={r.bounds.size} mats=[{string.Join(" | ", mp)}]");
                }

                sb.AppendLine("=== HUD LAYER ===");
                var meshUiGo = GameObject.Find("MeshUILayer");
                if (meshUiGo != null)
                {
                    var mf = meshUiGo.GetComponent<MeshFilter>();
                    var mr = meshUiGo.GetComponent<MeshRenderer>();
                    sb.AppendLine($"MeshUILayer verts={(mf && mf.sharedMesh ? mf.sharedMesh.vertexCount : -1)} mat={(mr && mr.sharedMaterial ? mr.sharedMaterial.name + " sh=" + mr.sharedMaterial.shader.name + " sup=" + mr.sharedMaterial.shader.isSupported + " sp=" + TexTag(mr.sharedMaterial, "_SpriteTex") + " f1=" + TexTag(mr.sharedMaterial, "_FontTex1") + " f2=" + TexTag(mr.sharedMaterial, "_FontTex2") : "null")}");
                }
                else sb.AppendLine("MeshUILayer not found");

                sb.AppendLine("=== INPUT & MOVEMENT ===");
                sb.AppendLine($"GroundLayer={LayerMask.NameToLayer("Ground")} appFocused={Application.isFocused}");
                var poolCol = GameObject.Find("PooledColliderObject");
                if (poolCol != null) sb.AppendLine($"PooledColliderObject layer={poolCol.layer} pos={poolCol.transform.position} active={poolCol.activeInHierarchy}");
                var asmCS = System.Reflection.Assembly.Load("Assembly-CSharp");
                if (asmCS != null)
                {
                    var myIn = asmCS.GetType("MyInput");
                    if (myIn != null)
                    {
                        var bf = BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic;
                        string[] flds = { "Obf_lj", "Obf_jj", "Obf_zj", "Obf_Fj", "Obf_nj", "Obf_Nj", "Obf_oj", "Obf_Oj", "Obf_mj", "Obf_xj", "Obf_uj", "Obf_Pj", "Obf_Qj" };
                        var ps = new List<string>();
                        foreach (var fn in flds)
                        {
                            var f = myIn.GetField(fn, bf);
                            var v = f?.GetValue(null);
                            ps.Add(fn + "=" + (v is Delegate ? "Delegate(" + (v != null) + ")" : (v?.ToString() ?? "null")));
                        }
                        sb.AppendLine("MyInput: " + string.Join(" ", ps));
                    }
                    DumpSingletonState(sb, asmCS, "LC_WorldManager", new[] { "Obf_QL", "Obf_SL" }, new[] { "Obf_gq", "Obf_kq" });
                    DumpSingletonState(sb, asmCS, "LC_CursorManager", new[] { "Obf_oK", "Obf_NK", "Obf_nK" }, new string[0]);
                    DumpSingletonState(sb, asmCS, "InputSystemManager", new[] { "defaultSetting", "Obf_yI", "Obf_JI", "Obf_HI", "Obf_iI", "Obf_jI", "Obf_uI", "Obf_qI", "Obf_rI" }, new[] { "Obf_Gn", "Obf_Hn", "Obf_hn" });
                    var jsType = asmCS.GetType("MyJoyStick");
                    if (jsType != null)
                    {
                        foreach (var mb in Resources.FindObjectsOfTypeAll(jsType))
                        {
                            var comp = mb as MonoBehaviour;
                            if (comp == null) continue;
                            var bfi = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
                            sb.AppendLine($"MyJoyStick {RuntimeConfig.GoPath(comp.gameObject)} act={comp.gameObject.activeInHierarchy} en={comp.enabled} type={jsType.BaseType?.GetField("joystickType", bfi)?.GetValue(comp)} activated={jsType.BaseType?.GetField("_activated", bfi)?.GetValue(comp)} sel={jsType.BaseType?.GetField("Obf_Zb", bfi)?.GetValue(comp)}");
                            foreach (var evName in new[] { "onMoveStart", "onMove", "onMoveEnd" })
                            {
                                var evObj = jsType.BaseType?.GetField(evName, bfi)?.GetValue(comp);
                                if (evObj == null) { sb.AppendLine($"  {evName}=null"); continue; }
                                var pDetails = new List<string>();
                                var rDetails = new List<string>();
                                var mPersCnt = evObj.GetType().GetMethod("GetPersistentEventCount", BindingFlags.Public | BindingFlags.Instance);
                                var mPersTgt = evObj.GetType().GetMethod("GetPersistentTarget", BindingFlags.Public | BindingFlags.Instance);
                                var mPersMtd = evObj.GetType().GetMethod("GetPersistentMethodName", BindingFlags.Public | BindingFlags.Instance);
                                if (mPersCnt != null && mPersCnt.Invoke(evObj, null) is int pc)
                                {
                                    for (int pi = 0; pi < pc; pi++)
                                    {
                                        var tgt = mPersTgt?.Invoke(evObj, new object[] { pi });
                                        var mtd = mPersMtd?.Invoke(evObj, new object[] { pi });
                                        pDetails.Add($"{tgt?.GetType().Name}({(tgt is UnityEngine.Object uo ? uo.name : tgt?.ToString())}).{mtd}");
                                    }
                                }
                                var calls = typeof(UnityEngine.Events.UnityEventBase).GetField("m_Calls", bfi)?.GetValue(evObj);
                                var rList = calls?.GetType().GetField("m_RuntimeCalls", bfi)?.GetValue(calls) as IEnumerable;
                                if (rList != null)
                                {
                                    foreach (var rc in rList)
                                    {
                                        if (rc == null) { rDetails.Add("null"); continue; }
                                        var df = rc.GetType().GetField("Delegate", bfi) ?? rc.GetType().GetField("m_Delegate", bfi);
                                        var del = df?.GetValue(rc) as Delegate;
                                        if (del != null) rDetails.Add($"{del.Target?.GetType().FullName}.{del.Method?.Name}");
                                        else rDetails.Add(rc.GetType().FullName);
                                    }
                                }
                                sb.AppendLine($"  {evName}: pers=[{string.Join(", ", pDetails)}] run=[{string.Join(", ", rDetails)}]");
                            }
                        }
                    }
                    DumpLuaMoveDiag(sb);
                    DumpNearbyPlayerInfo(sb);
                    var ismType = asmCS.GetType("InputSystemManager");
                    var ism = FindMonoSingleton(ismType);
                    if (ism != null)
                    {
                        var dict = ismType.GetField("Obf_uI", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public)?.GetValue(ism) as IDictionary;
                        if (dict != null)
                        {
                            sb.AppendLine($"InputSystemManager.Obf_uI count={dict.Count}");
                            foreach (var k in new[] { "MoveForward", "MoveBackward", "MoveLeft", "MoveRight" })
                            {
                                if (dict.Contains(k))
                                {
                                    var act = dict[k];
                                    var at = act.GetType();
                                    var en = at.GetProperty("enabled")?.GetValue(act, null);
                                    var bds = at.GetProperty("bindings")?.GetValue(act, null) as IEnumerable;
                                    var ctrls = at.GetProperty("controls")?.GetValue(act, null) as ICollection;
                                    var amap = at.GetProperty("actionMap")?.GetValue(act, null);
                                    var mapEn = amap?.GetType().GetProperty("enabled")?.GetValue(amap, null);
                                    var phase = at.GetProperty("phase")?.GetValue(act, null);
                                    var actCtrl = at.GetProperty("activeControl")?.GetValue(act, null);
                                    var bp = new List<string>();
                                    if (bds != null) foreach (var b in bds) bp.Add(b.GetType().GetProperty("effectivePath")?.GetValue(b, null)?.ToString() ?? "?");
                                    sb.AppendLine($"  action {k}: enabled={en} mapEn={mapEn} controls={(ctrls == null ? -1 : ctrls.Count)} phase={phase} actCtrl={actCtrl} bindings=[{string.Join(",", bp)}]");
                                }
                                else sb.AppendLine($"  action {k}: MISSING");
                            }
                        }
                    }
                    EnsureInputDiagTypes();
                    if (_inputSysType != null)
                    {
                        var devs = _inputSysType.GetProperty("devices", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null) as IEnumerable;
                        var dl = new List<string>();
                        if (devs != null) foreach (var dv in devs)
                        {
                            var dt = dv.GetType();
                            dl.Add($"{dt.Name}:{dt.GetProperty("name")?.GetValue(dv, null)}(en={dt.GetProperty("enabled")?.GetValue(dv, null)},added={dt.GetProperty("added")?.GetValue(dv, null)},upd={dt.GetProperty("lastUpdateTime")?.GetValue(dv, null)})");
                        }
                        sb.AppendLine($"InputSystem.devices=[{string.Join(", ", dl)}]");
                    }
                    if (_kbdType != null)
                    {
                        var kbd = _kbdType.GetProperty("current", BindingFlags.Public | BindingFlags.Static)?.GetValue(null, null);
                        sb.AppendLine($"Keyboard.current={(kbd == null ? "null" : kbd + " w=" + ReadNewKeyPressed(kbd, "wKey") + " s=" + ReadNewKeyPressed(kbd, "sKey") + " a=" + ReadNewKeyPressed(kbd, "aKey") + " d=" + ReadNewKeyPressed(kbd, "dKey"))}");
                    }
                }

                sb.AppendLine("=== NEARBY CHARACTER RENDERERS (WITHIN 40M OF 347,-8,293) ===");
                Vector3 probeCenter = new Vector3(347.26f, -8.43f, 293.01f);
                int charCount = 0;
                foreach (var r in Resources.FindObjectsOfTypeAll<Renderer>())
                {
                    if (r == null || !r.gameObject.activeInHierarchy || !r.enabled) continue;
                    if ((r.bounds.center - probeCenter).sqrMagnitude > 40f * 40f) continue;
                    var mats = r.sharedMaterials;
                    if (mats == null) continue;
                    bool isChar = false;
                    foreach (var m in mats) if (m != null && m.shader != null && m.shader.name.Contains("3DCharacter")) { isChar = true; break; }
                    if (!isChar) continue;
                    if (++charCount > 40) continue;
                    var mp = new List<string>();
                    foreach (var m in mats)
                    {
                        if (m == null) continue;
                        string bm = m.HasProperty("_BaseMap") ? TexTag(m, "_BaseMap") : "-";
                        string bc = m.HasProperty("_BaseColor") ? m.GetColor("_BaseColor").ToString() : "-";
                        string em = m.HasProperty("_EmissionColor") ? m.GetColor("_EmissionColor").ToString() : "-";
                        string ri = m.HasProperty("_RimIntensity") ? m.GetFloat("_RimIntensity").ToString("F2") : "-";
                        string al = m.HasProperty("_Alpha") ? m.GetFloat("_Alpha").ToString("F2") : "-";
                        mp.Add($"{m.name}({m.shader?.name} bm={bm} bc={bc} em={em} rim={ri} a={al})");
                    }
                    sb.AppendLine($"char {RuntimeConfig.GoPath(r.gameObject)} pos={r.transform.position} [{string.Join(" | ", mp)}]");
                }

                sb.AppendLine("=== TERRAIN RAYCAST HEIGHT GRID (vs water y=-8.70) ===");
                for (int dz = -20; dz <= 20; dz += 10)
                {
                    var row = new List<string>();
                    for (int dx = -20; dx <= 20; dx += 10)
                    {
                        Vector3 orig = new Vector3(347.26f + dx, 80f, 293.01f + dz);
                        if (Physics.Raycast(orig, Vector3.down, out var hit, 200f))
                            row.Add($"({dx},{dz}):{hit.point.y:F2}L{hit.collider.gameObject.layer}");
                        else row.Add($"({dx},{dz}):miss");
                    }
                    sb.AppendLine("  " + string.Join(" ", row));
                }

                sb.AppendLine("=== STREAMING ROOT SUMMARY ===");
                var sr = GameObject.Find("StreamingRoot");
                if (sr != null)
                {
                    int totalKids = sr.transform.childCount, activeKids = 0;
                    var srShaders = new Dictionary<string, int>();
                    var nullList = new List<string>();
                    for (int ci = 0; ci < totalKids; ci++)
                    {
                        var ch = sr.transform.GetChild(ci);
                        if (ch.gameObject.activeInHierarchy) activeKids++;
                        foreach (var rr in ch.GetComponentsInChildren<Renderer>(true))
                            foreach (var mm in rr.sharedMaterials)
                            {
                                string sn = mm?.shader?.name ?? "null";
                                srShaders[sn] = srShaders.TryGetValue(sn, out var cnt) ? cnt + 1 : 1;
                                if (mm == null || mm.shader == null)
                                    nullList.Add($"{RuntimeConfig.GoPath(rr.gameObject)}[{rr.GetType().Name} act={rr.gameObject.activeInHierarchy} mat={(mm == null ? "null" : mm.name)}]");
                                else if (sn == "Base/RoThreeWater" && mm.name.Contains("prtfiled08"))
                                    DumpWaterMatProps(sb, mm);
                            }
                    }
                    var ss = new List<string>();
                    foreach (var kv in srShaders) ss.Add($"{kv.Key}x{kv.Value}");
                    sb.AppendLine($"StreamingRoot children={totalKids} active={activeKids} shaders=[{string.Join(", ", ss)}]");
                    foreach (var nl in nullList) sb.AppendLine("  nullShader: " + nl);
                }
                else sb.AppendLine("StreamingRoot not found");

                sb.AppendLine("=== MINIMAP & BOTTOM-LEFT UI ===");
                var mmGo = GameObject.Find("UI_Sys_Main_MiniMapWidget_PC(Clone)");
                if (mmGo != null)
                {
                    foreach (var tr in mmGo.GetComponentsInChildren<Transform>(true))
                    {
                        var ri = tr.GetComponent<RawImage>();
                        var im = tr.GetComponent<Image>();
                        var mk = tr.GetComponent<Mask>();
                        var rmk = tr.GetComponent<RectMask2D>();
                        var cg = tr.GetComponent<CanvasGroup>();
                        if (ri == null && im == null && mk == null && rmk == null && cg == null) continue;
                        string info = $"  mm act={tr.gameObject.activeSelf}/{tr.gameObject.activeInHierarchy} {tr.name}";
                        if (ri != null) info += $" Raw(en={ri.enabled} tex={(ri.texture == null ? "null" : ri.texture.name + ":" + ri.texture.width + "x" + ri.texture.height)} mat={(ri.material ? ri.material.name + "/" + ri.material.shader?.name : "null")} c={ri.color})";
                        if (im != null) info += $" Img(en={im.enabled} sp={(im.sprite ? im.sprite.name : "null")} mat={(im.material ? im.material.name + "/" + im.material.shader?.name : "null")} c={im.color})";
                        if (mk != null) info += $" Mask(en={mk.enabled} show={mk.showMaskGraphic})";
                        if (rmk != null) info += $" RectMask(en={rmk.enabled})";
                        if (cg != null) info += $" CG(a={cg.alpha})";
                        sb.AppendLine(info);
                    }
                }
                else sb.AppendLine("UI_Sys_Main_MiniMapWidget_PC(Clone) not found");
                foreach (var ri in Resources.FindObjectsOfTypeAll<RawImage>())
                {
                    if (ri == null || !ri.gameObject.activeInHierarchy) continue;
                    string gp = RuntimeConfig.GoPath(ri.gameObject);
                    if (gp.ToLowerInvariant().Contains("map") || gp.ToLowerInvariant().Contains("mini"))
                        sb.AppendLine($"RawImage {gp} tex={(ri.texture == null ? "null" : ri.texture.name + ":" + ri.texture.width + "x" + ri.texture.height + ":" + ri.texture.GetType().Name)} mat={(ri.material == null ? "null" : ri.material.name + "/" + (ri.material.shader == null ? "null" : ri.material.shader.name))} color={ri.color}");
                }
                foreach (var img in Resources.FindObjectsOfTypeAll<Image>())
                {
                    if (img == null || !img.gameObject.activeInHierarchy) continue;
                    string gp = RuntimeConfig.GoPath(img.gameObject);
                    string gl = gp.ToLowerInvariant();
                    if (gl.Contains("minimap") || gl.Contains("map_bg") || gl.Contains("mapmask"))
                        sb.AppendLine($"Image {gp} sp={(img.sprite == null ? "null" : img.sprite.name)} mat={(img.material == null ? "null" : img.material.name + "/" + (img.material.shader == null ? "null" : img.material.shader.name))} color={img.color} mask={img.GetComponent<Mask>() != null}");
                }
                foreach (var mb in Resources.FindObjectsOfTypeAll<MonoBehaviour>())
                {
                    if (mb == null || !mb.gameObject.activeInHierarchy) continue;
                    if (!mb.GetType().Name.Contains("TextMeshPro")) continue;
                    string txt = SafeGetProp(mb.GetType(), mb, "text") as string ?? "";
                    if (txt.Contains("BASE") || txt.Contains("JOB") || txt.Contains("Insert") || txt.Contains("UID:"))
                    {
                        var rt = mb.GetComponent<RectTransform>();
                        sb.AppendLine($"TMP {RuntimeConfig.GoPath(mb.gameObject)} text='{txt}' pos={(rt ? rt.position.ToString() : "?")} rect={(rt ? rt.rect.ToString() : "?")}");
                    }
                }
            }
            catch (Exception ex)
            {
                sb.AppendLine("EXCEPTION: " + ex);
            }
            string outPath = System.IO.Path.Combine(RuntimeConfig.LogDir, "worlddump.log");
            System.IO.File.WriteAllText(outPath, sb.ToString());
            RuntimeLog.Info("worlddump -> " + outPath + " bytes=" + sb.Length);
        }

        static void DumpWaterMatProps(System.Text.StringBuilder sb, Material m)
        {
            if (m == null) return;
            var ps = new List<string>();
            foreach (var pn in new[] { "_WaterColor", "_LowWaterColor", "_SpecularColor", "_FoamColor", "_Color" })
                if (m.HasProperty(pn)) ps.Add($"{pn}={m.GetColor(pn)}");
            foreach (var pn in new[] { "_DepthFade", "_NormalScale", "_UseWaterCaustic", "_CausticIntensity", "_HeightCaustic", "_SpecularIntensity", "_SpecularSmoothness", "_Distort" })
                if (m.HasProperty(pn)) ps.Add($"{pn}={m.GetFloat(pn):F3}");
            foreach (var pn in new[] { "_NormalTex", "_CausticTex", "_MainTex" })
                if (m.HasProperty(pn)) ps.Add($"{pn}={TexTag(m, pn)}");
            sb.AppendLine($"  waterMat {m.name} rq={m.renderQueue} {string.Join(" ", ps)} kws=[{string.Join(",", m.shaderKeywords)}]");
        }

        static void DumpNearbyPlayerInfo(System.Text.StringBuilder sb)
        {
            try
            {
                Vector3 c = new Vector3(347.26f, -8.43f, 293.01f);
                foreach (var go in Resources.FindObjectsOfTypeAll<GameObject>())
                {
                    if (go == null || !go.activeInHierarchy) continue;
                    if (!go.name.StartsWith("Unit_Model")) continue;
                    if ((go.transform.position - c).sqrMagnitude > 10f * 10f) continue;
                    var comps = new List<string>();
                    foreach (var cp in go.GetComponentsInChildren<Component>(false))
                    {
                        if (cp == null) continue;
                        string tn = cp.GetType().Name;
                        if (tn == "Transform" || tn == "SkinnedMeshRenderer" || tn == "MeshFilter" || tn == "MeshRenderer") continue;
                        if (!comps.Contains(tn)) comps.Add(tn);
                    }
                    sb.AppendLine($"UnitNearSpawn {go.name} pos={go.transform.position} comps=[{string.Join(",", comps)}]");
                }
            }
            catch (Exception e) { sb.AppendLine("DumpNearbyPlayerInfo ERR: " + e.Message); }
        }

        static object GetLuaEnvAndDoString(out MethodInfo doStr)
        {
            doStr = null;
            var mgrType = Type.GetType("LA_LuaManager, Assembly-CSharp");
            if (mgrType == null) return null;
            var mgr = UnityEngine.Object.FindObjectOfType(mgrType);
            if (mgr == null) return null;
            var field = mgrType.GetField("Obf_Dc", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            var env = field?.GetValue(mgr);
            if (env == null) return null;
            foreach (var m in env.GetType().GetMethods(BindingFlags.Instance | BindingFlags.Public))
            {
                var ps = m.GetParameters();
                if (m.Name == "Obf_QTA" && ps.Length == 3 && ps[0].ParameterType == typeof(string))
                { doStr = m; return env; }
            }
            return null;
        }

        static void RunTraceDrive()
        {
            var sb = new System.Text.StringBuilder();
            try
            {
                var env = GetLuaEnvAndDoString(out var doStr);
                if (env == null || doStr == null) { sb.AppendLine("lua env missing"); }
                var asmCS = System.Reflection.Assembly.Load("Assembly-CSharp");
                var jsType = asmCS?.GetType("MyJoyStick");
                MonoBehaviour activeJs = null;
                if (jsType != null)
                {
                    foreach (var mb in Resources.FindObjectsOfTypeAll(jsType))
                    {
                        var comp = mb as MonoBehaviour;
                        if (comp != null && comp.gameObject.activeInHierarchy && comp.enabled) { activeJs = comp; break; }
                    }
                }
                sb.AppendLine($"Time.time={Time.time:F3} unscaled={Time.unscaledTime:F3} rt={Time.realtimeSinceStartup:F3} scale={Time.timeScale:F3} activeJs={(activeJs == null ? "null" : RuntimeConfig.GoPath(activeJs.gameObject))}");
                const string luaBefore = @"
local out = {}
local function add(s) out[#out+1] = tostring(s) end
local function dumpScalars(label, t)
  if type(t) ~= 'table' then add(label..'='..type(t)..':'..tostring(t)) return end
  local ks = {}
  for k, v in pairs(t) do
    local tv = type(v)
    if tv == 'boolean' or tv == 'number' or tv == 'string' then ks[#ks+1] = tostring(k)..'='..tostring(v)
    elseif tv == 'table' then
      local cn = rawget(v, '__cname')
      if cn then ks[#ks+1] = tostring(k)..'=<'..tostring(cn)..'>' end
    end
  end
  table.sort(ks)
  add(label..' {'..table.concat(ks, ', ')..'}')
end
local function cnt(t) if type(t) ~= 'table' then return -1 end local n=0 for _ in pairs(t) do n=n+1 end return n end
local okUm, um = pcall(function() return LC_UnitManager:GetInstance() end)
local su = nil
if okUm and um then
  su = um:GetLocalPlayer()
  add('um tables:')
  for k, v in pairs(um) do
    if type(v) == 'table' and k ~= 'class' then add('  um.'..tostring(k)..' n='..cnt(v)) end
  end
  local times = {}
  local foundSu = {}
  for k, v in pairs(um) do
    if type(v) == 'table' and k ~= 'class' then
      local n = 0
      for uk, uv in pairs(v) do
        if uv == su then foundSu[#foundSu+1] = 'um.'..tostring(k)..'['..tostring(uk)..']' end
        if type(uv) == 'table' and rawget(uv, 'm_fLastUpdateTime') and n < 5 then
          n = n + 1
          times[#times+1] = tostring(k)..'.'..tostring(rawget(uv,'__cname'))..'(id='..tostring(rawget(uv,'m_kUUID'))..',t='..tostring(rawget(uv,'m_fLastUpdateTime'))..',mv='..tostring(rawget(uv,'m_kMovement') and rawget(uv.m_kMovement,'m_bNeedUpdate'))..',disp='..tostring(rawget(uv,'m_kDisplay') ~= nil)..')'
        end
      end
    end
  end
  add('suInUm=['..table.concat(foundSu, ', ')..']')
  add('sampleUnits=['..table.concat(times, '; ')..']')
end
if su and su.m_kMovement then
  local mv = su.m_kMovement
  dumpScalars('mv_before', mv)
  dumpScalars('joyCtrl', mv.m_kController_Joystick)
  dumpScalars('astarCtrl', mv.m_kController_AStar)
  dumpScalars('mvPos', mv.m_kMovementPosition)
  local sys = mv.m_kTargetCompSystem
  if type(sys) == 'table' then
    add('moveSys='..tostring(rawget(sys,'__cname')))
    dumpScalars('moveSysScalars', sys)
    local foundMv = {}
    for k, v in pairs(sys) do
      if type(v) == 'table' and k ~= 'class' then
        local n = cnt(v)
        local hit = false
        local mvNeedTrue = 0
        for mk, mv2 in pairs(v) do
          if mv2 == mv or mk == mv then hit = true end
          if type(mv2) == 'table' and rawget(mv2, 'm_bNeedUpdate') == true then mvNeedTrue = mvNeedTrue + 1 end
        end
        add('  moveSys.'..tostring(k)..' n='..n..' hasSelfMv='..tostring(hit)..' needUpdTrue='..mvNeedTrue)
        if hit then foundMv[#foundMv+1] = tostring(k) end
      end
    end
    add('selfMvInMoveSys=['..table.concat(foundMv, ', ')..']')
  else
    add('moveSys type='..type(sys)..' val='..tostring(sys))
    if type(sys) == 'string' and package.loaded[sys] then
      add('pkg['..sys..'] type='..type(package.loaded[sys]))
      dumpScalars('pkgMoveSys', package.loaded[sys])
    end
  end
end
if _G.LC_Move_System then
  local lms = _G.LC_Move_System
  local okI, li = pcall(function() return lms.GetInstance and lms:GetInstance() end)
  add('LC_Move_System inst ok='..tostring(okI)..' same='..tostring(li == lms)..' type='..type(li))
  if okI and type(li) == 'table' then
    for k, v in pairs(li) do
      if type(v) == 'table' and k ~= 'class' then add('  lms.'..tostring(k)..' n='..cnt(v)) end
    end
  end
end
-- Also check LC_UniqueUpdateComp_System and all systems in system manager
local sysGlobals = {}
for k, v in pairs(_G) do
  local sk = tostring(k)
  if string.find(sk, '_System') or string.find(sk, 'UpdateMgr') or string.find(sk, 'UpdateManager') or string.find(sk, 'UnitUpdate') or string.find(sk, 'WorldSystem') or string.find(sk, 'EntityMgr') or string.find(sk, 'EntityManager') then
    if type(v) == 'table' then sysGlobals[#sysGlobals+1] = sk end
  end
end
table.sort(sysGlobals)
add('sysGlobals=['..table.concat(sysGlobals, ', ')..']')
return table.concat(out, '\n')
";
                if (doStr != null)
                {
                    var rb = doStr.Invoke(env, new object[] { luaBefore, "td", null }) as object[];
                    sb.AppendLine("=== BEFORE ===");
                    sb.AppendLine(rb != null && rb.Length > 0 ? (rb[0]?.ToString() ?? "null") : "empty");
                }
                if (activeJs != null)
                {
                    var bfi = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
                    var onS = jsType.BaseType?.GetField("onMoveStart", bfi)?.GetValue(activeJs);
                    var onM = jsType.BaseType?.GetField("onMove", bfi)?.GetValue(activeJs);
                    var onE = jsType.BaseType?.GetField("onMoveEnd", bfi)?.GetValue(activeJs);
                    onS?.GetType().GetMethod("Invoke", BindingFlags.Public | BindingFlags.Instance)?.Invoke(onS, null);
                    onM?.GetType().GetMethod("Invoke", BindingFlags.Public | BindingFlags.Instance)?.Invoke(onM, new object[] { new Vector2(0f, 1f) });
                    if (doStr != null)
                    {
                        const string luaMid = @"
local su = LC_UnitManager:GetInstance():GetLocalPlayer()
local mv = su and su.m_kMovement
local st = su and su.m_kCurrentState
local out = {}
out[#out+1] = 'mid_state='..tostring(st and rawget(st,'__cname'))..' curType='..tostring(su and su.m_kCurrentStateType)..' defType='..tostring(su and su.m_kDefaultStateType)
out[#out+1] = 'mid_mv_active='..tostring(mv and mv.m_bActive)..' needUpd='..tostring(mv and mv.m_bNeedUpdate)..' moving='..tostring(mv and mv.m_bIsMoving)..' dirState='..tostring(mv and mv.m_kDirMoveState)..' lastUpd='..tostring(su and su.m_fLastUpdateTime)
if mv and mv.m_kController_Joystick then
  local jc = mv.m_kController_Joystick
  local ks = {}
  for k,v in pairs(jc) do local tv=type(v) if tv=='boolean' or tv=='number' or tv=='string' then ks[#ks+1]=tostring(k)..'='..tostring(v) end end
  table.sort(ks)
  out[#out+1] = 'mid_joyCtrl={'..table.concat(ks,', ')..'}'
end
if mv and mv.m_kMovementPosition then
  local mp = mv.m_kMovementPosition
  local ks = {}
  for k,v in pairs(mp) do local tv=type(v) if tv=='boolean' or tv=='number' or tv=='string' then ks[#ks+1]=tostring(k)..'='..tostring(v) end end
  table.sort(ks)
  out[#out+1] = 'mid_mvPos={'..table.concat(ks,', ')..'}'
end
return table.concat(out, '\n')
";
                        var rm = doStr.Invoke(env, new object[] { luaMid, "td", null }) as object[];
                        sb.AppendLine("=== MID (AFTER onMove(0,1), BEFORE onMoveEnd) ===");
                        sb.AppendLine(rm != null && rm.Length > 0 ? (rm[0]?.ToString() ?? "null") : "empty");
                    }
                    onE?.GetType().GetMethod("Invoke", BindingFlags.Public | BindingFlags.Instance)?.Invoke(onE, null);
                    // Also check m_kSystemManager or LC_UnitManager global update registrations
                    if (doStr != null)
                    {
                        const string luaSys = @"
local out = {}
local function add(s) out[#out+1] = tostring(s) end
local su = LC_UnitManager:GetInstance():GetLocalPlayer()
local mv = su and su.m_kMovement
local function scanTable(name, t, depth)
  if type(t) ~= 'table' or depth > 2 then return end
  for k, v in pairs(t) do
    if v == su then add('REF_SU '..name..'.'..tostring(k)) end
    if v == mv then add('REF_MV '..name..'.'..tostring(k)) end
    if type(v) == 'table' and k ~= 'class' and k ~= '__index' and k ~= 'm_kUnit' and k ~= 'm_kMovement' and depth < 2 then
      local n = 0 for _ in pairs(v) do n=n+1 if n>200 then break end end
      if n <= 200 then scanTable(name..'.'..tostring(k), v, depth+1) end
    end
  end
end
for _, gn in ipairs({'LC_SystemManager','LC_ECS','LC_ComponentSystemManager','LC_Move_System','LC_SimpleMove_System','LC_UnitManager','LC_WorldManager','LC_UpdateManager','LC_GameMain','LC_LogicMain'}) do
  local g = _G[gn]
  if type(g) == 'table' then
    local inst = nil
    pcall(function() if g.GetInstance then inst = g:GetInstance() end end)
    add('GLOBAL '..gn..' hasInst='..tostring(inst ~= nil))
    scanTable(gn, g, 0)
    if inst and inst ~= g then scanTable(gn..':inst', inst, 0) end
  end
end
-- Check package.loaded['lc_move_system'] and LC_Component_System
if _G.LC_Move_System and type(_G.LC_Move_System.m_kCompList) == 'table' then
  add('LC_Move_System.m_kCompList n='..#_G.LC_Move_System.m_kCompList)
end
if mv and mv.m_kTargetCompSystem and type(mv.m_kTargetCompSystem) == 'string' then
  add('mv.m_kTargetCompSystem='..mv.m_kTargetCompSystem)
end
-- Check update methods on su & mv
local suMt = su and getmetatable(su)
local mvMt = mv and getmetatable(mv)
if suMt and suMt.__index then
  local fns = {}
  for k,v in pairs(suMt.__index) do if type(v)=='function' and (string.find(tostring(k),'Update') or string.find(tostring(k),'Tick')) then fns[#fns+1]=tostring(k) end end
  table.sort(fns)
  add('su updateFns=['..table.concat(fns,',')..']')
end
if mvMt and mvMt.__index then
  local fns = {}
  for k,v in pairs(mvMt.__index) do if type(v)=='function' and (string.find(tostring(k),'Update') or string.find(tostring(k),'Tick')) then fns[#fns+1]=tostring(k) end end
  table.sort(fns)
  add('mv updateFns=['..table.concat(fns,',')..']')
end
return table.concat(out, '\n')
";
                        var rs = doStr.Invoke(env, new object[] { luaSys, "td", null }) as object[];
                        sb.AppendLine("=== REFS & SYSTEMS ===");
                        sb.AppendLine(rs != null && rs.Length > 0 ? (rs[0]?.ToString() ?? "null") : "empty");
                    }
                }
            }
            catch (Exception e) { sb.AppendLine("RunTraceDrive ERR: " + e); }
            string outPath = System.IO.Path.Combine(RuntimeConfig.LogDir, "tracedrive.log");
            System.IO.File.WriteAllText(outPath, sb.ToString());
            RuntimeLog.Info("tracedrive -> " + outPath + " bytes=" + sb.Length);
        }

        static void DumpLuaMoveDiag(System.Text.StringBuilder sb)
        {
            try
            {
                var env = GetLuaEnvAndDoString(out var doStr);
                if (env == null || doStr == null) { sb.AppendLine("LuaMoveDiag: env/Obf_QTA null"); return; }
                const string lua = @"
local out = {}
local function add(s) out[#out+1] = tostring(s) end
local function dumpTbl(label, t)
  if type(t) ~= 'table' and type(t) ~= 'userdata' then add(label .. '=' .. type(t) .. ':' .. tostring(t)) return end
  local ks = {}
  local ok = pcall(function()
    for k, v in pairs(t) do
      local sk = tostring(k)
      local tv = type(v)
      if tv == 'number' or tv == 'boolean' or tv == 'string' then
        ks[#ks+1] = sk .. '=' .. tostring(v)
      elseif tv == 'userdata' then
        ks[#ks+1] = sk .. '=ud'
      elseif tv == 'table' then
        ks[#ks+1] = sk .. '=tbl'
      end
      if #ks >= 40 then break end
    end
  end)
  table.sort(ks)
  add(label .. (ok and '' or '(err)') .. ': {' .. table.concat(ks, ', ') .. '}')
end
if NW_NetworkManager then
  local mt = getmetatable(NW_NetworkManager)
  local idx = mt and mt.__index or NW_NetworkManager
  if not _G.__diag_send_spy and type(idx.SendMessageToGameServer) == 'function' then
    _G.__diag_send_spy = { count = 0, ids = {} }
    local orig = idx.SendMessageToGameServer
    idx.SendMessageToGameServer = function(self, msgId, ...)
      local s = _G.__diag_send_spy
      s.count = s.count + 1
      s.ids[#s.ids+1] = tostring(msgId) .. '(' .. tostring(select(1, ...)) .. ')'
      if #s.ids > 20 then table.remove(s.ids, 1) end
      return orig(self, msgId, ...)
    end
  end
  local sp = _G.__diag_send_spy
  if sp then add('sendSpy count=' .. sp.count .. ' last=[' .. table.concat(sp.ids, ',') .. ']') end
end
local globals = {}
for k, v in pairs(_G) do
  local sk = tostring(k)
  if string.find(sk, 'JoyStick') or string.find(sk, 'Move') or string.find(sk, 'Control') or string.find(sk, 'Self') or string.find(sk, 'UnitMgr') or string.find(sk, 'UnitManager') or string.find(sk, 'PlayerManager') or string.find(sk, 'WorldManager') or string.find(sk, 'Input') then
    if type(v) == 'table' or type(v) == 'function' then globals[#globals+1] = sk .. '(' .. type(v) .. ')' end
  end
end
table.sort(globals)
add('globals(' .. #globals .. '): ' .. table.concat(globals, ', '))
if Lua_AssetManager and Lua_AssetManager.GetInstance then
  local ok, am = pcall(function() return Lua_AssetManager:GetInstance() end)
  if ok and am then
    dumpTbl('assetMgr', am)
    if am.m_kPlayer then dumpTbl('player', am.m_kPlayer) end
  end
end
if LC_UnitManager and LC_UnitManager.GetInstance then
  local ok, um = pcall(function() return LC_UnitManager:GetInstance() end)
  if ok and um then
    dumpTbl('unitMgr', um)
    for _, mn in ipairs({'GetSelfUnit', 'GetMainPlayer', 'GetLocalPlayer', 'GetSelf'}) do
      if type(um[mn]) == 'function' then
        local ok2, su = pcall(function() return um[mn](um) end)
        if ok2 and su then
          dumpTbl('um:' .. mn, su)
          break
        end
      end
    end
  end
end
for _, pkg in ipairs({
  'UI/Main/Controllers/UI_Sys_Main_JoyStickMoveWidget_PCCtrl',
  'UI/Main/Controllers/UI_Sys_Main_JoyStickMoveWidgetBaseCtrl',
  'Logic/StateMachine/LC_State_Unit_Walk'
}) do
  local m = package.loaded[pkg]
  if type(m) == 'table' then
    local fns = {}
    for k, v in pairs(m) do if type(v) == 'function' then fns[#fns+1] = tostring(k) end end
    table.sort(fns)
    add('pkg ' .. pkg .. ' fns=[' .. table.concat(fns, ',') .. ']')
    dumpTbl('pkgVal ' .. pkg, m)
  else
    add('pkg ' .. pkg .. ' = ' .. type(m))
  end
end
local okU, res = pcall(function()
  local uiMgr = UI_Manager and UI_Manager.GetInstance and UI_Manager:GetInstance()
  if not uiMgr then return 'no UI_Manager' end
  for _, nm in ipairs({'UI_Sys_Main_JoyStickMoveWidget', 'UI_Sys_MainWidget_PC'}) do
    if type(uiMgr.GetUI) == 'function' then
      local ok2, w = pcall(function() return uiMgr:GetUI(nm) end)
      if ok2 and w then dumpTbl('ui:' .. nm, w) end
    end
  end
  return 'ok'
end)
add('uiCheck=' .. tostring(okU) .. '/' .. tostring(res))
return table.concat(out, '\n')
";
                var r = doStr.Invoke(env, new object[] { lua, "mvdiag", null }) as object[];
                sb.AppendLine("=== LUA MOVE DIAG ===");
                sb.AppendLine(r != null && r.Length > 0 ? (r[0]?.ToString() ?? "null") : "empty");
            }
            catch (Exception e) { sb.AppendLine("LuaMoveDiag ERR: " + e); }
        }

        static object FindMonoSingleton(Type t)
        {
            if (t == null) return null;
            for (var bt = t; bt != null; bt = bt.BaseType)
            {
                var p = bt.GetProperty("Instance", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.DeclaredOnly);
                if (p != null) { try { var v = p.GetValue(null, null); if (v != null) return v; } catch { } }
                var f = bt.GetField("m_instance", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.DeclaredOnly)
                    ?? bt.GetField("_instance", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.DeclaredOnly);
                if (f != null) { try { var v = f.GetValue(null); if (v != null) return v; } catch { } }
            }
            return UnityEngine.Object.FindObjectOfType(t);
        }

        static void DumpSingletonState(System.Text.StringBuilder sb, Assembly asm, string typeName, string[] fields, string[] methods)
        {
            var t = asm.GetType(typeName);
            var inst = FindMonoSingleton(t);
            if (inst == null) { sb.AppendLine($"{typeName}: inst=null"); return; }
            var bf = BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic;
            var parts = new List<string>();
            foreach (var fn in fields)
            {
                var f = t.GetField(fn, bf);
                var v = f?.GetValue(inst);
                if (v is IDictionary d) parts.Add($"{fn}=Dict({d.Count})");
                else parts.Add($"{fn}={(v == null ? "null" : (v is UnityEngine.Object uo ? uo.name : v.ToString()))}");
            }
            foreach (var mn in methods)
            {
                var m = t.GetMethod(mn, bf, null, Type.EmptyTypes, null);
                try { parts.Add($"{mn}()={(m == null ? "missing" : m.Invoke(inst, null)?.ToString())}"); }
                catch (Exception e) { parts.Add($"{mn}()=ERR:{e.Message}"); }
            }
            sb.AppendLine($"{typeName}: {string.Join(" ", parts)}");
        }

        static Texture2D BlitRead(Texture src, int w, int h)
        {
            var rt = RenderTexture.GetTemporary(w, h, 0, RenderTextureFormat.ARGB32);
            Graphics.Blit(src, rt);
            var prev = RenderTexture.active;
            RenderTexture.active = rt;
            var tmp = new Texture2D(w, h, TextureFormat.RGBA32, false);
            tmp.ReadPixels(new Rect(0, 0, w, h), 0, 0);
            tmp.Apply();
            RenderTexture.active = prev;
            RenderTexture.ReleaseTemporary(rt);
            return tmp;
        }

        static string TexTag(Material mat, string prop)
        {
            if (!mat.HasProperty(prop)) return "null";
            var tx = mat.GetTexture(prop);
            return tx == null ? "null" : tx.name + ":" + tx.width;
        }

        static object SafeGetProp(Type t, object target, string name)
        {
            try { return t.GetProperty(name)?.GetValue(target, null); }
            catch { return null; }
        }
    }
}
