using System;
using System.IO;
using System.Reflection;
using UnityEngine;

namespace Ro3.MacRuntime.UI
{
    /// <summary>
    /// Applies a local display-only localization overlay (e.g. zh-CN) onto Lua's LanguageKV table
    /// and active TextMeshPro labels. Keeps official client assets read-only and skips input edits.
    /// </summary>
    public sealed class LocalizationOverlay
    {
        readonly string _locale;
        readonly string _textLuaPath;
        readonly string _enMapLuaPath;
        readonly bool _enabled;

        Type _luaMgrType;
        FieldInfo _envField;
        MethodInfo _doString;
        UnityEngine.Object _cachedMgr;

        bool _installed;
        bool _kvPatched;
        float _nextTick;
        float _fastUntil;
        int _lastLoggedTmp;

        public LocalizationOverlay()
        {
            string envLocale = Environment.GetEnvironmentVariable("RO3_LOCALE");
            if (string.Equals(envLocale, "en", StringComparison.OrdinalIgnoreCase)
                || string.Equals(envLocale, "off", StringComparison.OrdinalIgnoreCase)
                || envLocale == "0")
            {
                _enabled = false;
                return;
            }

            _locale = string.IsNullOrEmpty(envLocale) ? "zh-CN" : envLocale.Trim();
            string dir = ResolveLocaleDir(_locale);
            if (string.IsNullOrEmpty(dir))
            {
                _enabled = false;
                return;
            }

            string textPath = Path.Combine(dir, "text.lua");
            string mapPath = Path.Combine(dir, "en_map.lua");
            _textLuaPath = File.Exists(textPath) ? textPath : null;
            _enMapLuaPath = File.Exists(mapPath) ? mapPath : null;
            _enabled = _textLuaPath != null || _enMapLuaPath != null;

            if (_enabled)
            {
                RuntimeLog.Info($"l10n overlay armed locale={_locale} dir={dir} text={_textLuaPath != null} enMap={_enMapLuaPath != null}");
            }
        }

        static string ResolveLocaleDir(string locale)
        {
            string envDir = Environment.GetEnvironmentVariable("RO3_LOC_DIR");
            if (!string.IsNullOrEmpty(envDir))
            {
                string direct = envDir;
                if (File.Exists(Path.Combine(direct, "text.lua")) || File.Exists(Path.Combine(direct, "en_map.lua")))
                    return direct;
                string nested = Path.Combine(direct, locale);
                if (Directory.Exists(nested)) return nested;
            }

            try
            {
                string logDir = RuntimeConfig.LogDir;
                if (!string.IsNullOrEmpty(logDir))
                {
                    var parent = Directory.GetParent(logDir);
                    if (parent != null)
                    {
                        string cand = Path.Combine(parent.FullName, "localization", locale);
                        if (Directory.Exists(cand)) return cand;
                    }
                }
            }
            catch { }

            try
            {
                string appParent = Path.GetFullPath(Path.Combine(Application.dataPath, "..", "..", "..", "localization", locale));
                if (Directory.Exists(appParent)) return appParent;
            }
            catch { }

            try
            {
                string persist = Path.Combine(Application.persistentDataPath, "localization", locale);
                if (Directory.Exists(persist)) return persist;
            }
            catch { }

            return null;
        }

        public void OnSceneLoaded()
        {
            if (!_enabled) return;
            _fastUntil = Time.realtimeSinceStartup + 6f;
            _nextTick = 0f;
        }

