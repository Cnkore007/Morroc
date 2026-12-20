use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use anyhow::{bail, Context, Result};

use crate::config::map_language_setting;
use crate::protocol::{check_server, format_launch_proof, random_hex64, LAUNCH_PROOF_TTL_SECS};

#[derive(Debug, Clone)]
pub struct LaunchOptions {
    pub app_binary: PathBuf,
    pub log_file: PathBuf,
    pub log_dir: PathBuf,
    pub width: u32,
    pub height: u32,
    pub fullscreen: bool,
    pub server_url: String,
    pub big_area: u32,
    pub pinned_gate_key_sha256: Option<String>,
    pub language: String,
    pub skip_preflight: bool,
    pub preflight_timeout: Duration,
}

#[derive(Debug, Clone)]
pub struct LaunchResult {
    pub pid: u32,
    pub exit_code: i32,
}

/// Updates `Language` inside a writable app bundle or overlay copy only (never mutates official dir).
pub fn apply_language_override(app_binary: &Path, lang_code: &str, official_dir: Option<&Path>) -> Result<Option<PathBuf>> {
    let (_, unity_lang) = map_language_setting(lang_code)?;
    if let Some(off) = official_dir {
        let canon_app = fs::canonicalize(app_binary).unwrap_or_else(|_| app_binary.to_path_buf());
        let canon_off = fs::canonicalize(off).unwrap_or_else(|_| off.to_path_buf());
        if canon_app.starts_with(&canon_off) {
            return Ok(None);
        }
    }

    let candidates = [
        // macOS .app/Contents/MacOS/<Name> -> Contents/Resources/Data/StreamingAssets/Ro3BuildSetting.json
        app_binary
            .parent()
            .and_then(|p| p.parent())
            .map(|p| p.join("Resources/Data/StreamingAssets/Ro3BuildSetting.json")),
        // Windows <dir>/ro3.exe -> <dir>/ro3_Data/StreamingAssets/Ro3BuildSetting.json
        app_binary
            .parent()
            .map(|p| p.join("ro3_Data/StreamingAssets/Ro3BuildSetting.json")),
    ];

    for maybe_path in candidates.into_iter().flatten() {
        if !maybe_path.is_file() {
            continue;
        }
        let raw = fs::read_to_string(&maybe_path)
            .with_context(|| format!("failed to read {}", maybe_path.display()))?;
        let mut json: serde_json::Value = serde_json::from_str(&raw)
            .with_context(|| format!("invalid JSON in {}", maybe_path.display()))?;
        if let Some(obj) = json.as_object_mut() {
            if obj.get("Language").and_then(|v| v.as_str()) == Some(unity_lang) {
                return Ok(Some(maybe_path));
            }
            obj.insert("Language".to_string(), serde_json::Value::String(unity_lang.to_string()));
            let out = serde_json::to_string_pretty(&json)? + "\n";
            fs::write(&maybe_path, out)
                .with_context(|| format!("failed to update {}", maybe_path.display()))?;
            return Ok(Some(maybe_path));
        }
    }
    Ok(None)
}

pub fn run_launch(opts: &LaunchOptions, official_dir: Option<&Path>) -> Result<LaunchResult> {
    if !opts.app_binary.is_file() {
        bail!("client executable not found: {}", opts.app_binary.display());
    }
    let (norm_lang, unity_lang) = map_language_setting(&opts.language)?;

    if !opts.skip_preflight {
        let report = check_server(
            &opts.server_url,
            opts.big_area,
            opts.pinned_gate_key_sha256.as_deref(),
            opts.preflight_timeout,
        )?;
        if report.gate_key_pin_ok == Some(false) {
            bail!(
                "gate RSA key fingerprint mismatch (got {}, expected {})",
                report.gate_key_sha256,
                opts.pinned_gate_key_sha256.as_deref().unwrap_or("")
            );
        }
        if !report.ok {
            bail!("server preflight failed: gates unreachable at {}", opts.server_url);
        }
    }

    fs::create_dir_all(&opts.log_dir)
        .with_context(|| format!("failed to create log dir {}", opts.log_dir.display()))?;
    if let Some(parent) = opts.log_file.parent() {
        if !parent.as_os_str().is_empty() {
            fs::create_dir_all(parent)
                .with_context(|| format!("failed to create log parent {}", parent.display()))?;
        }
    }

    let _ = apply_language_override(&opts.app_binary, norm_lang, official_dir)?;

    let extra_env = [
        ("RO3_LOG_DIR", opts.log_dir.to_string_lossy().to_string()),
        ("RO3_SERVER_URL", opts.server_url.clone()),
        ("RO3_LANG", norm_lang.to_string()),
        ("RO3_UNITY_LANG", unity_lang.to_string()),
    ];
    let game_args = vec![
        "-logFile".to_string(),
        opts.log_file.to_string_lossy().to_string(),
        "-stackTraceLogType".to_string(),
        "Full".to_string(),
        "-screen-fullscreen".to_string(),
        if opts.fullscreen { "1" } else { "0" }.to_string(),
        "-screen-width".to_string(),
        opts.width.to_string(),
        "-screen-height".to_string(),
        opts.height.to_string(),
    ];

    spawn_with_proof(&opts.app_binary, &game_args, &extra_env)
}

