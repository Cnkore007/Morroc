use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Duration;

use anyhow::Result;
use clap::{Parser, Subcommand};

use ro3_launcher::config::{expand_path, ClientConfig};
use ro3_launcher::diag::collect_diag_bundle;
use ro3_launcher::launch::{run_launch, LaunchOptions};
use ro3_launcher::protocol::{check_server, fetch_gate_key, http_client, verify_key_pin};
use ro3_launcher::update::apply_update;

#[derive(Parser)]
#[command(name = "ro3-launcher", version, about = "Unified cross-platform launcher for Morroc / Prontera clients")]
struct Cli {
    /// Path to launcher.toml or client.toml (auto-discovers ./launcher.toml then ./client.toml)
    #[arg(long, global = true)]
    config: Option<PathBuf>,

    /// Emit machine-readable JSON output
    #[arg(long, global = true)]
    json: bool,

    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand)]
enum Commands {
    /// Probe HTTP status, server list, TCP gates, and RSA gate key fingerprint
    Status {
        /// Server profile name or explicit URL override
        #[arg(long)]
        server: Option<String>,
        #[arg(long)]
        big_area: Option<u32>,
        #[arg(long, default_value_t = 8)]
        timeout_secs: u64,
    },
    /// List configured server profiles (and optionally probe reachability)
    Servers {
        #[arg(long)]
        probe: bool,
        #[arg(long, default_value_t = 5)]
        timeout_secs: u64,
    },
    /// Fetch and verify the server's PKCS#1 RSA gate public key
    VerifyKey {
        #[arg(long)]
        server: Option<String>,
        #[arg(long)]
        expect_sha256: Option<String>,
        #[arg(long, default_value_t = 8)]
        timeout_secs: u64,
    },
    /// Apply differential file updates from a JSON manifest (http/https/file)
    Update {
        #[arg(long)]
        manifest: Option<String>,
        #[arg(long)]
        dest: Option<PathBuf>,
        #[arg(long)]
        platform: Option<String>,
        #[arg(long)]
        dry_run: bool,
        #[arg(long, default_value_t = 30)]
        timeout_secs: u64,
    },
    /// Bundle logs, reports, screenshots, crash reports, and sanitized config into .tar.gz
    CollectLogs {
        #[arg(long)]
        log_dir: Option<PathBuf>,
        #[arg(long)]
        out: Option<PathBuf>,
        #[arg(long, default_value_t = 25 * 1024 * 1024)]
        max_file_bytes: u64,
    },
    /// Launch the game client with RecoveryLaunchGate anonymous pipe proof
    Launch {
        #[arg(long)]
        app: Option<PathBuf>,
        #[arg(long)]
        server: Option<String>,
        #[arg(long)]
        big_area: Option<u32>,
        #[arg(long)]
        log: Option<PathBuf>,
        #[arg(long)]
        log_dir: Option<PathBuf>,
        #[arg(long)]
        width: Option<u32>,
        #[arg(long)]
        height: Option<u32>,
        #[arg(long)]
        fullscreen: Option<u8>,
        #[arg(long)]
        lang: Option<String>,
        #[arg(long)]
        skip_preflight: bool,
        #[arg(long, default_value_t = 8)]
        timeout_secs: u64,
    },
}

