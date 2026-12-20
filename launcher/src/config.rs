use std::env;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct ClientConfig {
    #[serde(default)]
    pub server: ServerConfig,
    #[serde(default)]
    pub servers: Vec<ServerProfile>,
    #[serde(default)]
    pub paths: PathsConfig,
    #[serde(default)]
    pub app: AppConfig,
    #[serde(default)]
    pub update: UpdateConfig,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ServerConfig {
    #[serde(default = "default_server_url")]
    pub url: String,
    #[serde(default = "default_big_area")]
    pub big_area: u32,
    #[serde(default)]
    pub pinned_gate_key_sha256: Option<String>,
}

impl Default for ServerConfig {
    fn default() -> Self {
        Self {
            url: default_server_url(),
            big_area: default_big_area(),
            pinned_gate_key_sha256: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ServerProfile {
    pub name: String,
    pub url: String,
    #[serde(default = "default_big_area")]
    pub big_area: u32,
    #[serde(default)]
    pub description: Option<String>,
    #[serde(default)]
    pub pinned_gate_key_sha256: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct PathsConfig {
    #[serde(default)]
    pub official_client_dir: Option<String>,
    #[serde(default)]
    pub official_data_dir: Option<String>,
    #[serde(default)]
    pub unity_path: Option<String>,
    #[serde(default)]
    pub unity_project_dir: Option<String>,
    #[serde(default)]
    pub app_path: Option<String>,
    #[serde(default)]
    pub windows_app_path: Option<String>,
    #[serde(default)]
    pub overlay_dir: Option<String>,
    #[serde(default)]
    pub native_build_dir: Option<String>,
    #[serde(default)]
    pub dotnet_root: Option<String>,
    #[serde(default)]
    pub log_dir: Option<String>,
    #[serde(default)]
    pub dll_backup_dir: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AppConfig {
    #[serde(default = "default_product_name")]
    pub product_name: String,
    #[serde(default = "default_bundle_id")]
    pub bundle_id: String,
    #[serde(default = "default_width")]
    pub window_width: u32,
    #[serde(default = "default_height")]
    pub window_height: u32,
    #[serde(default)]
    pub fullscreen: bool,
    #[serde(default = "default_language")]
    pub language: String,
    #[serde(default = "default_smoke_wait")]
    pub smoke_wait_seconds: u64,
}

impl Default for AppConfig {
    fn default() -> Self {
        Self {
            product_name: default_product_name(),
            bundle_id: default_bundle_id(),
            window_width: default_width(),
            window_height: default_height(),
            fullscreen: false,
            language: default_language(),
            smoke_wait_seconds: default_smoke_wait(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct UpdateConfig {
    #[serde(default)]
    pub manifest_url: Option<String>,
    #[serde(default)]
    pub patch_dest_dir: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ResolvedServer {
    pub name: String,
    pub url: String,
    pub big_area: u32,
    pub pinned_gate_key_sha256: Option<String>,
}

fn default_server_url() -> String {
    "http://127.0.0.1:5380".to_string()
}

fn default_big_area() -> u32 {
    168
}

fn default_product_name() -> String {
    "Morroc".to_string()
}

fn default_bundle_id() -> String {
    "com.morroc.client".to_string()
}

fn default_width() -> u32 {
    1280
}

fn default_height() -> u32 {
    720
}

fn default_language() -> String {
    "zh-CN".to_string()
}

fn default_smoke_wait() -> u64 {
    55
}

impl ClientConfig {
    pub fn load(path: Option<&Path>) -> Result<(Self, Option<PathBuf>)> {
        let candidate = match path {
            Some(p) => Some(p.to_path_buf()),
            None => find_default_config(),
        };
        match candidate {
            Some(p) => {
                let text = fs::read_to_string(&p)
                    .with_context(|| format!("failed to read config {}", p.display()))?;
                let cfg: Self = toml::from_str(&text)
                    .with_context(|| format!("failed to parse TOML config {}", p.display()))?;
                Ok((cfg, Some(p)))
            }
            None => Ok((Self::default(), None)),
        }
    }

    pub fn resolve_server(
        &self,
        profile_or_url: Option<&str>,
        big_area_override: Option<u32>,
    ) -> ResolvedServer {
        if let Some(env_url) = env::var("RO3_SERVER_URL").ok().filter(|s| !s.is_empty()) {
            if profile_or_url.is_none() {
                return ResolvedServer {
                    name: "env".to_string(),
                    url: normalize_url(&env_url),
                    big_area: big_area_override.unwrap_or(self.server.big_area),
                    pinned_gate_key_sha256: self.server.pinned_gate_key_sha256.clone(),
                };
            }
        }

        if let Some(sel) = profile_or_url {
            if let Some(prof) = self.servers.iter().find(|s| s.name == sel) {
                return ResolvedServer {
                    name: prof.name.clone(),
                    url: normalize_url(&prof.url),
                    big_area: big_area_override.unwrap_or(prof.big_area),
                    pinned_gate_key_sha256: prof
                        .pinned_gate_key_sha256
                        .clone()
                        .or_else(|| self.server.pinned_gate_key_sha256.clone()),
                };
            }
            if sel.starts_with("http://") || sel.starts_with("https://") {
                return ResolvedServer {
                    name: "custom".to_string(),
                    url: normalize_url(sel),
                    big_area: big_area_override.unwrap_or(self.server.big_area),
                    pinned_gate_key_sha256: None,
                };
            }
        }

        ResolvedServer {
            name: "default".to_string(),
            url: normalize_url(&self.server.url),
            big_area: big_area_override.unwrap_or(self.server.big_area),
            pinned_gate_key_sha256: self.server.pinned_gate_key_sha256.clone(),
        }
    }

    pub fn list_servers(&self) -> Vec<ResolvedServer> {
        let mut out = Vec::new();
        if self.servers.is_empty() {
            out.push(self.resolve_server(None, None));
        } else {
            for s in &self.servers {
                out.push(ResolvedServer {
                    name: s.name.clone(),
                    url: normalize_url(&s.url),
                    big_area: s.big_area,
                    pinned_gate_key_sha256: s
                        .pinned_gate_key_sha256
                        .clone()
                        .or_else(|| self.server.pinned_gate_key_sha256.clone()),
                });
            }
        }
        out
    }

    pub fn sanitized_summary(&self) -> serde_json::Value {
        serde_json::json!({
            "server": {
                "url": normalize_url(&self.server.url),
                "big_area": self.server.big_area,
                "has_pinned_gate_key": self.server.pinned_gate_key_sha256.is_some(),
            },
            "servers_count": self.servers.len(),
            "app": {
                "product_name": self.app.product_name,
                "bundle_id": self.app.bundle_id,
                "window_width": self.app.window_width,
                "window_height": self.app.window_height,
                "fullscreen": self.app.fullscreen,
                "language": self.app.language,
            },
            "update": {
                "has_manifest_url": self.update.manifest_url.is_some(),
            }
        })
    }

    pub fn resolve_app_binary(&self, override_path: Option<&Path>) -> Result<PathBuf> {
        if let Some(p) = override_path {
            return Ok(expand_path(p));
        }
        if let Ok(env_p) = env::var("RO3_APP_PATH") {
            if !env_p.is_empty() {
                return Ok(expand_path(Path::new(&env_p)));
            }
        }
        #[cfg(target_os = "windows")]
        {
            if let Some(p) = &self.paths.windows_app_path {
                return Ok(expand_path(Path::new(p)));
            }
            if let Some(dir) = &self.paths.official_client_dir {
                return Ok(expand_path(Path::new(dir)).join("ro3.exe"));
            }
        }
        #[cfg(not(target_os = "windows"))]
        {
            if let Some(p) = &self.paths.app_path {
                let expanded = expand_path(Path::new(p));
                if expanded.extension().and_then(|e| e.to_str()) == Some("app") {
                    return Ok(expanded.join("Contents/MacOS").join(&self.app.product_name));
                }
                return Ok(expanded);
            }
        }
        bail!("missing client executable path (--app, RO3_APP_PATH, or [paths].app_path / windows_app_path)");
    }

    pub fn resolve_log_dir(&self, override_dir: Option<&Path>, log_file: Option<&Path>) -> PathBuf {
        if let Some(d) = override_dir {
            return expand_path(d);
        }
        if let Ok(env_d) = env::var("RO3_LOG_DIR") {
            if !env_d.is_empty() {
                return expand_path(Path::new(&env_d));
            }
        }
        if let Some(lf) = log_file {
            if let Some(parent) = lf.parent() {
                if !parent.as_os_str().is_empty() {
                    return expand_path(parent);
                }
            }
        }
        if let Some(d) = &self.paths.log_dir {
            return expand_path(Path::new(d));
        }
        default_user_log_dir()
    }
}

pub fn normalize_url(raw: &str) -> String {
    raw.trim().trim_end_matches('/').to_string()
}

pub fn map_language_setting(code: &str) -> Result<(&'static str, &'static str)> {
    match code.trim().to_ascii_lowercase().as_str() {
        "zh-cn" | "zh_cn" | "cn" | "chinesesimplified" => Ok(("zh-CN", "chinesesimplified")),
        "zh-tw" | "zh_tw" | "tw" | "hk" | "chinesetraditional" => {
            Ok(("zh-TW", "chinesetraditional"))
        }
        "en" | "en-us" | "english" => Ok(("en", "english")),
        other => bail!("unsupported language '{other}' (expected zh-CN, zh-TW, or en)"),
    }
}

pub fn expand_path(path: &Path) -> PathBuf {
    let raw = path.to_string_lossy();
    if let Some(rest) = raw.strip_prefix("~/") {
        if let Some(home) = env::var_os("HOME").or_else(|| env::var_os("USERPROFILE")) {
            return PathBuf::from(home).join(rest);
        }
    }
    PathBuf::from(raw.as_ref())
}

pub fn default_user_log_dir() -> PathBuf {
    #[cfg(target_os = "macos")]
    {
        if let Some(home) = env::var_os("HOME") {
            return PathBuf::from(home).join("Library/Logs/MorrocClient");
        }
    }
    #[cfg(target_os = "windows")]
    {
        if let Some(local) = env::var_os("LOCALAPPDATA") {
            return PathBuf::from(local).join("MorrocClient/Logs");
        }
    }
    env::current_dir()
        .unwrap_or_else(|_| PathBuf::from("."))
        .join("logs")
}

fn find_default_config() -> Option<PathBuf> {
    let candidates = ["launcher.toml", "client.toml"];
    for name in candidates {
        let p = PathBuf::from(name);
        if p.is_file() {
            return Some(p);
        }
    }
    if let Ok(exe) = env::current_exe() {
        if let Some(dir) = exe.parent() {
            for name in candidates {
                let p = dir.join(name);
                if p.is_file() {
                    return Some(p);
                }
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_legacy_client_toml_without_launcher_sections() {
        let raw = r#"
[server]
url = "http://127.0.0.1:5380"
big_area = 168

[paths]
app_path = "/tmp/Morroc.app"
log_dir = "/tmp/logs"

[app]
product_name = "Morroc"
bundle_id = "com.morroc.client"
window_width = 1280
window_height = 720
"#;
        let cfg: ClientConfig = toml::from_str(raw).unwrap();
        assert_eq!(cfg.server.url, "http://127.0.0.1:5380");
        assert_eq!(cfg.server.big_area, 168);
        assert_eq!(cfg.app.language, "zh-CN");
        assert!(!cfg.app.fullscreen);
        assert_eq!(cfg.list_servers().len(), 1);
    }

    #[test]
    fn maps_languages_correctly() {
        assert_eq!(
            map_language_setting("zh-CN").unwrap(),
            ("zh-CN", "chinesesimplified")
        );
        assert_eq!(
            map_language_setting("zh_TW").unwrap(),
            ("zh-TW", "chinesetraditional")
        );
        assert_eq!(map_language_setting("en").unwrap(), ("en", "english"));
        assert!(map_language_setting("fr").is_err());
    }
}