        public void Tick()
        {
            if (!_enabled) return;
            float now = Time.realtimeSinceStartup;
            if (now < _nextTick) return;
            _nextTick = now < _fastUntil ? now + 0.35f : now + 1.0f;

            try
            {
                object env = GetLuaEnv(out MethodInfo doStr);
                if (env == null || doStr == null) return;

                if (!_installed)
                {
                    string script = BuildInstallScript(_textLuaPath, _enMapLuaPath);
                    var res = doStr.Invoke(env, new object[] { script, "ro3_l10n_init", null }) as object[];
                    string msg = res != null && res.Length > 0 ? res[0]?.ToString() : "null";
                    if (msg != null && msg.StartsWith("OK", StringComparison.Ordinal))
                    {
                        _installed = true;
                        RuntimeLog.Info($"l10n overlay installed locale={_locale} {msg}");
                    }
                    else
                    {
                        RuntimeLog.Warn($"l10n overlay init pending/err: {msg}");
                        _nextTick = now + 1.0f;
                        return;
                    }
                }

                string tickScript = _kvPatched
                    ? "return _G.__ro3_l10n_sweep and _G.__ro3_l10n_sweep() or 'NOOP'"
                    : "local kv = _G.__ro3_l10n_try_kv and _G.__ro3_l10n_try_kv() or 0; local sw = _G.__ro3_l10n_sweep and _G.__ro3_l10n_sweep() or 'NOOP'; return 'KV=' .. tostring(kv) .. ' ' .. tostring(sw)";

                var tres = doStr.Invoke(env, new object[] { tickScript, "ro3_l10n_tick", null }) as object[];
                string tmsg = tres != null && tres.Length > 0 ? tres[0]?.ToString() ?? "" : "";
                if (!_kvPatched && tmsg.StartsWith("KV=", StringComparison.Ordinal))
                {
                    int sp = tmsg.IndexOf(' ');
                    string kvStr = sp > 3 ? tmsg.Substring(3, sp - 3) : tmsg.Substring(3);
                    if (int.TryParse(kvStr, out int kvCount) && kvCount >= 1000)
                    {
                        _kvPatched = true;
                        _fastUntil = now + 5f;
                        RuntimeLog.Info($"l10n overlay applied locale={_locale} {tmsg}");
                    }
                }
                else if (tmsg.Contains("TMP="))
                {
                    int idx = tmsg.IndexOf("TMP=", StringComparison.Ordinal);
                    if (idx >= 0 && int.TryParse(tmsg.Substring(idx + 4).Split(' ')[0], out int tmpCount) && tmpCount > 0 && tmpCount != _lastLoggedTmp)
                    {
                        _lastLoggedTmp = tmpCount;
                        RuntimeLog.Info($"l10n overlay swept locale={_locale} {tmsg}");
                    }
                }
            }
            catch (Exception ex)
            {
                RuntimeLog.Warn("l10n overlay tick error: " + ex.Message);
                _nextTick = now + 2.0f;
            }
        }

        object GetLuaEnv(out MethodInfo doStr)
        {
            doStr = null;
            if (_luaMgrType == null)
            {
                _luaMgrType = Type.GetType("LA_LuaManager, Assembly-CSharp");
                if (_luaMgrType == null) return null;
                _envField = _luaMgrType.GetField("Obf_Dc", BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            }
            if (_cachedMgr == null)
                _cachedMgr = UnityEngine.Object.FindObjectOfType(_luaMgrType);
            if (_cachedMgr == null || _envField == null) return null;

            object env = _envField.GetValue(_cachedMgr);
            if (env == null) return null;

            if (_doString == null || _doString.DeclaringType != env.GetType())
            {
                _doString = null;
                foreach (var m in env.GetType().GetMethods(BindingFlags.Instance | BindingFlags.Public))
                {
                    var ps = m.GetParameters();
                    if (m.Name == "Obf_QTA" && ps.Length == 3 && ps[0].ParameterType == typeof(string))
                    {
                        _doString = m;
                        break;
                    }
                }
            }
            doStr = _doString;
            return env;
        }

        static string LuaQuote(string s)
        {
            if (string.IsNullOrEmpty(s)) return "nil";
            return "\"" + s.Replace("\\", "\\\\").Replace("\"", "\\\"") + "\"";
        }

