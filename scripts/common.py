#!/usr/bin/env python3
"""Minimal dependency-free config loader for Python 3.9+ (flat [section] TOML subset)."""

from __future__ import annotations

import json
import os
import pathlib
import re
from typing import Any, Dict, Optional

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent

I18N_DLLS = (
    "I18N.dll",
    "I18N.CJK.dll",
    "I18N.West.dll",
)

SHIPPED_DYLIBS = (
    "libfsni.dylib",
    "libxlua.dylib",
    "libAkUnitySoundEngine.dylib",
    "libAVProVideo.dylib",
    "libgmesdk.dylib",
    "libImSDK.dylib",
    "libCrashSight64.dylib",
    "liblibvlc.dylib",
    "libnative-lib.dylib",
    "libTXFFmpeg.dylib",
    "libTXSoundTouch.dylib",
    "libwindowsplugin.dylib",
    "libwinuiplugin.dylib",
    "libhttpdnsplugin.dylib",
    "libNetworkDiagnosis.dylib",
)

STREAMING_ASSET_ITEMS = (
    "VFS",
    "LocalProto",
    "Recovery",
    "Ro3BuildSetting.json",
)


def inspect_bundle(app_path: pathlib.Path, server_url: str, big_area: int, pem_text: str) -> Dict[str, Any]:
    """Verify patched managed DLLs, Mono I18N assemblies, PlugIns hygiene, and StreamingAssets."""
    managed = app_path / "Contents/Resources/Data/Managed"
    ac_raw = (managed / "Assembly-CSharp.dll").read_bytes()
    net_raw = (managed / "Happyengine.Network.dll").read_bytes()
    ph_raw = (managed / "Phonest.Common.dll").read_bytes()

    want_sl = f"{server_url}/serverlist/v2/{big_area}/serverlist.json"
    want_sdk = f"{server_url}/sdk/login"

    plugins_dir = app_path / "Contents/PlugIns"
    plugin_dlls = sorted(p.name for p in plugins_dir.iterdir() if p.suffix.lower() == ".dll") if plugins_dir.exists() else []
    plugin_dylibs = sorted(p.name for p in plugins_dir.iterdir() if p.suffix.lower() == ".dylib") if plugins_dir.exists() else []
    missing_i18n = [name for name in I18N_DLLS if not (managed / name).exists()]

    sa = app_path / "Contents/Resources/Data/StreamingAssets"
    sa_status = {
        name: {
            "exists": (sa / name).exists(),
            "is_symlink": (sa / name).is_symlink(),
            "target": str((sa / name).resolve()) if (sa / name).exists() else None,
        }
        for name in STREAMING_ASSET_ITEMS
    }

    # Match raw UTF-16LE bytes so odd-byte-aligned dnlib strings are never missed.
    return {
        "serverlist_patched": want_sl.encode("utf-16le") in ac_raw,
        "sdk_login_patched": want_sdk.encode("utf-16le") in net_raw,
        "gate_key_matched": pem_text.strip().encode("utf-16le") in ph_raw,
        "i18n_complete": len(missing_i18n) == 0,
        "missing_i18n": missing_i18n,
        "plugins_no_dll_fakes": len(plugin_dlls) == 0,
        "plugins_has_avpro": "libAVProVideo.dylib" in plugin_dylibs,
        "plugins_dylib_count": len(plugin_dylibs),
        "plugin_dlls_found": plugin_dlls,
        "streaming_assets": sa_status,
    }


def assert_bundle_valid(app_path: pathlib.Path, server_url: str, big_area: int, pem_text: str) -> Dict[str, Any]:
    checks = inspect_bundle(app_path, server_url, big_area, pem_text)
    ok = (
        checks["serverlist_patched"]
        and checks["sdk_login_patched"]
        and checks["gate_key_matched"]
        and checks["i18n_complete"]
        and checks["plugins_no_dll_fakes"]
        and checks["plugins_has_avpro"]
        and all(v["exists"] for v in checks["streaming_assets"].values())
    )
    if not ok:
        raise RuntimeError(f"Bundle check failed: {json.dumps(checks, ensure_ascii=False)}")
    return checks