fn main() -> ExitCode {
    match run() {
        Ok(code) => ExitCode::from(code as u8),
        Err(err) => {
            eprintln!("[ro3-launcher] ERROR: {err:#}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<i32> {
    let cli = Cli::parse();
    let (cfg, _cfg_path) = ClientConfig::load(cli.config.as_deref())?;

    match cli.command {
        Commands::Status {
            server,
            big_area,
            timeout_secs,
        } => {
            let srv = cfg.resolve_server(server.as_deref(), big_area);
            let report = check_server(
                &srv.url,
                srv.big_area,
                srv.pinned_gate_key_sha256.as_deref(),
                Duration::from_secs(timeout_secs),
            )?;
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&report)?);
            } else {
                println!("server: {} (big_area={})", report.server_url, report.big_area);
                println!("online: {}", report.online.map(|n| n.to_string()).unwrap_or_else(|| "?".into()));
                for g in &report.gates {
                    println!(
                        "gate:   {} -> {}",
                        g.address,
                        if g.reachable { "OK" } else { "UNREACHABLE" }
                    );
                }
                println!("key:    sha256={}", report.gate_key_sha256);
                if let Some(ok) = report.gate_key_pin_ok {
                    println!("pin:    {}", if ok { "MATCH" } else { "MISMATCH" });
                }
                println!("status: {}", if report.ok { "OK" } else { "FAILED" });
            }
            Ok(if report.ok { 0 } else { 1 })
        }
        Commands::Servers { probe, timeout_secs } => {
            let list = cfg.list_servers();
            if cli.json {
                let mut rows = Vec::new();
                for s in list {
                    let check = if probe {
                        check_server(
                            &s.url,
                            s.big_area,
                            s.pinned_gate_key_sha256.as_deref(),
                            Duration::from_secs(timeout_secs),
                        )
                        .ok()
                    } else {
                        None
                    };
                    rows.push(serde_json::json!({
                        "name": s.name,
                        "url": s.url,
                        "big_area": s.big_area,
                        "has_pin": s.pinned_gate_key_sha256.is_some(),
                        "check": check,
                    }));
                }
                println!("{}", serde_json::to_string_pretty(&rows)?);
            } else {
                for s in list {
                    let status = if probe {
                        match check_server(
                            &s.url,
                            s.big_area,
                            s.pinned_gate_key_sha256.as_deref(),
                            Duration::from_secs(timeout_secs),
                        ) {
                            Ok(r) if r.ok => format!(" [OK online={}]", r.online.unwrap_or(0)),
                            Ok(_) => " [DEGRADED]".to_string(),
                            Err(e) => format!(" [ERR {e}]"),
                        }
                    } else {
                        String::new()
                    };
                    println!("{:<12} {} (big_area={}){}", s.name, s.url, s.big_area, status);
                }
            }
            Ok(0)
        }
        Commands::VerifyKey {
            server,
            expect_sha256,
            timeout_secs,
        } => {
            let srv = cfg.resolve_server(server.as_deref(), None);
            let client = http_client(Duration::from_secs(timeout_secs))?;
            let (pem, sha) = fetch_gate_key(&client, &srv.url)?;
            let expected = expect_sha256.as_deref().or(srv.pinned_gate_key_sha256.as_deref());
            let pin_ok = verify_key_pin(&sha, expected);
            if cli.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "server_url": srv.url,
                        "sha256": sha,
                        "pem_bytes": pem.len(),
                        "pin_ok": pin_ok,
                    }))?
                );
            } else {
                println!("server: {}/prontera/gate-key.pem", srv.url);
                println!("sha256: {sha}");
                if let Some(ok) = pin_ok {
                    println!("pin:    {}", if ok { "MATCH" } else { "MISMATCH" });
                }
            }
            Ok(if pin_ok == Some(false) { 1 } else { 0 })
        }
        Commands::Update {
            manifest,
            dest,
            platform,
            dry_run,
            timeout_secs,
        } => {
            let manifest_ref = manifest
                .or_else(|| cfg.update.manifest_url.clone())
                .ok_or_else(|| anyhow::anyhow!("missing --manifest or [update].manifest_url"))?;
            let dest_dir = dest
                .or_else(|| cfg.update.patch_dest_dir.as_deref().map(|s| expand_path(s.as_ref())))
                .or_else(|| cfg.paths.overlay_dir.as_deref().map(|s| expand_path(s.as_ref())))
                .ok_or_else(|| anyhow::anyhow!("missing --dest or [update].patch_dest_dir"))?;
            let rep = apply_update(
                &manifest_ref,
                &dest_dir,
                platform.as_deref(),
                dry_run,
                Duration::from_secs(timeout_secs),
            )?;
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rep)?);
            } else {
                println!(
                    "update version={} platform={} dry_run={} skipped={} updated={} would_update={} bytes={}",
                    rep.manifest_version,
                    rep.platform,
                    rep.dry_run,
                    rep.skipped,
                    rep.updated.len(),
                    rep.would_update.len(),
                    rep.bytes_downloaded
                );
            }
            Ok(0)
        }
        Commands::CollectLogs {
            log_dir,
            out,
            max_file_bytes,
        } => {
            let dir = cfg.resolve_log_dir(log_dir.as_deref(), None);
            let rep = collect_diag_bundle(&cfg, &dir, out.as_deref(), max_file_bytes)?;
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rep)?);
            } else {
                println!(
                    "wrote {} ({} files, {} bytes)",
                    rep.archive_path,
                    rep.files_included.len(),
                    rep.archive_bytes
                );
            }
            Ok(0)
        }
        Commands::Launch {
            app,
            server,
            big_area,
            log,
            log_dir,
            width,
            height,
            fullscreen,
            lang,
            skip_preflight,
            timeout_secs,
        } => {
            let srv = cfg.resolve_server(server.as_deref(), big_area);
            let app_binary = cfg.resolve_app_binary(app.as_deref())?;
            let resolved_log_dir = cfg.resolve_log_dir(log_dir.as_deref(), log.as_deref());
            let resolved_log_file = log
                .map(|p| expand_path(&p))
                .unwrap_or_else(|| resolved_log_dir.join("player-launch.log"));
            let opts = LaunchOptions {
                app_binary,
                log_file: resolved_log_file,
                log_dir: resolved_log_dir,
                width: width.unwrap_or(cfg.app.window_width),
                height: height.unwrap_or(cfg.app.window_height),
                fullscreen: fullscreen.map(|v| v != 0).unwrap_or(cfg.app.fullscreen),
                server_url: srv.url,
                big_area: srv.big_area,
                pinned_gate_key_sha256: srv.pinned_gate_key_sha256,
                language: lang.unwrap_or_else(|| cfg.app.language.clone()),
                skip_preflight,
                preflight_timeout: Duration::from_secs(timeout_secs),
            };
            let official_dir = cfg
                .paths
                .official_client_dir
                .as_deref()
                .map(|s| expand_path(s.as_ref()));
            let res = run_launch(&opts, official_dir.as_deref())?;
            Ok(res.exit_code)
        }
    }
}