fn unix_now() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs() as i64
}

#[cfg(unix)]
fn spawn_with_proof(
    app_binary: &Path,
    game_args: &[String],
    extra_env: &[(&str, String)],
) -> Result<LaunchResult> {
    use std::os::unix::process::CommandExt;
    use std::process::Command;

    use crate::protocol::LAUNCH_PROOF_ENV;

    let mut fds = [0i32; 2];
    if unsafe { libc::pipe(fds.as_mut_ptr()) } != 0 {
        return Err(std::io::Error::last_os_error()).context("pipe() failed");
    }
    let rfd = fds[0];
    let wfd = fds[1];

    // Keep read fd inheritable across exec; mark write fd close-on-exec.
    unsafe {
        let rflags = libc::fcntl(rfd, libc::F_GETFD);
        if rflags >= 0 {
            libc::fcntl(rfd, libc::F_SETFD, rflags & !libc::FD_CLOEXEC);
        }
        let wflags = libc::fcntl(wfd, libc::F_GETFD);
        if wflags >= 0 {
            libc::fcntl(wfd, libc::F_SETFD, wflags | libc::FD_CLOEXEC);
        }
    }

    let mut cmd = Command::new(app_binary);
    cmd.args(game_args);
    for (k, v) in extra_env {
        cmd.env(k, v);
    }
    cmd.env(LAUNCH_PROOF_ENV, rfd.to_string());
    unsafe {
        cmd.pre_exec(move || {
            libc::close(wfd);
            Ok(())
        });
    }

    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(e) => {
            unsafe {
                libc::close(rfd);
                libc::close(wfd);
            }
            return Err(e).with_context(|| format!("failed to spawn {}", app_binary.display()));
        }
    };
    unsafe {
        libc::close(rfd);
    }

    let pid = child.id();
    let proof = format_launch_proof(pid, unix_now(), LAUNCH_PROOF_TTL_SECS, &random_hex64())?;
    let bytes = proof.as_bytes();
    let mut written = 0usize;
    while written < bytes.len() {
        let n = unsafe {
            libc::write(
                wfd,
                bytes[written..].as_ptr() as *const libc::c_void,
                bytes.len() - written,
            )
        };
        if n < 0 {
            let err = std::io::Error::last_os_error();
            if err.kind() == std::io::ErrorKind::Interrupted {
                continue;
            }
            unsafe {
                libc::close(wfd);
            }
            return Err(err).context("failed to write launch proof to pipe");
        }
        written += n as usize;
    }
    unsafe {
        libc::close(wfd);
    }

    eprintln!("[ro3-launcher] pid={pid} proof sent");
    let status = child.wait().context("failed waiting for client process")?;
    let code = status.code().unwrap_or(1);
    eprintln!("[ro3-launcher] exit code={code}");
    Ok(LaunchResult {
        pid,
        exit_code: code,
    })
}

