using System;
using System.Collections.Generic;
using System.Reflection;
using System.Text;
using UnityEngine;

namespace Ro3.MacRuntime.Diagnostics
{
    /// <summary>
    /// Optional login/role Lua callback tracer. Gated behind RO3_DIAG=1 or RO3_LINE1_LOG=1 so
    /// production launches never wrap game Lua globals.
    /// </summary>
    public sealed class Line1RoleLog : MonoBehaviour
    {
        bool _installed;
        bool _traceHelpersInstalled;
        bool _traceEnabled;
        bool _charDumpEnabled;
        float _nextTry;
        float _nextCharDump;
        object _luaEnv;
        MethodInfo _doString;
        object _cbbInst;
        FieldInfo _cbbCbField;
        FieldInfo _cbbBufField;
        MethodInfo _bufReadInt;
        MethodInfo _bufReadLong;
        Action _wrappedCb;
        bool _cbbWrapLogged;
        bool _headTexSaved;
        readonly HashSet<string> _seenCharIds = new HashSet<string>();

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Init()
        {
            if (!RuntimeConfig.Line1LogEnabled) return;
            var go = new GameObject("Line1RoleLog");
            DontDestroyOnLoad(go);
            var c = go.AddComponent<Line1RoleLog>();
            c._traceEnabled = Environment.GetEnvironmentVariable("RO3_LINE1_TRACE") == "1";
            c._charDumpEnabled = Environment.GetEnvironmentVariable("RO3_CHAR_DUMP") == "1";
            Debug.Log("[line1] Line1RoleLog installed trace=" + c._traceEnabled + " charDump=" + c._charDumpEnabled);
        }

        void Update()
        {
            float now = Time.realtimeSinceStartup;
            if (_charDumpEnabled && now >= _nextCharDump)
            {
                _nextCharDump = now + 2f;
                try { DumpCharacterAssets(); }
                catch (Exception e) { Debug.Log("[line1] char dump error: " + e.Message); }
            }
            if (now < _nextTry) return;
            _nextTry = now + 1f;
            if (_traceEnabled)
            {
                try { EnsureLuaEnv(); }
                catch (Exception e) { Debug.Log("[line1] luaenv error: " + e.Message); }
            }
            try { TryWrapCbbCallback(); }
            catch (Exception e) { Debug.Log("[line1] cbb wrap error: " + e.Message); }
            if (_installed) return;
            try { _installed = TryInstall(); }
            catch (Exception e) { Debug.Log("[line1] install error: " + e.Message); }
        }

