param(
    [string]$Launcher = ".\ro3-launcher.exe",
    [string]$Config = ".\launcher.toml",
    [string]$Server = "",
    [string]$Lang = "",
    [int]$Width = 1280,
    [int]$Height = 720,
    [switch]$Fullscreen,
    [switch]$SkipPreflight
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $Launcher)) {
    throw "ro3-launcher.exe not found at $Launcher (build in launcher/ with: cargo build --release)"
}

$ArgsList = @("--config", $Config, "launch", "--width", "$Width", "--height", "$Height")
if ($Server) { $ArgsList += @("--server", $Server) }
if ($Lang) { $ArgsList += @("--lang", $Lang) }
if ($Fullscreen) { $ArgsList += @("--fullscreen", "1") }
if ($SkipPreflight) { $ArgsList += "--skip-preflight" }

& $Launcher @ArgsList
exit $LASTEXITCODE