#[cfg(windows)]
fn spawn_with_proof(
    app_binary: &Path,
    game_args: &[String],
    extra_env: &[(&str, String)],
) -> Result<LaunchResult> {
    use std::collections::BTreeMap;
    use std::env;
    use std::ffi::OsStr;
    use std::os::windows::ffi::OsStrExt;
    use std::ptr;

    use windows_sys::Win32::Foundation::{
        CloseHandle, SetHandleInformation, HANDLE, HANDLE_FLAG_INHERIT,
    };
    use windows_sys::Win32::Security::SECURITY_ATTRIBUTES;
    use windows_sys::Win32::Storage::FileSystem::WriteFile;
    use windows_sys::Win32::System::Pipes::CreatePipe;
    use windows_sys::Win32::System::Threading::{
        CreateProcessW, GetExitCodeProcess, WaitForSingleObject, CREATE_UNICODE_ENVIRONMENT,
        INFINITE, PROCESS_INFORMATION, STARTUPINFOW,
    };

    use crate::protocol::LAUNCH_PROOF_ENV;

    let mut sa = SECURITY_ATTRIBUTES {
        nLength: std::mem::size_of::<SECURITY_ATTRIBUTES>() as u32,
        lpSecurityDescriptor: ptr::null_mut(),
        bInheritHandle: 1,
    };
    let mut h_read: HANDLE = ptr::null_mut();
    let mut h_write: HANDLE = ptr::null_mut();
    if unsafe { CreatePipe(&mut h_read, &mut h_write, &mut sa, 0) } == 0 {
        return Err(std::io::Error::last_os_error()).context("CreatePipe failed");
    }
    if unsafe { SetHandleInformation(h_write, HANDLE_FLAG_INHERIT, 0) } == 0 {
        let err = std::io::Error::last_os_error();
        unsafe {
            CloseHandle(h_read);
            CloseHandle(h_write);
        }
        return Err(err).context("SetHandleInformation failed");
    }

    // Build sorted UTF-16 environment block including RO3_LAUNCH_PIPE_HANDLE.
    let mut env_map: BTreeMap<String, (String, String)> = BTreeMap::new();
    for (k, v) in env::vars() {
        env_map.insert(k.to_ascii_uppercase(), (k, v));
    }
    for (k, v) in extra_env {
        env_map.insert(k.to_ascii_uppercase(), ((*k).to_string(), v.clone()));
    }
    env_map.insert(
        LAUNCH_PROOF_ENV.to_ascii_uppercase(),
        (LAUNCH_PROOF_ENV.to_string(), (h_read as usize).to_string()),
    );
    let mut env_block: Vec<u16> = Vec::new();
    for (_, (k, v)) in env_map {
        env_block.extend(OsStr::new(&format!("{k}={v}")).encode_wide());
        env_block.push(0);
    }
    env_block.push(0);

    let quote_arg = |s: &str| -> String {
        if s.is_empty() || s.contains([' ', '\t', '"']) {
            let escaped = s.replace('"', "\\\"");
            format!("\"{escaped}\"")
        } else {
            s.to_string()
        }
    };
    let mut cmd_str = quote_arg(&app_binary.to_string_lossy());
    for a in game_args {
        cmd_str.push(' ');
        cmd_str.push_str(&quote_arg(a));
    }
    let mut cmd_wide: Vec<u16> = OsStr::new(&cmd_str).encode_wide().collect();
    cmd_wide.push(0);
    let app_wide: Vec<u16> = app_binary
        .as_os_str()
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();

    let mut si: STARTUPINFOW = unsafe { std::mem::zeroed() };
    si.cb = std::mem::size_of::<STARTUPINFOW>() as u32;
    let mut pi: PROCESS_INFORMATION = unsafe { std::mem::zeroed() };

    let ok = unsafe {
        CreateProcessW(
            app_wide.as_ptr(),
            cmd_wide.as_mut_ptr(),
            ptr::null(),
            ptr::null(),
            1, // bInheritHandles = TRUE (only h_read is inheritable)
            CREATE_UNICODE_ENVIRONMENT,
            env_block.as_ptr() as *const _,
            ptr::null(),
            &si,
            &mut pi,
        )
    };
    unsafe {
        CloseHandle(h_read);
    }
    if ok == 0 {
        let err = std::io::Error::last_os_error();
        unsafe {
            CloseHandle(h_write);
        }
        return Err(err).with_context(|| format!("CreateProcessW failed for {}", app_binary.display()));
    }

    let pid = pi.dwProcessId;
    let proof = format_launch_proof(pid, unix_now(), LAUNCH_PROOF_TTL_SECS, &random_hex64())?;
    let bytes = proof.as_bytes();
    let mut written: u32 = 0;
    let wr_ok = unsafe {
        WriteFile(
            h_write,
            bytes.as_ptr(),
            bytes.len() as u32,
            &mut written,
            ptr::null_mut(),
        )
    };
    unsafe {
        CloseHandle(h_write);
    }
    if wr_ok == 0 || written as usize != bytes.len() {
        let err = std::io::Error::last_os_error();
        unsafe {
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
        }
        return Err(err).context("WriteFile launch proof failed");
    }

    eprintln!("[ro3-launcher] pid={pid} proof sent");
    unsafe {
        WaitForSingleObject(pi.hProcess, INFINITE);
    }
    let mut code: u32 = 1;
    unsafe {
        GetExitCodeProcess(pi.hProcess, &mut code);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
    }
    eprintln!("[ro3-launcher] exit code={code}");
    Ok(LaunchResult {
        pid,
        exit_code: code as i32,
    })
}
