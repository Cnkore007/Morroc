use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::{Component, Path, PathBuf};
use std::time::Duration;

use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use url::Url;

use crate::protocol::http_client;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PatchManifest {
    #[serde(default = "default_schema_version")]
    pub schema_version: u32,
    pub version: String,
    #[serde(default)]
    pub notes: Option<String>,
    pub files: Vec<PatchFileEntry>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PatchFileEntry {
    pub path: String,
    pub size: u64,
    pub sha256: String,
    #[serde(default)]
    pub url: Option<String>,
    #[serde(default)]
    pub platform: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdateReport {
    pub manifest_version: String,
    pub platform: String,
    pub dest_dir: String,
    pub dry_run: bool,
    pub skipped: usize,
    pub updated: Vec<String>,
    pub would_update: Vec<String>,
    pub bytes_downloaded: u64,
}

fn default_schema_version() -> u32 {
    1
}

pub fn current_platform() -> &'static str {
    if cfg!(target_os = "windows") {
        "windows"
    } else if cfg!(target_os = "macos") {
        "macos"
    } else {
        "linux"
    }
}

pub fn validate_relative_path(raw: &str) -> Result<PathBuf> {
    if raw.is_empty() || raw.contains('\0') || raw.contains('\\') {
        bail!("unsafe manifest path: {raw:?}");
    }
    if raw.starts_with('/') || raw.len() >= 2 && raw.as_bytes()[1] == b':' {
        bail!("absolute or drive-prefixed path rejected: {raw:?}");
    }
    let p = Path::new(raw);
    let mut clean = PathBuf::new();
    for comp in p.components() {
        match comp {
            Component::Normal(seg) => clean.push(seg),
            Component::CurDir => {}
            Component::ParentDir | Component::RootDir | Component::Prefix(_) => {
                bail!("path traversal rejected: {raw:?}");
            }
        }
    }
    if clean.as_os_str().is_empty() {
        bail!("empty manifest path rejected");
    }
    Ok(clean)
}

pub fn sha256_file(path: &Path) -> Result<(u64, String)> {
    let mut f = File::open(path).with_context(|| format!("open {}", path.display()))?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 64 * 1024];
    let mut total = 0u64;
    loop {
        let n = f.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
        total += n as u64;
    }
    Ok((total, hex::encode(hasher.finalize())))
}

fn fetch_bytes(manifest_ref: &str, entry_url: Option<&str>, rel_path: &str, timeout: Duration) -> Result<Vec<u8>> {
    let resolved = if let Some(u) = entry_url {
        resolve_ref(manifest_ref, u)?
    } else {
        resolve_ref(manifest_ref, rel_path)?
    };
    if resolved.starts_with("http://") || resolved.starts_with("https://") {
        let client = http_client(timeout)?;
        let resp = client
            .get(&resolved)
            .send()
            .with_context(|| format!("GET {resolved} failed"))?;
        if !resp.status().is_success() {
            bail!("GET {resolved} returned HTTP {}", resp.status());
        }
        return Ok(resp.bytes()?.to_vec());
    }
    let path = if let Some(rest) = resolved.strip_prefix("file://") {
        Url::parse(&resolved)
            .ok()
            .and_then(|u| u.to_file_path().ok())
            .unwrap_or_else(|| PathBuf::from(rest))
    } else {
        PathBuf::from(&resolved)
    };
    fs::read(&path).with_context(|| format!("failed to read patch file {}", path.display()))
}

fn resolve_ref(base: &str, target: &str) -> Result<String> {
    if target.starts_with("http://")
        || target.starts_with("https://")
        || target.starts_with("file://")
    {
        return Ok(target.to_string());
    }
    if base.starts_with("http://") || base.starts_with("https://") || base.starts_with("file://") {
        let base_url = Url::parse(base).with_context(|| format!("invalid manifest URL {base}"))?;
        let joined = base_url
            .join(target)
            .with_context(|| format!("failed joining {target} onto {base}"))?;
        return Ok(joined.to_string());
    }
    let base_dir = Path::new(base)
        .parent()
        .unwrap_or_else(|| Path::new("."));
    Ok(base_dir.join(target).to_string_lossy().to_string())
}

pub fn load_manifest(manifest_ref: &str, timeout: Duration) -> Result<PatchManifest> {
    let raw = if manifest_ref.starts_with("http://") || manifest_ref.starts_with("https://") {
        let client = http_client(timeout)?;
        let resp = client
            .get(manifest_ref)
            .send()
            .with_context(|| format!("GET {manifest_ref} failed"))?;
        if !resp.status().is_success() {
            bail!("GET {manifest_ref} returned HTTP {}", resp.status());
        }
        resp.text()?
    } else if manifest_ref.starts_with("file://") {
        let url = Url::parse(manifest_ref)?;
        let path = url
            .to_file_path()
            .map_err(|_| anyhow::anyhow!("invalid file URL {manifest_ref}"))?;
        fs::read_to_string(&path)
            .with_context(|| format!("failed reading manifest {}", path.display()))?
    } else {
        fs::read_to_string(manifest_ref)
            .with_context(|| format!("failed reading manifest {manifest_ref}"))?
    };
    let manifest: PatchManifest =
        serde_json::from_str(&raw).context("failed parsing patch manifest JSON")?;
    if manifest.schema_version != 1 {
        bail!("unsupported manifest schema_version {}", manifest.schema_version);
    }
    Ok(manifest)
}

