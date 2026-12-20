use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use flate2::write::GzEncoder;
use flate2::Compression;
use serde::Serialize;

use crate::config::ClientConfig;

#[derive(Debug, Clone, Serialize)]
pub struct DiagBundleReport {
    pub archive_path: String,
    pub files_included: Vec<String>,
    pub archive_bytes: u64,
}

fn should_collect(name: &str) -> bool {
    let lower = name.to_ascii_lowercase();
    lower.ends_with(".log")
        || lower.ends_with(".dmp")
        || lower.ends_with(".crash")
        || lower.ends_with(".ips")
        || lower.ends_with("-report.json")
        || lower.starts_with("shot") && lower.ends_with(".png")
        || lower.starts_with("p1-shot") && lower.ends_with(".png")
}

fn write_tar_entry<W: Write>(out: &mut W, name: &str, data: &[u8], mtime: u64) -> Result<()> {
    let clean = name.replace('\\', "/");
    let mut header = [0u8; 512];

    let bytes = clean.as_bytes();
    if bytes.len() <= 100 {
        header[..bytes.len()].copy_from_slice(bytes);
    } else if let Some(split) = clean[..bytes.len().min(255)].rfind('/') {
        let prefix = &bytes[..split];
        let rest = &bytes[split + 1..];
        let rlen = rest.len().min(100);
        let plen = prefix.len().min(155);
        header[..rlen].copy_from_slice(&rest[..rlen]);
        header[345..345 + plen].copy_from_slice(&prefix[..plen]);
    } else {
        let trunc = &bytes[bytes.len() - 100..];
        header[..100].copy_from_slice(trunc);
    }

    let write_octal = |buf: &mut [u8], val: u64| {
        let width = buf.len();
        let s = format!("{val:0width$o}", width = width - 1);
        let sb = s.as_bytes();
        let start = (width - 1).saturating_sub(sb.len());
        buf[start..start + sb.len().min(width - 1)].copy_from_slice(&sb[..sb.len().min(width - 1)]);
        buf[width - 1] = 0;
    };

    write_octal(&mut header[100..108], 0o644);
    write_octal(&mut header[108..116], 0);
    write_octal(&mut header[116..124], 0);
    write_octal(&mut header[124..136], data.len() as u64);
    write_octal(&mut header[136..148], mtime);
    header[148..156].fill(b' ');
    header[156] = b'0';
    header[257..263].copy_from_slice(b"ustar\0");
    header[263..265].copy_from_slice(b"00");

    let chksum: u32 = header.iter().map(|&b| b as u32).sum();
    let chk_str = format!("{chksum:06o}\0 ");
    header[148..156].copy_from_slice(chk_str.as_bytes());

    out.write_all(&header)?;
    out.write_all(data)?;
    let rem = data.len() % 512;
    if rem != 0 {
        let pad = [0u8; 512];
        out.write_all(&pad[..512 - rem])?;
    }
    Ok(())
}

pub fn collect_diag_bundle(
    cfg: &ClientConfig,
    log_dir: &Path,
    out_path: Option<&Path>,
    max_file_bytes: u64,
) -> Result<DiagBundleReport> {
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    let archive_path: PathBuf = match out_path {
        Some(p) => p.to_path_buf(),
        None => log_dir.join(format!("ro3-diag-{now}.tar.gz")),
    };
    if let Some(parent) = archive_path.parent() {
        if !parent.as_os_str().is_empty() {
            fs::create_dir_all(parent)?;
        }
    }

    let file = File::create(&archive_path)
        .with_context(|| format!("failed to create archive {}", archive_path.display()))?;
    let mut enc = GzEncoder::new(file, Compression::default());
    let mut included = Vec::new();

    let sysinfo = serde_json::json!({
        "timestamp_unix": now,
        "os": std::env::consts::OS,
        "arch": std::env::consts::ARCH,
        "launcher_version": env!("CARGO_PKG_VERSION"),
        "log_dir": log_dir.to_string_lossy(),
        "config": cfg.sanitized_summary(),
    });
    let sys_bytes = serde_json::to_vec_pretty(&sysinfo)?;
    write_tar_entry(&mut enc, "system-info.json", &sys_bytes, now)?;
    included.push("system-info.json".to_string());

    if log_dir.is_dir() {
        let mut entries: Vec<_> = fs::read_dir(log_dir)?.filter_map(|e| e.ok()).collect();
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let name = entry.file_name().to_string_lossy().to_string();
            if !should_collect(&name) {
                continue;
            }
            let meta = entry.metadata()?;
            if meta.len() > max_file_bytes {
                // Include trailing slice for oversized logs so diagnostics remain bounded.
                let data = fs::read(&path)?;
                let start = data.len().saturating_sub(max_file_bytes as usize);
                let arc_name = format!("logs/{name}.tail");
                write_tar_entry(&mut enc, &arc_name, &data[start..], now)?;
                included.push(arc_name);
            } else {
                let data = fs::read(&path)?;
                let arc_name = format!("logs/{name}");
                write_tar_entry(&mut enc, &arc_name, &data, now)?;
                included.push(arc_name);
            }
        }
    }

    #[cfg(target_os = "macos")]
    if let Some(home) = std::env::var_os("HOME") {
        let crash_dir = PathBuf::from(home).join("Library/Logs/DiagnosticReports");
        if crash_dir.is_dir() {
            for entry in fs::read_dir(crash_dir).into_iter().flatten().flatten() {
                let name = entry.file_name().to_string_lossy().to_string();
                let lower = name.to_ascii_lowercase();
                if (lower.contains("ro3") || lower.contains("ragnarok"))
                    && (lower.ends_with(".ips") || lower.ends_with(".crash"))
                {
                    let path = entry.path();
                    if let Ok(data) = fs::read(&path) {
                        let arc_name = format!("crashes/{name}");
                        write_tar_entry(&mut enc, &arc_name, &data, now)?;
                        included.push(arc_name);
                    }
                }
            }
        }
    }

    // Two zero-filled 512-byte EOF blocks required by tar format.
    let eof = [0u8; 1024];
    enc.write_all(&eof)?;
    let _inner = enc.finish()?;
    let archive_bytes = fs::metadata(&archive_path)?.len();

    Ok(DiagBundleReport {
        archive_path: archive_path.to_string_lossy().to_string(),
        files_included: included,
        archive_bytes,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn writes_valid_tar_gz_bundle() {
        let logs = tempdir().unwrap();
        let out = tempdir().unwrap();
        fs::write(logs.path().join("player.log"), b"hello log\n").unwrap();
        fs::write(logs.path().join("p1-verify-report.json"), b"{\"passed\":true}\n").unwrap();
        fs::write(logs.path().join("ignore.bin"), b"nope").unwrap();

        let archive = out.path().join("bundle.tar.gz");
        let rep = collect_diag_bundle(&ClientConfig::default(), logs.path(), Some(&archive), 1024 * 1024).unwrap();
        assert!(rep.archive_bytes > 0);
        assert!(rep.files_included.contains(&"system-info.json".to_string()));
        assert!(rep.files_included.contains(&"logs/player.log".to_string()));
        assert!(!rep.files_included.iter().any(|n| n.contains("ignore.bin")));

        #[cfg(unix)]
        {
            let status = std::process::Command::new("tar")
                .args(["-tzf", archive.to_str().unwrap()])
                .output()
                .unwrap();
            assert!(status.status.success());
            let listing = String::from_utf8_lossy(&status.stdout);
            assert!(listing.contains("system-info.json"));
            assert!(listing.contains("logs/player.log"));
        }
    }
}
