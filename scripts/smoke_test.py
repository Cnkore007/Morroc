#!/usr/bin/env python3
"""Automated P0 smoke test: server reachability, bundle hygiene, launch, heartbeat & log scan."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import signal
import socket
import subprocess
import sys
import time
import urllib.parse
import urllib.request

from common import assert_bundle_valid, load_config


def check_http_json(url: str, timeout: float = 8.0) -> str:
    with urllib.request.urlopen(url, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status} for {url}")
        return resp.read().decode("utf-8", errors="replace")


def check_tcp(host: str, port: int, timeout: float = 5.0) -> None:
    with socket.create_connection((host, port), timeout=timeout):
        pass


def parse_serverlist_gates(raw: str) -> list[str]:
    prefix = "RO3_RECOVERY_JSON:"
    payload = raw[len(prefix):] if raw.startswith(prefix) else raw
    data = json.loads(payload)
    gates: list[str] = []
    d = data.get("data", {})
    gates.extend(d.get("ms_gate", []) or [])
    for c in d.get("clusters", []) or []:
        gates.extend(c.get("game_gate", []) or [])
    return sorted(set(gates))


def check_server(server_url: str, big_area: int) -> dict:
    status_raw = check_http_json(f"{server_url}/prontera/status")
    status_data = json.loads(status_raw)
    sl_raw = check_http_json(f"{server_url}/serverlist/v2/{big_area}/serverlist.json")
    pem_raw = check_http_json(f"{server_url}/prontera/gate-key.pem").replace("\r\n", "\n").strip()
    if "BEGIN RSA PUBLIC KEY" not in pem_raw:
        raise RuntimeError("Invalid gate-key.pem from server")
    gates = parse_serverlist_gates(sl_raw)
    tcp_ok = {}
    for g in gates:
        host, port_s = g.rsplit(":", 1)
        check_tcp(host, int(port_s))
        tcp_ok[g] = True
    return {
        "server_url": server_url,
        "status": status_data,
        "gates": gates,
        "tcp_ok": tcp_ok,
        "gate_key_sha_len": len(pem_raw),
        "gate_key_pem": pem_raw,
    }


def check_bundle(app_path: pathlib.Path, server_url: str, big_area: int, pem_text: str) -> dict:
    return assert_bundle_valid(app_path, server_url, big_area, pem_text)


def run_client_smoke(cfg: dict) -> dict:
    app_path: pathlib.Path = cfg["app_path"]
    app_bin = app_path / "Contents/MacOS" / cfg["product_name"]
    rust_launcher = cfg["native_build_dir"] / "ro3-launcher"
    legacy_launcher = cfg["native_build_dir"] / "ro3launch"
    launcher = rust_launcher if rust_launcher.is_file() else legacy_launcher
    log_dir: pathlib.Path = cfg["log_dir"]
    log_dir.mkdir(parents=True, exist_ok=True)
    log_file = log_dir / "p0-smoke-player.log"
    hb_file = log_dir / "heartbeat.log"
    shot_file = log_dir / "shot.png"
    wait_s = int(cfg["smoke_wait_seconds"])

    # Disable macOS window restoration popups for repeatable launches
    subprocess.run(
        ["defaults", "write", cfg["bundle_id"], "ApplePersistenceIgnoreState", "-bool", "YES"],
        check=False,
    )

    for p in (log_file, hb_file):
        if p.exists():
            p.unlink()

    env = dict(os.environ)
    env["RO3_LOG_DIR"] = str(log_dir)
    env["RO3_DIAG"] = "1"

    shot_before = shot_file.stat().st_mtime if shot_file.exists() else 0.0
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

    alive_during = True
    try:
        deadline = time.time() + wait_s
        while time.time() < deadline:
            if proc.poll() is not None:
                alive_during = False
                break
            time.sleep(2)
    finally:
        if proc.poll() is None:
            subprocess.run(["pkill", "-TERM", "-f", str(app_bin)], check=False)
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
                subprocess.run(["pkill", "-9", "-f", str(app_bin)], check=False)
                proc.wait(timeout=5)

    launch_out = proc.stdout.read() if proc.stdout else ""
    log_text = log_file.read_text(encoding="utf-8", errors="replace") if log_file.exists() else ""
    hb_lines = hb_file.read_text(encoding="utf-8", errors="replace").splitlines() if hb_file.exists() else []
    shot_updated = shot_file.exists() and shot_file.stat().st_mtime > shot_before

    frames = []
    for line in hb_lines:
        m = re.search(r"frame=(\d+)", line)
        if m:
            frames.append(int(m.group(1)))

    lua_recovery_count = len(re.findall(r"\[LuaRecovery\]", log_text))
    missing_scripts = len(re.findall(r"is missing", log_text))
    dll_not_found = sorted(set(re.findall(r"DllNotFoundException:[^\n]+", log_text)))
    entry_not_found = sorted(set(re.findall(r"EntryPointNotFoundException:[^\n]+", log_text)))
    type_load_errors = sorted(set(re.findall(r"TypeLoadException:[^\n]+", log_text)))
    all_exceptions = sorted(set(re.findall(r"(?:^|[\s:])([A-Za-z0-9_.]*Exception:[^\n]+)", log_text, flags=re.MULTILINE)))
    shader_unsupported = len(set(re.findall(r"ERROR: Shader (.*?) shader is not supported", log_text)))
    encoding_936 = "Encoding 936" in log_text
    selfcheck_lines = re.findall(r"\[MacPlatformFix\] selfcheck[^\n]+", log_text)
    cp936_selfcheck_ok = any("selfcheck cp936=" in l and "FAIL" not in l for l in selfcheck_lines)
    vtable_selfcheck_ok = any("selfcheck vtable oc=True acore=True" in l for l in selfcheck_lines)
    win32_dll_errors = [x for x in dll_not_found if any(w in x.lower() for w in ("kernel32", "user32", "imm32", "shell32"))]

    return {
        "alive_full_window": alive_during,
        "wait_seconds": wait_s,
        "log_file": str(log_file),
        "log_bytes": len(log_text.encode("utf-8")),
        "launcher_output_tail": launch_out.splitlines()[-10:],
        "heartbeat_samples": len(hb_lines),
        "heartbeat_frames": frames,
        "heartbeat_advanced": len(frames) >= 2 and frames[-1] > frames[0],
        "legacy_heartbeat_detected": False,
        "shot_file": str(shot_file),
        "shot_updated": shot_updated,
        "lua_recovery_count": lua_recovery_count,
        "missing_scripts": missing_scripts,
        "dll_not_found": dll_not_found,
        "win32_dll_errors": win32_dll_errors,
        "entry_point_not_found": entry_not_found,
        "type_load_errors": type_load_errors,
        "all_exceptions": all_exceptions,
        "selfcheck_lines": selfcheck_lines,
        "cp936_selfcheck_ok": cp936_selfcheck_ok,
        "vtable_selfcheck_ok": vtable_selfcheck_ok,
        "unsupported_shader_count": shader_unsupported,
        "encoding_936_seen": encoding_936,
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", help="Optional override TOML config")
    parser.add_argument("--no-launch", action="store_true", help="Only run server & bundle checks")
    args = parser.parse_args()

    cfg = load_config(args.config)
    server = check_server(cfg["server_url"], cfg["big_area"])
    pem_text = server.pop("gate_key_pem")
    bundle = check_bundle(cfg["app_path"], cfg["server_url"], cfg["big_area"], pem_text)

    report = {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "server": server,
        "bundle": bundle,
    }

    if not args.no_launch:
        runtime = run_client_smoke(cfg)
        report["runtime"] = runtime
        passed = (
            runtime["alive_full_window"]
            and runtime["lua_recovery_count"] > 0
            and len(runtime["dll_not_found"]) == 0
            and len(runtime["win32_dll_errors"]) == 0
            and len(runtime["entry_point_not_found"]) == 0
            and len(runtime["type_load_errors"]) == 0
            and runtime["cp936_selfcheck_ok"]
            and runtime["vtable_selfcheck_ok"]
        )
        report["passed"] = passed
    else:
        report["passed"] = True

    out_path = cfg["log_dir"] / "p0-smoke-report.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    print(f"Report written: {out_path}")
    if not report["passed"]:
        sys.exit(1)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"SMOKE_FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
