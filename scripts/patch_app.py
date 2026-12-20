#!/usr/bin/env python3
"""Patch built macOS .app bundle for the configured Prontera server and clean PlugIns hygiene."""

from __future__ import annotations

import argparse
import os
import pathlib
import shutil
import subprocess
import sys
import urllib.request

from common import I18N_DLLS, REPO_ROOT, SHIPPED_DYLIBS, assert_bundle_valid, load_config

# Obsolete disguised Win32 Mach-Os and redundant stub dylibs (custom DLLs have 0 Win32 P/Invokes).
OBSOLETE_FAKE_LIBS = [
    "imm32.dll",
    "kernel32.dll",
    "shell32.dll",
    "user32.dll",
    "libimm32.dll",
    "libkernel32.dll",
    "libshell32.dll",
    "libuser32.dll",
    "libimm32.dylib",
    "libkernel32.dylib",
    "libshell32.dylib",
    "libuser32.dylib",
]


def fetch_gate_key(server_url: str, dest: pathlib.Path) -> str:
    url = f"{server_url}/prontera/gate-key.pem"
    print(f"==> fetching gate public key: {url}")
    with urllib.request.urlopen(url, timeout=10) as resp:
        if resp.status != 200:
            raise RuntimeError(f"GET {url} returned HTTP {resp.status}")
        pem = resp.read().decode("utf-8").replace("\r\n", "\n").strip() + "\n"
    if "BEGIN RSA PUBLIC KEY" not in pem:
        raise RuntimeError(f"Unexpected gate-key payload from {url}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(pem, encoding="utf-8")
    return pem


def run_dotnet(dotnet: pathlib.Path, env: dict, dll: pathlib.Path, *args: str) -> None:
    if not dll.exists():
        raise FileNotFoundError(f"Patcher not built: {dll} (run scripts/build_patchers.sh)")
    cmd = [str(dotnet), str(dll), *args]
    print("+", " ".join(cmd))
    subprocess.run(cmd, env=env, check=True)


def backup_once(managed: pathlib.Path, backup_dir: pathlib.Path, names: list[str]) -> None:
    backup_dir.mkdir(parents=True, exist_ok=True)
    for name in names:
        src = managed / name
        dst = backup_dir / name
        if src.exists() and not dst.exists():
            shutil.copy2(src, dst)
            print(f"backed up {name} -> {dst}")


def replace_symlink(link: pathlib.Path, target: pathlib.Path) -> None:
    if not target.exists():
        raise FileNotFoundError(f"StreamingAssets source missing: {target}")
    if link.is_symlink() or link.is_file():
        link.unlink()
    elif link.is_dir():
        shutil.rmtree(link)
    link.symlink_to(target)
    print(f"symlink {link} -> {target}")


def clean_obsolete_libs(dirs: list[pathlib.Path]) -> int:
    removed = 0
    for d in dirs:
        if not d.exists():
            continue
        for name in OBSOLETE_FAKE_LIBS:
            p = d / name
            if p.exists() or p.is_symlink():
                p.unlink()
                removed += 1
                print(f"removed obsolete {p}")
    return removed


def verify_bundle(app_path: pathlib.Path, server_url: str, big_area: int, pem_text: str) -> None:
    assert_bundle_valid(app_path, server_url, big_area, pem_text)
    print("PATCH_VERIFY_OK")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", help="Optional override TOML config")
    parser.add_argument("--skip-copy-recovery", action="store_true", help="Keep existing Recovery dir if present")
    args = parser.parse_args()

    cfg = load_config(args.config)
    app_path: pathlib.Path = cfg["app_path"]
    official_sa = cfg["official_client_dir"] / "ro3_Data/StreamingAssets"
    managed = app_path / "Contents/Resources/Data/Managed"
    native_dir: pathlib.Path = cfg["native_build_dir"]
    dotnet_root: pathlib.Path = cfg["dotnet_root"]
    dotnet = dotnet_root / "dotnet"
    log_dir: pathlib.Path = cfg["log_dir"]
    server_url: str = cfg["server_url"]
    big_area: int = cfg["big_area"]
    patchers = REPO_ROOT / "tools/patchers"

    if not managed.exists():
        raise FileNotFoundError(f"App Managed dir not found: {managed}")
    if not dotnet.exists():
        raise FileNotFoundError(f"dotnet binary not found: {dotnet}")

    key_file = log_dir / "gate-key.pem"
    pem_text = fetch_gate_key(server_url, key_file)

    target_dlls = [
        "Phonest.Core.dll",
        "Assembly-CSharp.dll",
        "Happyengine.Network.dll",
        "Phonest.Common.dll",
        "HL.dll",
        "AK.Wwise.Unity.API.dll",
        "AK.Wwise.Unity.MonoBehaviour.dll",
        "Happyengine.WorldStream.Runtime.dll",
    ]
    backup_once(managed, cfg["dll_backup_dir"], target_dlls)

    env = dict(os.environ)
    env["DOTNET_ROOT"] = str(dotnet_root)
    env["PATH"] = f"{dotnet_root}:{env.get('PATH', '')}"

    run_dotnet(dotnet, env, patchers / "patcher2/bin/Release/net8.0/patcher2.dll", str(managed / "Phonest.Core.dll"))
    run_dotnet(
        dotnet,
        env,
        patchers / "vtablefix/bin/Release/net8.0/vtablefix.dll",
        str(managed / "HL.dll"),
        str(managed / "Assembly-CSharp.dll"),
        str(managed / "Happyengine.WorldStream.Runtime.dll"),
    )
    run_dotnet(
        dotnet,
        env,
        patchers / "noop/bin/Release/net8.0/noop.dll",
        str(managed / "AK.Wwise.Unity.API.dll"),
        "AkUnitySoundEngineInitialization::InitializeSoundEngine",
    )
    run_dotnet(
        dotnet,
        env,
        patchers / "noop/bin/Release/net8.0/noop.dll",
        str(managed / "AK.Wwise.Unity.MonoBehaviour.dll"),
        "AkInitializer::CreateRoomGeometryData",
    )
    run_dotnet(
        dotnet,
        env,
        patchers / "noop/bin/Release/net8.0/noop.dll",
        str(managed / "Assembly-CSharp.dll"),
        "AVProVideoPlayerAdapter::Obf_k",
    )
    for name in ("Assembly-CSharp.dll", "Happyengine.Network.dll"):
        run_dotnet(
            dotnet,
            env,
            patchers / "strpatch/bin/Release/net8.0/strpatch.dll",
            str(managed / name),
            "--server-url",
            server_url,
            "--big-area",
            str(big_area),
        )
    run_dotnet(
        dotnet,
        env,
        patchers / "strpatch/bin/Release/net8.0/strpatch.dll",
        str(managed / "Phonest.Common.dll"),
        "--pubkey",
        str(key_file),
    )

    # Deploy matching Mono I18N codepage assemblies (fixes Encoding 936 / GBK crash in TMP_InputField)
    unity_mono_dir = cfg["unity_path"].parent.parent / "MonoBleedingEdge/lib/mono/net_4_x-macos"
    for name in I18N_DLLS:
        src = unity_mono_dir / name
        if not src.exists():
            raise FileNotFoundError(f"Missing Mono I18N assembly: {src}")
        shutil.copy2(src, managed / name)
    print(f"deployed {len(I18N_DLLS)} I18N assemblies from {unity_mono_dir}")

    # Deploy universal macOS native dylibs
    plugins_dir = app_path / "Contents/PlugIns"
    mono_dir = app_path / "Contents/Frameworks/MonoEmbedRuntime/osx"
    plugins_dir.mkdir(parents=True, exist_ok=True)
    mono_dir.mkdir(parents=True, exist_ok=True)
    for lib in SHIPPED_DYLIBS:
        src = native_dir / lib
        if not src.exists():
            raise FileNotFoundError(f"Missing native library: {src}")
        shutil.copy2(src, plugins_dir / lib)
        shutil.copy2(src, mono_dir / lib)
    print(f"deployed {len(SHIPPED_DYLIBS)} dylibs -> PlugIns & MonoEmbedRuntime/osx")

    removed = clean_obsolete_libs([app_path / "Contents/MacOS", plugins_dir, mono_dir])
    print(f"cleaned {removed} obsolete fake Win32 libs")

    # Wire StreamingAssets to official_client_dir from config
    sa = app_path / "Contents/Resources/Data/StreamingAssets"
    sa.mkdir(parents=True, exist_ok=True)
    replace_symlink(sa / "VFS", official_sa / "VFS")
    replace_symlink(sa / "LocalProto", official_sa / "LocalProto")

    recovery_dst = sa / "Recovery"
    if recovery_dst.is_symlink():
        recovery_dst.unlink()
    if not (args.skip_copy_recovery and recovery_dst.exists()):
        recovery_src = official_sa / "Recovery"
        if not recovery_src.exists():
            raise FileNotFoundError(f"Recovery dir missing: {recovery_src}")
        recovery_dst.mkdir(parents=True, exist_ok=True)
        subprocess.run(["rsync", "-a", "--delete", f"{recovery_src}/", f"{recovery_dst}/"], check=True)
        print(f"synced Recovery -> {recovery_dst}")

    build_setting = official_sa / "Ro3BuildSetting.json"
    if build_setting.exists():
        shutil.copy2(build_setting, sa / "Ro3BuildSetting.json")

    verify_bundle(app_path, server_url, big_area, pem_text)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
