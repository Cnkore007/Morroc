param(
    [Parameter(Mandatory = $true)]
    [string]$TargetDir,
    [string]$OverlayDir = $PSScriptRoot,
    [string]$BackupDir = "",
    [switch]$Restore,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$ResolvedTarget = (Resolve-Path $TargetDir).Path
$ResolvedOverlay = (Resolve-Path $OverlayDir).Path
if (-not $BackupDir) {
    $BackupDir = Join-Path $ResolvedTarget ".morroc-backup"
}

$ManifestPath = Join-Path $ResolvedOverlay "overlay-manifest.json"
if (-not (Test-Path $ManifestPath)) {
    throw "Missing overlay-manifest.json in $ResolvedOverlay"
}
$Manifest = Get-Content $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json

if ($Restore) {
    if (-not (Test-Path $BackupDir)) {
        throw "Backup directory not found: $BackupDir"
    }
    foreach ($entry in $Manifest.files) {
        if ($entry.path -like "*.ps1") { continue }
        $rel = $entry.path -replace "/", "\"
        $bak = Join-Path $BackupDir $rel
        $dst = Join-Path $ResolvedTarget $rel
        if (Test-Path $bak) {
            Write-Host "restore: $rel"
            if (-not $DryRun) {
                Copy-Item -Path $bak -Destination $dst -Force
            }
        } elseif ((Test-Path $dst) -and ($entry.path -like "*prontera-features.json")) {
            Write-Host "remove added: $rel"
            if (-not $DryRun) {
                Remove-Item -Path $dst -Force
            }
        }
    }
    Write-Host "WINDOWS_OVERLAY_RESTORE_OK"
    exit 0
}

# Verify overlay integrity before touching target copy.
foreach ($entry in $Manifest.files) {
    if ($entry.path -like "*.ps1") { continue }
    $rel = $entry.path -replace "/", "\"
    $src = Join-Path $ResolvedOverlay $rel
    if (-not (Test-Path $src)) {
        throw "Overlay file missing: $src"
    }
    $actualHash = (Get-FileHash -Path $src -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $entry.sha256.ToLowerInvariant()) {
        throw "SHA-256 mismatch for $($entry.path): expected $($entry.sha256), got $actualHash"
    }
}

Write-Host "Applying overlay $($Manifest.version) ($($Manifest.server_url), lang=$($Manifest.language)) -> $ResolvedTarget"
foreach ($entry in $Manifest.files) {
    if ($entry.path -like "*.ps1") { continue }
    $rel = $entry.path -replace "/", "\"
    $src = Join-Path $ResolvedOverlay $rel
    $dst = Join-Path $ResolvedTarget $rel
    $bak = Join-Path $BackupDir $rel

    if ((Test-Path $dst) -and -not (Test-Path $bak)) {
        Write-Host "backup:  $rel"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Force -Path (Split-Path $bak) | Out-Null
            Copy-Item -Path $dst -Destination $bak -Force
        }
    }
    Write-Host "apply:   $rel"
    if (-not $DryRun) {
        New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
        Copy-Item -Path $src -Destination $dst -Force
    }
}

Write-Host "WINDOWS_OVERLAY_APPLY_OK backup=$BackupDir"