def _parse_value(raw: str) -> Any:
    val = raw.strip()
    if not val:
        return ""
    if val[0] == '"' and val[-1] == '"':
        return json.loads(val)
    if val[0] == "'" and val[-1] == "'":
        return val[1:-1]
    if val.lower() == "true":
        return True
    if val.lower() == "false":
        return False
    if re.fullmatch(r"-?\d+", val):
        return int(val)
    if re.fullmatch(r"-?\d+\.\d+", val):
        return float(val)
    return val


def _strip_comment(line: str) -> str:
    in_quote: Optional[str] = None
    escaped = False
    for i, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_quote == '"':
            escaped = True
            continue
        if ch in ('"', "'"):
            if in_quote is None:
                in_quote = ch
            elif in_quote == ch:
                in_quote = None
        elif ch == "#" and in_quote is None:
            return line[:i]
    return line


def parse_toml(path: pathlib.Path) -> Dict[str, Dict[str, Any]]:
    data: Dict[str, Dict[str, Any]] = {}
    section = "root"
    for lineno, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = _strip_comment(raw).strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1].strip()
            data.setdefault(section, {})
            continue
        if "=" not in line:
            raise ValueError(f"{path}:{lineno}: invalid line: {raw!r}")
        key, value = line.split("=", 1)
        data.setdefault(section, {})[key.strip()] = _parse_value(value)
    return data


def _merge(base: Dict[str, Dict[str, Any]], override: Dict[str, Dict[str, Any]]) -> Dict[str, Dict[str, Any]]:
    out = {k: dict(v) for k, v in base.items()}
    for sec, kv in override.items():
        out.setdefault(sec, {}).update(kv)
    return out


def expand_path(value: str) -> pathlib.Path:
    return pathlib.Path(os.path.expandvars(os.path.expanduser(value)))


def load_config(config_path: Optional[str] = None) -> Dict[str, Any]:
    default_cfg = REPO_ROOT / "client.toml"
    cfg: Dict[str, Dict[str, Any]] = {}
    if default_cfg.exists():
        cfg = parse_toml(default_cfg)
    if config_path:
        extra = pathlib.Path(config_path)
        if not extra.is_absolute():
            extra = (pathlib.Path.cwd() / extra).resolve()
        if not extra.exists():
            raise FileNotFoundError(f"Config not found: {extra}")
        cfg = _merge(cfg, parse_toml(extra))
    elif not default_cfg.exists():
        raise FileNotFoundError(
            f"Missing {default_cfg}; copy client.example.toml to client.toml first."
        )

    server = cfg.get("server", {})
    paths = cfg.get("paths", {})
    app = cfg.get("app", {})

    def req_path(key: str) -> pathlib.Path:
        val = paths.get(key)
        if not val:
            raise KeyError(f"Missing [paths].{key} in client config")
        return expand_path(str(val))

    app_path = req_path("app_path")
    dll_backup_raw = paths.get("dll_backup_dir")
    dll_backup_dir = (
        expand_path(str(dll_backup_raw))
        if dll_backup_raw
        else app_path.parent / "dll-patch-backup"
    )

    server_url = os.environ.get("RO3_SERVER_URL", str(server.get("url", ""))).rstrip("/")
    if not server_url:
        raise KeyError("Missing [server].url in client config")

    return {
        "repo_root": REPO_ROOT,
        "server_url": server_url,
        "big_area": int(server.get("big_area", 168)),
        "official_client_dir": req_path("official_client_dir"),
        "official_data_dir": req_path("official_data_dir"),
        "unity_path": req_path("unity_path"),
        "unity_project_dir": req_path("unity_project_dir"),
        "app_path": app_path,
        "native_build_dir": req_path("native_build_dir"),
        "dotnet_root": req_path("dotnet_root"),
        "log_dir": req_path("log_dir"),
        "dll_backup_dir": dll_backup_dir,
        "product_name": str(app.get("product_name", "Morroc")),
        "bundle_id": str(app.get("bundle_id", "com.morroc.client")),
        "window_width": int(app.get("window_width", 1280)),
        "window_height": int(app.get("window_height", 720)),
        "smoke_wait_seconds": int(app.get("smoke_wait_seconds", 55)),
    }


def main() -> None:
    import json
    import sys

    cfg_arg = sys.argv[1] if len(sys.argv) > 1 else None
    cfg = load_config(cfg_arg)
    print(json.dumps({k: str(v) if isinstance(v, pathlib.Path) else v for k, v in cfg.items()}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
