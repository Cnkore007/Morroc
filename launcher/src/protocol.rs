use std::collections::BTreeSet;
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

use anyhow::{bail, Context, Result};
use rand::RngCore;
use reqwest::blocking::Client;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

pub const SERVERLIST_PREFIX: &str = "RO3_RECOVERY_JSON:";
pub const LAUNCH_PROOF_HEADER: &str = "RO3_LAUNCH_PROOF_V1";
pub const LAUNCH_PROOF_ENV: &str = "RO3_LAUNCH_PIPE_HANDLE";
pub const LAUNCH_PROOF_TTL_SECS: i64 = 25;

#[derive(Debug, Clone, Serialize)]
pub struct GateProbe {
    pub address: String,
    pub reachable: bool,
    pub error: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ServerCheckReport {
    pub server_url: String,
    pub big_area: u32,
    pub online: Option<u64>,
    pub status_raw: serde_json::Value,
    pub clusters: Vec<ClusterSummary>,
    pub gates: Vec<GateProbe>,
    pub gate_key_sha256: String,
    pub gate_key_len: usize,
    pub gate_key_pin_ok: Option<bool>,
    pub ok: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ClusterSummary {
    pub cluster_id: i64,
    pub name: String,
    pub state: i64,
    pub game_gate: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
struct ServerListEnvelope {
    #[serde(default)]
    code: i64,
    #[serde(default)]
    data: ServerListData,
}

#[derive(Debug, Clone, Deserialize, Default)]
struct ServerListData {
    #[serde(default)]
    ms_gate: Vec<String>,
    #[serde(default)]
    clusters: Vec<ClusterEntry>,
}

#[derive(Debug, Clone, Deserialize)]
struct ClusterEntry {
    #[serde(default)]
    cluster_id: i64,
    #[serde(default)]
    name: String,
    #[serde(default)]
    state: i64,
    #[serde(default)]
    game_gate: Vec<String>,
}

pub fn http_client(timeout: Duration) -> Result<Client> {
    Client::builder()
        .timeout(timeout)
        .user_agent("ro3-launcher/0.2")
        .build()
        .context("failed to build HTTP client")
}

pub fn fetch_status(client: &Client, server_url: &str) -> Result<serde_json::Value> {
    let url = format!("{}/prontera/status", server_url.trim_end_matches('/'));
    let resp = client
        .get(&url)
        .send()
        .with_context(|| format!("GET {url} failed"))?;
    if !resp.status().is_success() {
        bail!("GET {url} returned HTTP {}", resp.status());
    }
    resp.json::<serde_json::Value>()
        .with_context(|| format!("invalid JSON from {url}"))
}

pub fn parse_serverlist(raw: &str) -> Result<(Vec<ClusterSummary>, Vec<String>)> {
    let body = raw
        .trim()
        .strip_prefix(SERVERLIST_PREFIX)
        .unwrap_or(raw.trim());
    let env: ServerListEnvelope =
        serde_json::from_str(body).context("failed to parse serverlist JSON")?;
    if env.code != 0 {
        bail!("serverlist returned non-zero code {}", env.code);
    }
    let mut gate_set = BTreeSet::new();
    for g in env.data.ms_gate {
        gate_set.insert(g);
    }
    let mut clusters = Vec::new();
    for c in env.data.clusters {
        for g in &c.game_gate {
            gate_set.insert(g.clone());
        }
        clusters.push(ClusterSummary {
            cluster_id: c.cluster_id,
            name: c.name,
            state: c.state,
            game_gate: c.game_gate,
        });
    }
    Ok((clusters, gate_set.into_iter().collect()))
}

pub fn fetch_serverlist(
    client: &Client,
    server_url: &str,
    big_area: u32,
) -> Result<(Vec<ClusterSummary>, Vec<String>)> {
    let url = format!(
        "{}/serverlist/v2/{big_area}/serverlist.json",
        server_url.trim_end_matches('/')
    );
    let resp = client
        .get(&url)
        .send()
        .with_context(|| format!("GET {url} failed"))?;
    if !resp.status().is_success() {
        bail!("GET {url} returned HTTP {}", resp.status());
    }
    let raw = resp.text().with_context(|| format!("failed reading {url}"))?;
    parse_serverlist(&raw)
}

pub fn normalize_and_validate_pem(raw: &str) -> Result<(String, String)> {
    let normalized = raw.replace("\r\n", "\n").trim().to_string() + "\n";
    if !normalized.contains("-----BEGIN RSA PUBLIC KEY-----")
        || !normalized.contains("-----END RSA PUBLIC KEY-----")
    {
        bail!("gate key is not a valid PKCS#1 RSA PUBLIC KEY PEM");
    }
    let mut hasher = Sha256::new();
    hasher.update(normalized.as_bytes());
    let fingerprint = hex::encode(hasher.finalize());
    Ok((normalized, fingerprint))
}

pub fn fetch_gate_key(client: &Client, server_url: &str) -> Result<(String, String)> {
    let url = format!("{}/prontera/gate-key.pem", server_url.trim_end_matches('/'));
    let resp = client
        .get(&url)
        .send()
        .with_context(|| format!("GET {url} failed"))?;
    if !resp.status().is_success() {
        bail!("GET {url} returned HTTP {}", resp.status());
    }
    let raw = resp.text().with_context(|| format!("failed reading {url}"))?;
    normalize_and_validate_pem(&raw)
}

pub fn verify_key_pin(actual_sha256: &str, pinned: Option<&str>) -> Option<bool> {
    let p = pinned?.trim().to_ascii_lowercase();
    if p.is_empty() {
        return None;
    }
    Some(actual_sha256.eq_ignore_ascii_case(&p))
}

pub fn probe_tcp_gates(gates: &[String], timeout: Duration) -> Vec<GateProbe> {
    gates
        .iter()
        .map(|addr| match addr.to_socket_addrs() {
            Ok(mut iter) => match iter.next() {
                Some(sock) => match TcpStream::connect_timeout(&sock, timeout) {
                    Ok(_) => GateProbe {
                        address: addr.clone(),
                        reachable: true,
                        error: None,
                    },
                    Err(e) => GateProbe {
                        address: addr.clone(),
                        reachable: false,
                        error: Some(e.to_string()),
                    },
                },
                None => GateProbe {
                    address: addr.clone(),
                    reachable: false,
                    error: Some("DNS resolved to empty address list".to_string()),
                },
            },
            Err(e) => GateProbe {
                address: addr.clone(),
                reachable: false,
                error: Some(e.to_string()),
            },
        })
        .collect()
}

pub fn check_server(
    server_url: &str,
    big_area: u32,
    pinned_sha256: Option<&str>,
    timeout: Duration,
) -> Result<ServerCheckReport> {
    let client = http_client(timeout)?;
    let status_raw = fetch_status(&client, server_url)?;
    let online = status_raw
        .get("online")
        .and_then(|v| v.as_u64())
        .or_else(|| {
            status_raw
                .get("data")
                .and_then(|d| d.get("online"))
                .and_then(|v| v.as_u64())
        });
    let (clusters, gate_addrs) = fetch_serverlist(&client, server_url, big_area)?;
    let gates = probe_tcp_gates(&gate_addrs, timeout);
    let (pem, sha) = fetch_gate_key(&client, server_url)?;
    let pin_ok = verify_key_pin(&sha, pinned_sha256);
    let gates_ok = !gates.is_empty() && gates.iter().all(|g| g.reachable);
    let ok = gates_ok && pin_ok.unwrap_or(true);
    Ok(ServerCheckReport {
        server_url: server_url.trim_end_matches('/').to_string(),
        big_area,
        online,
        status_raw,
        clusters,
        gates,
        gate_key_sha256: sha,
        gate_key_len: pem.trim().len(),
        gate_key_pin_ok: pin_ok,
        ok,
    })
}

pub fn random_hex64() -> String {
    let mut raw = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut raw);
    hex::encode(raw)
}

/// Formats the exact 5-line payload validated by `RecoveryLaunchGate` on Windows and macOS.
pub fn format_launch_proof(pid: u32, issued_unix: i64, ttl_secs: i64, hex64: &str) -> Result<String> {
    if !(1..=30).contains(&ttl_secs) {
        bail!("launch proof ttl must be within 1..=30 seconds (got {ttl_secs})");
    }
    if hex64.len() != 64 || !hex64.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        bail!("launch proof nonce must be 64 lowercase hex characters");
    }
    let expires = issued_unix + ttl_secs;
    Ok(format!(
        "{LAUNCH_PROOF_HEADER}\n{pid}\n{issued_unix}\n{expires}\n{hex64}\n"
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_recovery_prefixed_serverlist() {
        let raw = r#"RO3_RECOVERY_JSON:{"code":0,"data":{"big_area":168,"clusters":[{"cluster_id":1,"game_gate":["127.0.0.1:33100"],"name":"Prontera","state":1}],"ms_gate":["127.0.0.1:20000"]}}"#;
        let (clusters, gates) = parse_serverlist(raw).unwrap();
        assert_eq!(clusters.len(), 1);
        assert_eq!(clusters[0].name, "Prontera");
        assert_eq!(gates, vec!["127.0.0.1:20000", "127.0.0.1:33100"]);
    }

    #[test]
    fn validates_pem_and_pin() {
        let pem = "-----BEGIN RSA PUBLIC KEY-----\r\nMIIBCgKCAQEA\r\n-----END RSA PUBLIC KEY-----\r\n";
        let (norm, sha) = normalize_and_validate_pem(pem).unwrap();
        assert!(!norm.contains('\r'));
        assert_eq!(verify_key_pin(&sha, Some(&sha.to_uppercase())), Some(true));
        assert_eq!(verify_key_pin(&sha, Some("deadbeef")), Some(false));
        assert_eq!(verify_key_pin(&sha, None), None);
        assert!(normalize_and_validate_pem("not a key").is_err());
    }

    #[test]
    fn launch_proof_matches_recovery_gate_contract() {
        let nonce = random_hex64();
        let proof = format_launch_proof(4242, 1_700_000_000, 25, &nonce).unwrap();
        let lines: Vec<&str> = proof.lines().collect();
        assert_eq!(lines.len(), 5);
        assert_eq!(lines[0], "RO3_LAUNCH_PROOF_V1");
        assert_eq!(lines[1], "4242");
        let issued: i64 = lines[2].parse().unwrap();
        let expires: i64 = lines[3].parse().unwrap();
        assert!(expires > issued && expires - issued <= 30);
        assert_eq!(lines[4].len(), 64);
        assert!(lines[4].bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)));
        assert!(format_launch_proof(1, 100, 31, &nonce).is_err());
        assert!(format_launch_proof(1, 100, 25, "ABCDEF").is_err());
    }
}