        static string BuildInstallScript(string textPath, string enMapPath)
        {
            string tp = LuaQuote(textPath);
            string mp = LuaQuote(enMapPath);
            return @"
local function loadTbl(p)
  if not p then return nil, 0 end
  local fn, err = loadfile(p)
  if not fn then return nil, err end
  local ok, tbl = pcall(fn)
  if not ok or type(tbl) ~= 'table' then return nil, tostring(tbl) end
  local n = 0
  for _ in pairs(tbl) do n = n + 1 end
  return tbl, n
end

local tPath = " + tp + @"
local mPath = " + mp + @"

local tTbl, tN = loadTbl(tPath)
if tPath and not tTbl then return 'ERR_TEXT=' .. tostring(tN) end
local mTbl, mN = loadTbl(mPath)
if mPath and not mTbl then return 'ERR_MAP=' .. tostring(mN) end

_G.__ro3_l10n_text = tTbl or {}
_G.__ro3_l10n_enmap = mTbl or {}

local function applyKV()
  local kv = _G.LanguageKV
  local src = _G.__ro3_l10n_text
  if type(kv) ~= 'table' or type(src) ~= 'table' then return 0 end
  local count = 0
  for _ in pairs(kv) do
    count = count + 1
    if count >= 1000 then break end
  end
  if count < 1000 then return 0 end
  local patched = 0
  for id, zh in pairs(src) do
    local row = kv[id]
    if row and row._kDes ~= zh then
      row._kDes = zh
      patched = patched + 1
    end
  end
  if patched > 0 and _G.Language and type(_G.Language._triggerLocalizationCallback) == 'function' then
    pcall(function() _G.Language:_triggerLocalizationCallback() end)
  end
  return patched
end

_G.__ro3_l10n_apply_kv = applyKV

local function wrapLanguageLoad()
  if _G.__ro3_l10n_wrapped then return true end
  local lang = _G.Language
  if type(lang) ~= 'table' then return false end
  local mt = getmetatable(lang)
  local tgt = (mt and type(mt.__index) == 'table') and mt.__index or lang
  if type(tgt.Load) == 'function' then
    _G.__ro3_l10n_wrapped = true
    local orig = tgt.Load
    tgt.Load = function(...)
      local r = orig(...)
      pcall(applyKV)
      return r
    end
    return true
  end
  return false
end

_G.__ro3_l10n_try_kv = function()
  wrapLanguageLoad()
  local patched = applyKV()
  if patched > 0 then return patched end
  local kv = _G.LanguageKV
  if type(kv) ~= 'table' then return 0 end
  local c = 0
  for _ in pairs(kv) do
    c = c + 1
    if c >= 1000 then return c end
  end
  return 0
end

local function rewriteText(s)
  local m = _G.__ro3_l10n_enmap
  local mapped = m[s]
  if mapped and mapped ~= s then return mapped end
  if string.sub(s, 1, 47) == 'Test version. Does not represent final quality.' then
    return '测试版本，不代表最终品质。' .. string.sub(s, 48)
  end
  local ch = string.match(s, '^Ch%.%s*(%d+)$')
  if ch then return ch .. '线' end
  local bp = string.match(s, '^BASE:([%d%.]+)%%$')
  if bp then return '基础:' .. bp .. '%' end
  local jp = string.match(s, '^([%d%.]+)%%:JOB$')
  if jp then return jp .. '%:职业' end
  local lv = string.match(s, '^Lv%.%s*(%d+)$')
  if lv then return lv .. '级' end
  local pub = string.match(s, '^Public channel chat unlocks at Lv%.%s*(%d+)$')
  if pub then return '公共频道发言' .. pub .. '级后开启' end
  local hhmm = string.match(s, '^High%s+(%d+:%d+)$')
  if hhmm then return '高 ' .. hhmm end
  local mhhmm = string.match(s, '^Medium%s+(%d+:%d+)$')
  if mhhmm then return '中 ' .. mhhmm end
  local lhhmm = string.match(s, '^Low%s+(%d+:%d+)$')
  if lhhmm then return '低 ' .. lhhmm end
  return nil
end

local tmpType = typeof(CS.TMPro.TMP_Text)
local inputType = typeof(CS.TMPro.TMP_InputField)
local langCompType = nil
pcall(function() langCompType = typeof(CS.LangTransUtils_TMP) end)

_G.__ro3_l10n_sweep = function()
  wrapLanguageLoad()
  local changed = 0
  local ok, tmps = pcall(function() return CS.UnityEngine.Resources.FindObjectsOfTypeAll(tmpType) end)
  if not ok or not tmps then return 'TMP=0' end
  local kv = _G.LanguageKV
  for i = 0, tmps.Length - 1 do
    local t = tmps[i]
    if t and t.gameObject and t.gameObject.activeInHierarchy then
      local skip = false
      local okInp, inp = pcall(function() return t.gameObject:GetComponentInParent(inputType) end)
      if okInp and inp and inp.textComponent == t then skip = true end
      if not skip then
        local cur = t.text
        if type(cur) == 'string' and #cur > 0 then
          local rep = rewriteText(cur)
          if rep and rep ~= cur then
            t.text = rep
            changed = changed + 1
          end
        end
      end
    end
  end
  return 'TMP=' .. tostring(changed)
end

return 'OK text=' .. tostring(tN) .. ' map=' .. tostring(mN)
";
        }
    }
}
