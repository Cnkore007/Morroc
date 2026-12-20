#!/usr/bin/env python3
"""Build a minimal non-destructive Windows client overlay from a read-only Ragnarok3 dir.

Preserves all native Windows DXBC shaders, Wwise (AkUnitySoundEngine), AVProVideo, Burst,
Recast, ktx, Dxt, sqlite3, xlua, and fsni untouched.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time
import urllib.request

from common import REPO_ROOT, load_config

OVERLAY_DLLS = [
    "Assembly-CSharp.dll",
    "Happyengine.Network.dll",
    "Phonest.Common.dll",
]

LANG_MAP = {
    "zh-cn": ("zh-CN", "chinesesimplified"),
    "zh_cn": ("zh-CN", "chinesesimplified"),
    "chinesesimplified": ("zh-CN", "chinesesimplified"),
    "zh-tw": ("zh-TW", "chinesetraditional"),
    "zh_tw": ("zh-TW", "chinesetraditional"),
    "chinesetraditional": ("zh-TW", "chinesetraditional"),
    "en": ("en", "english"),
    "en-us": ("en", "english"),
    "english": ("en", "english"),
}

# Verified read-only snapshots of official Windows native plugins we explicitly preserve.
PRESERVED_NATIVE_PLUGINS = [
    "AkUnitySoundEngine.dll",
    "AVProVideo.dll",
    "AVProVideoWinRT.dll",
    "lib_burst_generated.dll",
    "RecastDll.dll",
    "ktx.dll",
    "Dxt.dll",
    "sqlite3.dll",
    "xlua.dll",
    "fsni.dll",
    "windowsplugin.dll",
    "winuiplugin.dll",
    "httpdnsplugin.dll",
    "NetworkDiagnosis.dll",
]


def sha256_file(path: pathlib.Path) -> tuple[int, str]:
    h = hashlib.sha256()
    total = 0
    with path.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
            total += len(chunk)
    return total, h.hexdigest()


def fetch_gate_key(server_url: str, dest: pathlib.Path) -> str:
    url = f"{server_url}/prontera/gate-key.pem"
    print(f"==> fetching gate public key: {url}")
    with urllib.request.urlopen(url, timeout=10) as resp:
        if resp.status != 200:
            raise RuntimeError(f"GET {url} returned HTTP {resp.status}")
        pem = resp.read().decode("utf-8").replace("\r\n", "\n").strip() + "\n"
    if "BEGIN RSA PUBLIC KEY" not in pem:
        raise RuntimeError(f"Invalid gate-key payload from {url}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(pem, encoding="utf-8")
    return pem


def build_feature_flags() -> dict:
    # Derived from Prontera/docs/CONTENT_GAP.md and SCRIPTED_GAPS.md (2026-12-15/16).
    return {
        "schema_version": 1,
        "generated_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "source": "Prontera docs/CONTENT_GAP.md + docs/SCRIPTED_GAPS.md",
        "enabled": {
            "login": True,
            "role_create_select": True,
            "scene_move_aoi": True,
            "combat_loot_exp": True,
            "bag_equip_card_refine_enchant": True,
            "basic_shop": True,
            "party": True,
            "chat_map_party_private_offline": True,
            "friends": True,
            "system_mail_attachments": True,
            "job_change_33": True,
            "talent_tree_basic_nodes": True,
            "daily_checkin_and_quests": True,
            "mvp_basic_loop": True,
            "private_dungeon_solo_and_party": True,
            "scripted_scenes": [1000201, 1010601, 1011301, 1051001, 3120402, 3120702, 3120703],
        },
        "disabled": {
            "real_money_payment": True,
            "gacha_monthly_card_battle_pass": True,
            "official_pc_sdk_login": True,
            "official_voice_gme_imsdk": True,
            "closed_maps_count": 24,
            "disabled_functions_999_9999_count": 38,
            "scripted_scenes_fail_closed": [1000301, 1000401, 1000501, 1022001, 3120802],
        },
    }


def run_strpatch(dotnet: pathlib.Path, env: dict, strpatch: pathlib.Path, dll: pathlib.Path, *extra: str) -> None:
    if not strpatch.exists():
        raise FileNotFoundError(f"strpatch not built: {strpatch} (run scripts/build_patchers.sh)")
    cmd = [str(dotnet), str(strpatch), str(dll), *extra]
    print("+", " ".join(cmd))
    subprocess.run(cmd, env=env, check=True)


def verify_overlay(
    overlay_dir: pathlib.Path,
    official_dir: pathlib.Path,
    official_hashes_before: dict[str, tuple[int, str]],
    server_url: str,
    big_area: int,
    pem_text: str,
) -> dict:
    # 1) Verify official client directory was strictly untouched.
    for name, before in official_hashes_before.items():
        after = sha256_file(official_dir / "ro3_Data/Managed" / name)
        if after != before:
            raise RuntimeError(f"SAFETY FAILURE: official DLL modified: {name}")

    # 2) Verify patched strings and RSA key inside overlay DLLs (raw UTF-16LE bytes avoid odd-offset misalignment).
    managed = overlay_dir / "ro3_Data/Managed"
    ac_raw = (managed / "Assembly-CSharp.dll").read_bytes()
    net_raw = (managed / "Happyengine.Network.dll").read_bytes()
    ph_raw = (managed / "Phonest.Common.dll").read_bytes()

    want_sl = f"{server_url}/serverlist/v2/{big_area}/serverlist.json"
    want_sdk = f"{server_url}/sdk/login"
    want_pem = pem_text.strip()

    checks = {
        "official_untouched": True,
        "serverlist_in_assembly_csharp": want_sl.encode("utf-16le") in ac_raw,
        "serverlist_in_network": want_sl.encode("utf-16le") in net_raw,
        "sdk_login_in_network": want_sdk.encode("utf-16le") in net_raw,
        "gate_key_in_phonest_common": want_pem.encode("utf-16le") in ph_raw,
        "no_vfs_or_assets_copied": not (overlay_dir / "ro3_Data/StreamingAssets/VFS").exists(),
        "no_native_dlls_replaced": not (overlay_dir / "ro3_Data/Plugins").exists(),
    }
    if not all(checks.values()):
        raise RuntimeError(f"Overlay verification failed: {json.dumps(checks, ensure_ascii=False)}")

    # 3) Record presence of preserved native Windows DLLs in the official dir.
    plugins_dir = official_dir / "ro3_Data/Plugins/x86_64"
    preserved_present = [name for name in PRESERVED_NATIVE_PLUGINS if (plugins_dir / name).is_file()]
    preserved_missing = [name for name in PRESERVED_NATIVE_PLUGINS if name not in preserved_present]
    return {
        "checks": checks,
        "preserved_windows_native_present": preserved_present,
        "preserved_windows_native_missing": preserved_missing,
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", help="Optional override TOML config")
    parser.add_argument("--out", help="Overlay output directory (defaults to <native_build_dir>/../windows-overlay)")
    parser.add_argument("--lang", default="zh-CN", help="Language override: zh-CN | zh-TW | en")
    parser.add_argument("--version", default="0.2.0-p2", help="Overlay manifest version label")
    parser.add_argument("--pubkey-file", help="Use local PEM file instead of fetching from /prontera/gate-key.pem")
    args = parser.parse_args()

    lang_key = args.lang.strip().lower()
    if lang_key not in LANG_MAP:
        raise ValueError(f"Unsupported --lang {args.lang!r} (expected zh-CN, zh-TW, or en)")
    norm_lang, unity_lang = LANG_MAP[lang_key]

    cfg = load_config(args.config)
    official_dir: pathlib.Path = cfg["official_client_dir"]
    official_managed = official_dir / "ro3_Data/Managed"
    if not official_managed.is_dir():
        raise FileNotFoundError(f"Official Managed dir missing: {official_managed}")

    out_dir = (
        pathlib.Path(args.out).expanduser().resolve()
        if args.out
        else (cfg["native_build_dir"].parent / "windows-overlay").resolve()
    )
    if out_dir == official_dir.resolve() or official_dir.resolve() in out_dir.parents:
        raise RuntimeError(f"Refusing to write overlay inside official client dir: {out_dir}")

    server_url: str = cfg["server_url"]
    big_area: int = cfg["big_area"]
    dotnet_root: pathlib.Path = cfg["dotnet_root"]
    dotnet = dotnet_root / "dotnet"
    strpatch = REPO_ROOT / "tools/patchers/strpatch/bin/Release/net8.0/strpatch.dll"

    # Snapshot official hashes BEFORE doing anything.
    official_hashes_before = {name: sha256_file(official_managed / name) for name in OVERLAY_DLLS}

    if args.pubkey_file:
        pem_text = pathlib.Path(args.pubkey_file).read_text(encoding="utf-8").replace("\r\n", "\n").strip() + "\n"
        key_file = out_dir / ".gate-key.pem"
        out_dir.mkdir(parents=True, exist_ok=True)
        key_file.write_text(pem_text, encoding="utf-8")
    else:
        key_file = cfg["log_dir"] / "gate-key.pem"
        pem_text = fetch_gate_key(server_url, key_file)

    # Build clean overlay tree (no VFS, no native DLLs, no DXBC asset edits).
    if out_dir.exists():
        shutil.rmtree(out_dir)
    overlay_managed = out_dir / "ro3_Data/Managed"
    overlay_sa = out_dir / "ro3_Data/StreamingAssets"
    overlay_managed.mkdir(parents=True, exist_ok=True)
    overlay_sa.mkdir(parents=True, exist_ok=True)

    for name in OVERLAY_DLLS:
        shutil.copy2(official_managed / name, overlay_managed / name)

    env = dict(os.environ)
    env["DOTNET_ROOT"] = str(dotnet_root)
    env["PATH"] = f"{dotnet_root}:{env.get('PATH', '')}"

    run_strpatch(dotnet, env, strpatch, overlay_managed / "Assembly-CSharp.dll", "--server-url", server_url, "--big-area", str(big_area))
    run_strpatch(dotnet, env, strpatch, overlay_managed / "Happyengine.Network.dll", "--server-url", server_url, "--big-area", str(big_area))
    run_strpatch(dotnet, env, strpatch, overlay_managed / "Phonest.Common.dll", "--pubkey", str(key_file))

    # Write Ro3BuildSetting.json override preserving base fields.
    base_setting_path = official_dir / "ro3_Data/StreamingAssets/Ro3BuildSetting.json"
    if base_setting_path.is_file():
        setting = json.loads(base_setting_path.read_text(encoding="utf-8"))
    else:
        setting = {"GameCode": "rom", "ZoneCode": "seaTest", "Channel": "official"}
    setting["Language"] = unity_lang
    setting["crashsight"] = ""
    (overlay_sa / "Ro3BuildSetting.json").write_text(
        json.dumps(setting, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    # Write server capability / feature-flag metadata for launcher & future UI hook.
    (overlay_sa / "prontera-features.json").write_text(
        json.dumps(build_feature_flags(), ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    # Copy helper scripts into overlay root for portable Windows usage.
    for ps1 in ("apply_windows_overlay.ps1", "launch_windows.ps1"):
        src = REPO_ROOT / "scripts" / ps1
        if src.is_file():
            shutil.copy2(src, out_dir / ps1)

    verify = verify_overlay(out_dir, official_dir, official_hashes_before, server_url, big_area, pem_text)

    # Emit ro3-launcher compatible differential update manifest.
    files = []
    for p in sorted(out_dir.rglob("*")):
        if not p.is_file() or p.name in ("overlay-manifest.json", ".gate-key.pem"):
            continue
        rel = p.relative_to(out_dir).as_posix()
        sz, digest = sha256_file(p)
        files.append({
            "path": rel,
            "size": sz,
            "sha256": digest,
            "platform": "windows",
        })

    manifest = {
        "schema_version": 1,
        "version": args.version,
        "notes": f"Windows non-destructive overlay for {server_url} (big_area={big_area}, lang={norm_lang})",
        "server_url": server_url,
        "big_area": big_area,
        "language": norm_lang,
        "gate_key_sha256": hashlib.sha256(pem_text.encode("utf-8")).hexdigest(),
        "files": files,
    }
    manifest_path = out_dir / "overlay-manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Clean temporary PEM if created inside overlay.
    tmp_pem = out_dir / ".gate-key.pem"
    if tmp_pem.exists():
        tmp_pem.unlink()

    report = {
        "overlay_dir": str(out_dir),
        "manifest": str(manifest_path),
        "file_count": len(files),
        "total_bytes": sum(f["size"] for f in files),
        "server_url": server_url,
        "big_area": big_area,
        "language": norm_lang,
        "gate_key_sha256": manifest["gate_key_sha256"],
        **verify,
    }
    print(json.dumps(report, ensure_ascii=False, indent=2))
    print("WINDOWS_OVERLAY_OK")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"WINDOWS_OVERLAY_FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