pub fn apply_update(
    manifest_ref: &str,
    dest_dir: &Path,
    platform_filter: Option<&str>,
    dry_run: bool,
    timeout: Duration,
) -> Result<UpdateReport> {
    let manifest = load_manifest(manifest_ref, timeout)?;
    let plat = platform_filter.unwrap_or_else(|| current_platform());
    let mut skipped = 0usize;
    let mut updated = Vec::new();
    let mut would_update = Vec::new();
    let mut bytes_downloaded = 0u64;

    if !dry_run {
        fs::create_dir_all(dest_dir)
            .with_context(|| format!("failed creating dest dir {}", dest_dir.display()))?;
    }

    for entry in &manifest.files {
        if let Some(ep) = entry.platform.as_deref() {
            if !ep.eq_ignore_ascii_case("all") && !ep.eq_ignore_ascii_case(plat) {
                continue;
            }
        }
        let rel = validate_relative_path(&entry.path)?;
        let target = dest_dir.join(&rel);
        if target.is_file() {
            if let Ok((sz, sha)) = sha256_file(&target) {
                if sz == entry.size && sha.eq_ignore_ascii_case(&entry.sha256) {
                    skipped += 1;
                    continue;
                }
            }
        }
        if dry_run {
            would_update.push(entry.path.clone());
            continue;
        }

        let data = fetch_bytes(manifest_ref, entry.url.as_deref(), &entry.path, timeout)?;
        if data.len() as u64 != entry.size {
            bail!(
                "size mismatch for {}: expected {} bytes, got {}",
                entry.path,
                entry.size,
                data.len()
            );
        }
        let mut hasher = Sha256::new();
        hasher.update(&data);
        let actual_sha = hex::encode(hasher.finalize());
        if !actual_sha.eq_ignore_ascii_case(&entry.sha256) {
            bail!(
                "sha256 mismatch for {}: expected {}, got {}",
                entry.path,
                entry.sha256,
                actual_sha
            );
        }

        if let Some(parent) = target.parent() {
            fs::create_dir_all(parent)?;
        }
        let tmp_name = format!(
            ".{}.ro3tmp",
            target
                .file_name()
                .map(|n| n.to_string_lossy().to_string())
                .unwrap_or_else(|| "patch".to_string())
        );
        let tmp_path = target.with_file_name(tmp_name);
        {
            let mut out = File::create(&tmp_path)?;
            out.write_all(&data)?;
            out.sync_all()?;
        }
        fs::rename(&tmp_path, &target)
            .with_context(|| format!("failed moving {} -> {}", tmp_path.display(), target.display()))?;
        bytes_downloaded += data.len() as u64;
        updated.push(entry.path.clone());
    }

    Ok(UpdateReport {
        manifest_version: manifest.version,
        platform: plat.to_string(),
        dest_dir: dest_dir.to_string_lossy().to_string(),
        dry_run,
        skipped,
        updated,
        would_update,
        bytes_downloaded,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn rejects_traversal_paths() {
        assert!(validate_relative_path("../evil.dll").is_err());
        assert!(validate_relative_path("/etc/passwd").is_err());
        assert!(validate_relative_path("C:/Windows/cmd.exe").is_err());
        assert!(validate_relative_path("a\\b\\c.dll").is_err());
        assert_eq!(
            validate_relative_path("ro3_Data/Managed/Assembly-CSharp.dll").unwrap(),
            PathBuf::from("ro3_Data/Managed/Assembly-CSharp.dll")
        );
    }

    #[test]
    fn differential_update_skips_matching_and_rejects_bad_hash() {
        let src = tempdir().unwrap();
        let dst = tempdir().unwrap();
        let f1_bytes = b"hello world v1";
        let f2_bytes = b"changed payload v2";
        fs::write(src.path().join("a.txt"), f1_bytes).unwrap();
        fs::write(src.path().join("b.txt"), f2_bytes).unwrap();
        fs::write(dst.path().join("a.txt"), f1_bytes).unwrap();

        let h1 = hex::encode(Sha256::digest(f1_bytes));
        let h2 = hex::encode(Sha256::digest(f2_bytes));
        let manifest = serde_json::json!({
            "schema_version": 1,
            "version": "test-1",
            "files": [
                { "path": "a.txt", "size": f1_bytes.len(), "sha256": h1, "platform": "all" },
                { "path": "b.txt", "size": f2_bytes.len(), "sha256": h2, "platform": "all" },
                { "path": "win_only.dll", "size": 1, "sha256": "00", "platform": "windows" }
            ]
        });
        let mpath = src.path().join("manifest.json");
        fs::write(&mpath, serde_json::to_vec(&manifest).unwrap()).unwrap();

        let rep = apply_update(
            mpath.to_str().unwrap(),
            dst.path(),
            Some("macos"),
            false,
            Duration::from_secs(5),
        )
        .unwrap();
        assert_eq!(rep.skipped, 1);
        assert_eq!(rep.updated, vec!["b.txt"]);
        assert_eq!(fs::read(dst.path().join("b.txt")).unwrap(), f2_bytes);

        let bad_manifest = serde_json::json!({
            "schema_version": 1,
            "version": "bad",
            "files": [{ "path": "b.txt", "size": f2_bytes.len(), "sha256": "deadbeef" }]
        });
        let bad_path = src.path().join("bad.json");
        fs::write(&bad_path, serde_json::to_vec(&bad_manifest).unwrap()).unwrap();
        assert!(apply_update(
            bad_path.to_str().unwrap(),
            dst.path(),
            Some("macos"),
            false,
            Duration::from_secs(5)
        )
        .is_err());
    }
}
