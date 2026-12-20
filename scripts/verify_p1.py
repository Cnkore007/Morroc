#!/usr/bin/env python3
"""Automated P1 verification: login -> load sc_creator_002 -> load map 10111 (sc_prt_fild08_001) -> FPS -> clean quit."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time

from common import load_config


def parse_heartbeats(hb_file: pathlib.Path) -> list[tuple[int, float]]:
    if not hb_file.exists():
        return []
    out: list[tuple[int, float]] = []
    for line in hb_file.read_text(encoding="utf-8", errors="replace").splitlines():
        m = re.search(r"frame=(\d+)\s+realtime=([0-9.]+)", line)
        if m:
            out.append((int(m.group(1)), float(m.group(2))))
    return out


def compute_fps(samples: list[tuple[int, float]]) -> float | None:
    if len(samples) < 2:
        return None
    df = samples[-1][0] - samples[0][0]
    dt = samples[-1][1] - samples[0][1]
    if dt <= 0.1 or df < 0:
        return None
    return round(df / dt, 1)


def wait_for_log_marker(log_file: pathlib.Path, pattern: str, timeout_s: float) -> bool:
    rx = re.compile(pattern)
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        if log_file.exists():
            txt = log_file.read_text(encoding="utf-8", errors="replace")
            if rx.search(txt):
                return True
        time.sleep(1.5)
    return False


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", help="Optional override TOML config")
    parser.add_argument("--map-scene", default="sc_prt_fild08_001", help="Map scene resource name (10111 default)")
    parser.add_argument("--creator-scene", default="sc_creator_002", help="Creator scene resource name")
    args = parser.parse_args()

    cfg = load_config(args.config)
    app_path: pathlib.Path = cfg["app_path"]
    app_bin = app_path / "Contents/MacOS" / cfg["product_name"]
    rust_launcher = cfg["native_build_dir"] / "ro3-launcher"
    legacy_launcher = cfg["native_build_dir"] / "ro3launch"
    launcher = rust_launcher if rust_launcher.is_file() else legacy_launcher
    log_dir: pathlib.Path = cfg["log_dir"]
    log_dir.mkdir(parents=True, exist_ok=True)

    log_file = log_dir / "p1-verify-player.log"
    hb_file = log_dir / "heartbeat.log"
    shot_file = log_dir / "shot.png"
    shot_login = log_dir / "p1-shot-login.png"
    shot_map = log_dir / "p1-shot-10111.png"
    map_cam_shot = log_dir / "map-cam-shot.png"
    map_screen_shot = log_dir / "map-screen-shot.png"
    loadmap_flag = log_dir / "loadmap.flag"
    activate_flag = log_dir / "activate.flag"

    for p in (log_file, hb_file, loadmap_flag, activate_flag, shot_login, shot_map, map_cam_shot, map_screen_shot):
        if p.exists():
            p.unlink()

    subprocess.run(
        ["defaults", "write", cfg["bundle_id"], "ApplePersistenceIgnoreState", "-bool", "YES"],
        check=False,
    )

    env = dict(os.environ)
    env["RO3_LOG_DIR"] = str(log_dir)
    env["RO3_DIAG"] = "1"

    if launcher == rust_launcher:
        cmd = [
            str(launcher),
            "launch",
            "--app", str(app_bin),
            "--server", cfg["server_url"],
            "--big-area", str(cfg["big_area"]),
            "--log", str(log_file),
            "--log-dir", str(log_dir),
            "--width", str(cfg["window_width"]),
            "--height", str(cfg["window_height"]),
        ]
    else:
        cmd = [
            str(launcher),
            "--app", str(app_bin),
            "--log", str(log_file),
            "--log-dir", str(log_dir),
            "--width", str(cfg["window_width"]),
            "--height", str(cfg["window_height"]),
        ]
    print("==> launching:", " ".join(cmd))
    proc = subprocess.Popen(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    clean_quit = False
    quit_method = "none"
    exit_code: int | None = None
    login_fps: float | None = None
    map_fps: float | None = None
    creator_invoked = False
    map_invoked = False
    map_cam_ready = False

    try:
        # 1) Wait for login UI and screenshot baseline
        print("==> waiting for login UI / MacPlatformFix init")
        ready = wait_for_log_marker(log_file, r"\[MacPlatformFix\] screenshot ->", 40)
        if not ready:
            time.sleep(5)
        time.sleep(10)
        login_samples = parse_heartbeats(hb_file)
        login_fps = compute_fps(login_samples)
        if shot_file.exists():
            shutil.copy2(shot_file, shot_login)

        # 2) Load creator scene (sc_creator_002)
        if proc.poll() is None:
            print(f"==> loading creator scene: {args.creator_scene}")
            loadmap_flag.write_text(args.creator_scene, encoding="utf-8")
            creator_invoked = wait_for_log_marker(log_file, r"AsyncLoadAsset invoked", 20)
            time.sleep(12)

        # 3) Load map 10111 (sc_prt_fild08_001) and measure FPS after camera setup
        if proc.poll() is None:
            print(f"==> loading map scene: {args.map_scene}")
            loadmap_flag.write_text(args.map_scene, encoding="utf-8")
            map_invoked = wait_for_log_marker(log_file, r"loadmap request " + re.escape(args.map_scene), 20)
            map_cam_ready = wait_for_log_marker(log_file, r"\[MacPlatformFix\] map camera created", 35)
            wait_for_log_marker(log_file, r"\[MacPlatformFix\] map-cam-shot ->", 20)
            time.sleep(2)
            hb_before = len(parse_heartbeats(hb_file))
            # Let map render several heartbeat intervals to measure real FPS without Burst
            time.sleep(16)
            all_hb = parse_heartbeats(hb_file)
            map_fps = compute_fps(all_hb[hb_before:] if hb_before < len(all_hb) - 1 else all_hb[-3:])
            if map_cam_shot.exists():
                shutil.copy2(map_cam_shot, shot_map)
            elif shot_file.exists():
                shutil.copy2(shot_file, shot_map)

        # 4) Request graceful Cocoa quit so OnApplicationQuit() runs (tests AVProVideo Deinit!)
        if proc.poll() is None:
            print("==> requesting graceful quit via AppleScript")
            quit_method = "applescript"
            subprocess.run(
                ["osascript", "-e", f'tell application id "{cfg["bundle_id"]}" to quit'],
                check=False,
                timeout=10,
            )
            try:
                exit_code = proc.wait(timeout=15)
                clean_quit = True
            except subprocess.TimeoutExpired:
                print("==> graceful quit timed out, falling back to SIGTERM")
                quit_method = "sigterm"
                subprocess.run(["pkill", "-TERM", "-f", str(app_bin)], check=False)
                try:
                    exit_code = proc.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    quit_method = "sigkill"
                    proc.kill()
                    subprocess.run(["pkill", "-9", "-f", str(app_bin)], check=False)
                    exit_code = proc.wait(timeout=5)
        else:
            exit_code = proc.returncode
    finally:
        if proc.poll() is None:
            subprocess.run(["pkill", "-9", "-f", str(app_bin)], check=False)

    log_text = log_file.read_text(encoding="utf-8", errors="replace") if log_file.exists() else ""
    dll_not_found = sorted(set(re.findall(r"DllNotFoundException:[^\n]+", log_text)))
    entry_not_found = sorted(set(re.findall(r"EntryPointNotFoundException:[^\n]+", log_text)))
    type_load_errors = sorted(set(re.findall(r"TypeLoadException:[^\n]+", log_text)))
    all_exceptions = sorted(set(re.findall(r"(?:^|[\s:])([A-Za-z0-9_.]*Exception:[^\n]+)", log_text, flags=re.MULTILINE)))
    unsupported_shaders = sorted(set(re.findall(r"ERROR: Shader (.*?) shader is not supported", log_text)))
    selfcheck_lines = re.findall(r"\[MacPlatformFix\] selfcheck[^\n]+", log_text)
    map_roots = re.findall(r"\[MacPlatformFix\] maproot[^\n]+", log_text)
    census_lines = re.findall(r"\[MacPlatformFix\] census[^\n]+", log_text)
    scene_lines = re.findall(r"\[MacPlatformFix\] scene \d+[^\n]+", log_text)
    avpro_quit = bool(re.search(r"\[AVProVideo\] Shutdown", log_text))
    nrm_inst = re.findall(r"\[MacPlatformFix\] NewResourceManager inst=[^\n]+", log_text)
    handles = re.findall(r"\[MacPlatformFix\] AsyncLoadAsset invoked handle=[^\n]+", log_text)
    encoding_936 = "Encoding 936" in log_text
    native_mentions = {
        lib: len(re.findall(re.escape(lib), log_text, flags=re.IGNORECASE))
        for lib in ("sqlite3", "ikcp", "httpdns", "NetworkDiagnosis", "YetAnotherHttpHandler", "windowsplugin", "winuiplugin")
    }

    report = {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "creator_scene": args.creator_scene,
        "map_scene": args.map_scene,
        "creator_invoked": creator_invoked,
        "map_invoked": map_invoked,
        "map_cam_ready": map_cam_ready,
        "nrm_inst": nrm_inst,
        "load_handles": handles,
        "scene_lines": scene_lines,
        "map_roots": map_roots,
        "census_tail": census_lines[-3:],
        "login_fps": login_fps,
        "map_fps": map_fps,
        "quit_method": quit_method,
        "clean_quit": clean_quit,
        "exit_code": exit_code,
        "avpro_shutdown_seen": avpro_quit,
        "shot_login": str(shot_login) if shot_login.exists() else None,
        "shot_map": str(shot_map) if shot_map.exists() else None,
        "log_file": str(log_file),
        "log_bytes": len(log_text.encode("utf-8")),
        "selfcheck_lines": selfcheck_lines,
        "encoding_936_seen": encoding_936,
        "dll_not_found": dll_not_found,
        "entry_point_not_found": entry_not_found,
        "type_load_errors": type_load_errors,
        "all_exceptions": all_exceptions,
        "unsupported_shader_count": len(unsupported_shaders),
        "unsupported_shaders": unsupported_shaders,
        "native_mentions": native_mentions,
    }
    report["passed"] = (
        creator_invoked
        and map_invoked
        and map_cam_ready
        and clean_quit
        and len(dll_not_found) == 0
        and len(entry_not_found) == 0
        and len(type_load_errors) == 0
        and len(all_exceptions) == 0
        and not encoding_936
    )

    out_path = log_dir / "p1-verify-report.json"
    out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    print(f"Report written: {out_path}")
    if not report["passed"]:
        sys.exit(1)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"P1_VERIFY_FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