        void EnsureLuaEnv()
        {
            if (_luaEnv == null || _doString == null)
            {
                var mgrType = Type.GetType("LA_LuaManager, Assembly-CSharp");
                if (mgrType == null) return;
                var mgr = FindObjectOfType(mgrType);
                if (mgr == null) return;
                var field = mgrType.GetField("Obf_Dc", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
                if (field == null) return;
                var env = field.GetValue(mgr);
                if (env == null) return;
                foreach (var m in env.GetType().GetMethods(BindingFlags.Instance | BindingFlags.Public))
                {
                    var ps = m.GetParameters();
                    if (m.Name == "Obf_QTA" && ps.Length == 3 && ps[0].ParameterType == typeof(string))
                    { _doString = m; break; }
                }
                if (_doString == null) return;
                _luaEnv = env;
            }
            if (!_traceHelpersInstalled)
            {
                _traceHelpersInstalled = true;
                var r = InvokeLua(TraceHelpersScript);
                Debug.Log("[line1] trace helpers ready=" + (r != null && r.Length > 0 ? r[0]?.ToString() : "null"));
            }
        }

        object[] InvokeLua(string code)
        {
            if (_luaEnv == null || _doString == null) return null;
            return _doString.Invoke(_luaEnv, new object[] { code, "line1t", null }) as object[];
        }

        void TryWrapCbbCallback()
        {
            if (_cbbInst == null)
            {
                var cbbType = Type.GetType("NW_CBBNetworkManager, Happyengine.Network");
                if (cbbType == null) return;
                _cbbInst = FindObjectOfType(cbbType);
                if (_cbbInst == null) return;
                _cbbCbField = cbbType.GetField("Obf_mGb", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
                _cbbBufField = cbbType.GetField("Obf_UGb", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
                if (_cbbCbField == null || _cbbBufField == null) return;
                var bufType = _cbbBufField.FieldType;
                _bufReadInt = bufType.GetMethod("Obf_lAD", new[] { typeof(int) });
                _bufReadLong = bufType.GetMethod("Obf_OAD", new[] { typeof(int) });
                if (_bufReadInt == null || _bufReadLong == null) return;
            }

            if (_cbbCbField == null || _cbbBufField == null || _bufReadInt == null || _bufReadLong == null) return;
            var cur = _cbbCbField.GetValue(_cbbInst) as Action;
            if (cur == null || ReferenceEquals(cur, _wrappedCb)) return;

            var orig = cur;
            _wrappedCb = () =>
            {
                string batch = ReadBatchSummary();
                bool onlyPing = batch.StartsWith("count=1 ids=[1:");
                if (!onlyPing)
                {
                    Debug.Log("[line1] recv " + batch);
                    try { if (_traceEnabled && _traceHelpersInstalled) InvokeLua("if _G.__line1_trace_start then _G.__line1_trace_start() end"); } catch { }
                }
                try
                {
                    orig();
                }
                catch (Exception ex)
                {
                    string trace = "";
                    try
                    {
                        if (_traceEnabled && _traceHelpersInstalled)
                        {
                            var r = InvokeLua("return _G.__line1_trace_dump and _G.__line1_trace_dump() or 'no_dump'");
                            if (r != null && r.Length > 0 && r[0] != null) trace = r[0].ToString();
                        }
                    }
                    catch (Exception te) { trace = "dumpErr=" + te.Message; }
                    Debug.Log("[line1] Obf_GBd ERR " + batch + " ex=" + ex.GetType().Name + ": " + ex.Message + "\n[line1] TRACE:\n" + trace);
                    throw;
                }
                finally
                {
                    if (!onlyPing)
                    {
                        try { if (_traceEnabled && _traceHelpersInstalled) InvokeLua("if _G.__line1_trace_stop then _G.__line1_trace_stop() end"); } catch { }
                    }
                }
            };
            _cbbCbField.SetValue(_cbbInst, _wrappedCb);
            if (!_cbbWrapLogged)
            {
                _cbbWrapLogged = true;
                Debug.Log("[line1] NW_CBBNetworkManager.Obf_mGb wrapped");
            }
        }

        void DumpCharacterAssets()
        {
            foreach (var mat in Resources.FindObjectsOfTypeAll<Material>())
            {
                if (mat == null) continue;
                string sn = mat.shader != null ? mat.shader.name : "null";
                int sid = mat.shader != null ? mat.shader.GetInstanceID() : 0;
                string key = mat.GetInstanceID() + ":" + sid;
                string mn = mat.name ?? "";
                string ml = mn.ToLowerInvariant();
                if (ml.Contains("facepicker") || ml.Contains("invisibleface") || ml.Contains("sdf") || ml.Contains("sweifist")) continue;
                bool match = sn.Contains("3DCharacter") || sn.Contains("ShowBase") || sn.Contains("BattleBase")
                    || ml.Contains("face") || ml.Contains("eye") || ml.Contains("head") || ml.Contains("hair")
                    || ml.Contains("body") || ml.Contains("mouth") || ml.Contains("brow") || ml.Contains("novice");
                if (!match) continue;
                if (_seenCharIds.Contains(key)) continue;
                _seenCharIds.Add(key);

                string tex = "none";
                Texture baseTex = null;
                try
                {
                    if (mat.HasProperty("_BaseMap"))
                    {
                        baseTex = mat.GetTexture("_BaseMap");
                        tex = baseTex == null ? "null" : (baseTex.name + ":" + baseTex.width + "x" + baseTex.height);
                    }
                    else if (mat.HasProperty("_MainTex"))
                    {
                        baseTex = mat.GetTexture("_MainTex");
                        tex = "MainTex=" + (baseTex == null ? "null" : (baseTex.name + ":" + baseTex.width + "x" + baseTex.height));
                    }
                }
                catch { }
                if (!_headTexSaved && baseTex != null && ml.Contains("head_base_m_lodx"))
                {
                    _headTexSaved = true;
                    SaveTexturePng(baseTex, System.IO.Path.Combine(RuntimeConfig.LogDir, "head_base_lodx.png"));
                }
                string props = "";
                try
                {
                    var sb = new StringBuilder();
                    var sh = mat.shader;
                    int pc = sh != null ? sh.GetPropertyCount() : 0;
                    for (int i = 0; i < pc; i++)
                    {
                        string pn = sh.GetPropertyName(i);
                        if (pn != "_BaseColor" && pn != "_EmissionColor" && pn != "_Alpha" && pn != "_Cutoff"
                            && pn != "_Sequence" && pn != "_CullMode" && pn != "_StencilRef" && pn != "_StencilComp"
                            && pn != "_AC_Color" && pn != "_ShadowColor" && pn != "_RimIntensity" && pn != "_RimRange")
                            continue;
                        var pt = sh.GetPropertyType(i);
                        sb.Append(' ').Append(pn).Append('=');
                        if (pt == UnityEngine.Rendering.ShaderPropertyType.Color) sb.Append(mat.GetColor(pn));
                        else if (pt == UnityEngine.Rendering.ShaderPropertyType.Vector) sb.Append(mat.GetVector(pn));
                        else sb.Append(mat.GetFloat(pn));
                    }
                    if (mat.HasProperty("_BaseMap"))
                    {
                        sb.Append(" st=").Append(mat.GetTextureScale("_BaseMap")).Append('/').Append(mat.GetTextureOffset("_BaseMap"));
                    }
                    props = sb.ToString();
                }
                catch { }
                string kw = mat.shaderKeywords != null ? string.Join(",", mat.shaderKeywords) : "";
                Debug.Log("[line1] charmat name=" + mn + " shader=" + sn + " sid=" + sid + " rq=" + mat.renderQueue + " tex=" + tex + props + " kw=[" + kw + "]");
            }
            foreach (var r in Resources.FindObjectsOfTypeAll<Renderer>())
            {
                if (r == null || r.gameObject == null || !r.gameObject.scene.IsValid()) continue;
                string key = "r:" + r.GetInstanceID();
                if (_seenCharIds.Contains(key)) continue;
                string gn = r.gameObject.name ?? "";
                string gl = gn.ToLowerInvariant();
                if (!gl.Contains("face") && !gl.Contains("eye") && !gl.Contains("head") && !gl.Contains("hair")
                    && !gl.Contains("body") && !gl.Contains("mouth") && !gl.Contains("brow")) continue;
                if (gl.Contains("ui_") || gl.Contains("fx_") || gl.Contains("particle")) continue;
                _seenCharIds.Add(key);
                var ms = new StringBuilder();
                var mats = r.sharedMaterials;
                if (mats != null)
                {
                    for (int i = 0; i < mats.Length; i++)
                    {
                        if (i > 0) ms.Append(',');
                        ms.Append(mats[i] == null ? "null" : (mats[i].name + "(" + (mats[i].shader != null ? mats[i].shader.name : "null") + ")"));
                    }
                }
                Debug.Log("[line1] charrnd type=" + r.GetType().Name + " go=" + gn + " en=" + r.enabled + " act=" + r.gameObject.activeInHierarchy + " layer=" + r.gameObject.layer + " mats=[" + ms + "]");
            }
        }

        void SaveTexturePng(Texture tex, string outPath)
        {
            try
            {
                int w = tex.width, h = tex.height;
                var rt = RenderTexture.GetTemporary(w, h, 0, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB);
                var prev = RenderTexture.active;
                Graphics.Blit(tex, rt);
                RenderTexture.active = rt;
                var copy = new Texture2D(w, h, TextureFormat.RGBA32, false);
                copy.ReadPixels(new Rect(0, 0, w, h), 0, 0);
                copy.Apply();
                RenderTexture.active = prev;
                RenderTexture.ReleaseTemporary(rt);
                System.IO.File.WriteAllBytes(outPath, copy.EncodeToPNG());
                Destroy(copy);
                Debug.Log("[line1] saved tex -> " + outPath + " " + w + "x" + h);
            }
            catch (Exception ex)
            {
                Debug.Log("[line1] save tex err: " + ex.Message);
            }
        }

        const string TraceHelpersScript = @"
local buf = {}
local idx = 0
local maxn = 64
local extras = {}
local fns = {}
local function descVal(v, depth)
  local t = type(v)
  if t == 'string' then
    local s = #v > 60 and (string.sub(v, 1, 60) .. '...') or v
    return 'string:' .. string.format('%q', s)
  elseif t == 'number' or t == 'boolean' or t == 'nil' then
    return t .. ':' .. tostring(v)
  elseif t == 'table' then
    if depth and depth > 0 then
      local ks = {}
      local n = 0
      for k, tv in pairs(v) do
        n = n + 1
        if n <= 16 then ks[#ks+1] = tostring(k) .. '=' .. type(tv) end
      end
      return 'table(' .. n .. '){' .. table.concat(ks, ',') .. '}'
    end
    return 'table:' .. tostring(v)
  elseif t == 'function' then
    local ok, fi = pcall(debug.getinfo, v, 'S')
    if ok and fi then
      return 'fn(def=' .. tostring(fi.linedefined) .. ',what=' .. tostring(fi.what) .. ',src=' .. tostring(fi.short_src) .. ')'
    end
    return 'function'
  else
    return t .. ':' .. tostring(v)
  end
end
local function dumpFrame(lvl, fn)
  local out = {}
  local fi = debug.getinfo(lvl, 'Slnuf')
  if fi then
    out[#out+1] = '  info src=' .. tostring(fi.short_src) .. ' def=' .. tostring(fi.linedefined) .. ' cur=' .. tostring(fi.currentline) .. ' nparams=' .. tostring(fi.nparams) .. ' vararg=' .. tostring(fi.isvararg) .. ' nups=' .. tostring(fi.nups)
    if type(fi.source) == 'string' and string.sub(fi.source, 1, 1) == '@' then
      out[#out+1] = '  source=' .. fi.source
    end
  end
  for i = 1, 16 do
    local k, v = debug.getlocal(lvl, i)
    if not k then break end
    out[#out+1] = '  L[' .. i .. '] ' .. tostring(k) .. '=' .. descVal(v, 1)
  end
  local f = fn or (fi and fi.func)
  if f then
    for i = 1, 16 do
      local k, v = debug.getupvalue(f, i)
      if not k then break end
      out[#out+1] = '  U[' .. i .. '] ' .. tostring(k) .. '=' .. descVal(v, 1)
    end
  end
  return table.concat(out, '\n')
end
local function findOwner(target)
  local hits = {}
  local seen = {}
  local function scan(label, t, depth)
    if type(t) ~= 'table' or seen[t] or depth > 3 or #hits >= 8 then return end
    seen[t] = true
    for k, v in pairs(t) do
      if v == target then
        hits[#hits+1] = label .. '.' .. tostring(k)
      elseif type(v) == 'table' and depth < 3 then
        local sk = tostring(k)
        if sk == '__index' or string.find(sk, 'NW_') or string.find(sk, 'Net') or string.find(sk, 'Msg') or string.find(sk, 'Handler') or string.find(sk, 'Game') then
          scan(label .. '.' .. sk, v, depth + 1)
        end
      end
    end
  end
  scan('_G', _G, 0)
  if NW_NetworkManager then
    local mt = getmetatable(NW_NetworkManager)
    if mt then scan('NW_NetworkManager.mt', mt, 0) end
    local ok, inst = pcall(function() return NW_NetworkManager:GetInstance() end)
    if ok and inst then scan('NW_NetworkManager.inst', inst, 0) end
  end
  return table.concat(hits, ', ')
end
local function hook(ev, line)
  local info = debug.getinfo(2, 'Slnf')
  if not info then return end
  local src = tostring(info.short_src)
  if src == '[string ""line1""]' or src == '[string ""line1t""]' then return end
  idx = (idx % maxn) + 1
  buf[idx] = ev .. ' ' .. src .. ':' .. tostring(line or info.currentline) .. ' def=' .. tostring(info.linedefined) .. ' name=' .. tostring(info.name)
  if info.linedefined == 64 or info.linedefined == 277 then
    fns[info.linedefined] = info.func
    if #extras < 8 then
      extras[#extras+1] = 'FRAME ev=' .. ev .. ' def=' .. tostring(info.linedefined) .. '\n' .. dumpFrame(3, info.func)
    end
  elseif ev == 'call' and info.name == 'error' and #extras < 12 then
    extras[#extras+1] = 'ERROR_CALL:\n' .. dumpFrame(3, nil) .. '\nCALLER4:\n' .. dumpFrame(4, nil)
  end
end
_G.__line1_trace_start = function()
  buf = {}
  idx = 0
  extras = {}
  fns = {}
  if debug and debug.sethook then pcall(debug.sethook, hook, 'crl') end
end
_G.__line1_trace_stop = function()
  if debug and debug.sethook then pcall(debug.sethook) end
end
_G.__line1_trace_dump = function()
  if debug and debug.sethook then pcall(debug.sethook) end
  local out = {}
  local n = #buf
  for k = 1, n do
    local pos = ((idx - n + k - 1) % maxn) + 1
    out[#out+1] = buf[pos]
  end
  for d, f in pairs(fns) do
    local ok, own = pcall(findOwner, f)
    out[#out+1] = 'OWNER def=' .. tostring(d) .. ': ' .. tostring(ok and own or own)
  end
  for _, e in ipairs(extras) do
    out[#out+1] = e
  end
  return table.concat(out, '\n')
end
return debug and debug.sethook ~= nil or false
";

        string ReadBatchSummary()
        {
            try
            {
                var buf = _cbbBufField.GetValue(_cbbInst);
                if (buf == null) return "buf=null";
                int count = (int)_bufReadInt.Invoke(buf, new object[] { 1 });
                int shown = Math.Min(Math.Max(count, 0), 32);
                var sb = new System.Text.StringBuilder();
                sb.Append("count=").Append(count).Append(" ids=[");
                for (int i = 0; i < shown; i++)
                {
                    if (i > 0) sb.Append(',');
                    long id = (long)_bufReadLong.Invoke(buf, new object[] { i * 4 + 2 });
                    int len = (int)_bufReadInt.Invoke(buf, new object[] { i * 4 + 3 });
                    sb.Append(id).Append(':').Append(len);
                }
                if (count > shown) sb.Append(",...");
                sb.Append(']');
                return sb.ToString();
            }
            catch (Exception ex)
            {
                return "readErr=" + ex.Message;
            }
        }

        bool TryInstall()
        {
            var mgrType = Type.GetType("LA_LuaManager, Assembly-CSharp");
            if (mgrType == null) return false;
            var mgr = FindObjectOfType(mgrType);
            if (mgr == null) return false;
            var field = mgrType.GetField("Obf_Dc", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            if (field == null) { Debug.Log("[line1] LuaEnv field not found"); _installed = true; return true; }
            var env = field.GetValue(mgr);
            if (env == null) return false;

            MethodInfo doString = null;
            foreach (var m in env.GetType().GetMethods(BindingFlags.Instance | BindingFlags.Public))
            {
                var ps = m.GetParameters();
                if (m.Name == "Obf_QTA" && ps.Length == 3 && ps[0].ParameterType == typeof(string))
                { doString = m; break; }
            }
            if (doString == null) { Debug.Log("[line1] DoString method not found"); _installed = true; return true; }

            var result = doString.Invoke(env, new object[] { Script, "line1", null }) as object[];
            bool ok = result != null && result.Length > 0 && result[0] is bool && (bool)result[0];
            if (ok) Debug.Log("[line1] Lua hooks installed");
            return ok;
        }

        const string Script = @"
local function log(...)
  local parts = {}
  for i = 1, select('#', ...) do parts[#parts+1] = tostring(select(i, ...)) end
  CS.UnityEngine.Debug.Log('[line1] ' .. table.concat(parts, ' '))
end
if _G.__line1hooked and _G.__line1handler and _G.__line1net then return true end
if not LC_LoginManager or not LC_LoginManager.GetInstance then return false end
local lm = LC_LoginManager:GetInstance()
if not lm or not lm.GetAccountAreaListCallback then return false end
local first = not _G.__line1hooked
_G.__line1hooked = true
local function cnt(t) if type(t) ~= 'table' then return -1 end local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function regions(self)
  local out = {}
  if type(self.kRegionsList) == 'table' then
    for i, region in ipairs(self.kRegionsList) do
      if type(region.areas) == 'table' then
        for j, area in ipairs(region.areas) do
          out[#out+1] = string.format('r%d cluster=%s area=%s roles=%s', i, tostring(region.cluster_id), tostring(area.area), tostring(area.roles and cnt(area.roles) or 'nil'))
        end
      else
        out[#out+1] = string.format('r%d cluster=%s areas=%s', i, tostring(region.cluster_id), tostring(region.areas))
      end
    end
  end
  return table.concat(out, ';')
end
local function wrap(tbl, name, fn)
  if type(tbl) ~= 'table' and type(tbl) ~= 'userdata' then return end
  local orig = tbl[name]
  if type(orig) ~= 'function' then log('wrap missing', name, type(orig)) return end
  tbl[name] = function(self, ...) return fn(orig, self, ...) end
  log('wrapped', name)
end
local function wrapTrace(tbl, label, name)
  if type(tbl) ~= 'table' and type(tbl) ~= 'userdata' then return end
  local orig = tbl[name]
  if type(orig) ~= 'function' then return end
  tbl[name] = function(...)
    local args = {...}
    local n = select('#', ...)
    local ok, r1, r2, r3 = xpcall(function() return orig(table.unpack(args, 1, n)) end, function(e)
      return tostring(e) .. '\n' .. debug.traceback('', 2)
    end)
    if not ok then
      log('ERR', label .. '.' .. name, 'arg2=', tostring(args[2]), 'arg3=', tostring(args[3]), r1)
      error(r1, 0)
    end
    return r1, r2, r3
  end
  log('traced', label .. '.' .. name)
end
if first then wrap(LC_LoginManager, 'GetAccountAreaListCallback', function(orig, self, data, ...)
  log('GetAccountAreaListCallback dataType=', type(data), 'RoleInfos=', data and cnt(data.RoleInfos), 'AccountInfo=', data and type(data.AccountInfo), 'regionsBefore=', regions(self))
  if data and type(data.RoleInfos) == 'table' then
    for i, r in ipairs(data.RoleInfos) do log(' RoleInfo', i, 'area=', r.area, 'baseInfoType=', type(r.baseInfo), 'baseInfoLen=', type(r.baseInfo) == 'string' and #r.baseInfo or -1, 'appearancesType=', type(r.appearances)) end
  end
  local ok, err = pcall(orig, self, data, ...)
  log('GetAccountAreaListCallback done ok=', ok, 'err=', err, 'regionsAfter=', regions(self))
  if not ok then error(err) end
end)
wrap(LC_LoginManager, 'GetRoleList', function(orig, self, ...)
  log('LoginManager.GetRoleList kServerInfo=', self.kServerInfo and (tostring(self.kServerInfo.cluster_id) .. '/' .. tostring(self.kServerInfo.area)), 'regions=', regions(self))
  local ok, err = pcall(orig, self, ...)
  local n = -1
  pcall(function() local list = Lua_AssetManager:GetInstance().m_kPlayer:GetRoleList() n = cnt(list) end)
  log('LoginManager.GetRoleList done ok=', ok, 'err=', err, 'playerRoleCount=', n)
  if not ok then error(err) end
end)
wrap(LC_LoginManager, '_dealRoleInfoList', function(orig, self, roles, ...)
  log('_dealRoleInfoList rolesType=', type(roles), 'count=', cnt(roles))
  return orig(self, roles, ...)
end) end
local handlerCandidates = {}
local hSeen = {}
local function addHandler(label, obj)
  if type(obj) ~= 'table' or hSeen[obj] then return end
  hSeen[obj] = true
  handlerCandidates[#handlerCandidates+1] = { label = label, tbl = obj }
  local mt = getmetatable(obj)
  if mt and type(mt.__index) == 'table' and not hSeen[mt.__index] then
    hSeen[mt.__index] = true
    handlerCandidates[#handlerCandidates+1] = { label = label .. '.__index', tbl = mt.__index }
  end
end
if NW_GameServerHandler then addHandler('NW_GameServerHandler', NW_GameServerHandler) end
if package and type(package.loaded) == 'table' then
  addHandler('pkg.NW_GameServerHandler', package.loaded['Network/NW_GameServerHandler'])
  if not _G.__line1pkglogged then
    _G.__line1pkglogged = true
    local pkeys = {}
    for k, _ in pairs(package.loaded) do
      local sk = tostring(k)
      if string.find(sk, 'Network') or string.find(sk, 'NW_') then pkeys[#pkeys+1] = sk end
    end
    table.sort(pkeys)
    log('net modules=', table.concat(pkeys, ','))
  end
end
if NW_NetworkManager and NW_NetworkManager.GetInstance then
  local okInst, inst = pcall(function() return NW_NetworkManager:GetInstance() end)
  if okInst and inst and inst.GetGameServerHandler then
    local okH, h = pcall(function() return inst:GetGameServerHandler() end)
    if okH and h then addHandler('inst:GetGameServerHandler()', h) end
  end
end
if #handlerCandidates > 0 and not _G.__line1handler then
  local wrappedAny = 0
  for _, entry in ipairs(handlerCandidates) do
    local keys = {}
    for k, v in pairs(entry.tbl) do
      if type(v) == 'function' then keys[#keys+1] = tostring(k) end
    end
    table.sort(keys)
    if #keys > 0 then log(entry.label .. ' funcs=', table.concat(keys, ',')) end
    for _, k in ipairs(keys) do
      if k ~= 'ctor' and k ~= 'dtor' and k ~= 'New' and k ~= 'GetInstance' then
        wrapTrace(entry.tbl, entry.label, k)
        wrappedAny = wrappedAny + 1
      end
    end
  end
  if wrappedAny > 0 then
    _G.__line1handler = true
    wrap(handlerCandidates[1].tbl, 'ReceiveMicroMessageHandler', function(orig, self, name, resp, ...)
      log('ReceiveMicro name=', name, 'respType=', type(resp), 'Ret=', resp and type(resp.Ret) == 'table' and tostring(resp.Ret[1]) .. '/' .. tostring(resp.Ret[2]), 'RoleInfos=', resp and cnt(resp.RoleInfos), 'Cluster=', resp and resp.Cluster)
      return orig(self, name, resp, ...)
    end)
  end
end
if NW_NetworkManager and not _G.__line1net then
  local inst = nil
  pcall(function() if NW_NetworkManager.GetInstance then inst = NW_NetworkManager:GetInstance() end end)
  local targets = {}
  local seen = {}
  local function addTarget(label, t)
    if type(t) ~= 'table' or seen[t] then return end
    seen[t] = true
    targets[#targets+1] = { label = label, tbl = t }
  end
  addTarget('NW_NetworkManager', NW_NetworkManager)
  local mt = getmetatable(NW_NetworkManager)
  if mt and type(mt.__index) == 'table' then addTarget('NW_NetworkManager.__index', mt.__index) end
  if inst then
    addTarget('NW_NetworkManager.inst', inst)
    local imt = getmetatable(inst)
    if imt and type(imt.__index) == 'table' then addTarget('NW_NetworkManager.inst.__index', imt.__index) end
  end
  local hooked = 0
  for _, entry in ipairs(targets) do
    local keys = {}
    for k, v in pairs(entry.tbl) do
      if type(v) == 'function' then keys[#keys+1] = tostring(k) end
    end
    table.sort(keys)
    if #keys > 0 then log(entry.label .. ' funcs=', table.concat(keys, ',')) end
    for _, k in ipairs(keys) do
      if string.find(k, 'Recv') or string.find(k, 'Receive') or string.find(k, 'Dispatch') or string.find(k, 'Callback') or string.find(k, 'Timeout') or string.find(k, 'Process') or string.find(k, 'Handler') or string.find(k, 'Msg') or string.find(k, 'Message') then
        wrapTrace(entry.tbl, entry.label, k)
        hooked = hooked + 1
      end
    end
  end
  if hooked > 0 then _G.__line1net = true end
end
if first then log('hooks ready handler=', _G.__line1handler, 'net=', _G.__line1net) end
return _G.__line1handler == true and _G.__line1net == true
";
    }
}
