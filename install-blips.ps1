# EnemyBlips Installer (Vodka, larp-more-better, VIctory-Bogdy, PengVIn)
$ErrorActionPreference = "Stop"

$candidates = @(
    @{ Name = "larp-more-better (LMB)"; Path = "$env:LOCALAPPDATA\larp-more-better\bin" },
    @{ Name = "Vodka";                  Path = "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka\target\release" },
    @{ Name = "VIctory-Bogdy";          Path = "$env:LOCALAPPDATA\VIctoryBogdy" },
    @{ Name = "PengVIn";                Path = "$env:LOCALAPPDATA\PengVIn" }
) | Where-Object { Test-Path $_.Path }

if ($candidates.Count -eq 0) {
    Write-Host "No supported GTA VI runner found. Enter your runner folder (containing vise_core.dll):" -ForegroundColor Yellow
    $custom = Read-Host "Runner path"
    if (-not (Test-Path $custom)) { throw "Path not found: $custom" }
    $targets = @($custom)
} else {
    Write-Host "`nDetected runners:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $candidates.Count; $i++) {
        Write-Host ("  [{0}] {1}  ({2})" -f ($i + 1), $candidates[$i].Name, $candidates[$i].Path)
    }
    Write-Host "  [A] Install to ALL detected runners"
    $choice = Read-Host "Select runner number or A"
    if ($choice -match '^[Aa]$') {
        $targets = $candidates | ForEach-Object { $_.Path }
    } else {
        $idx = [int]$choice - 1
        $targets = @($candidates[$idx].Path)
    }
}

$scriptSrc = Join-Path $PSScriptRoot "payload\scripts\enemy_blips.luau"
foreach ($dir in $targets) {
    if (-not (Test-Path (Join-Path $dir "vise_core.dll"))) {
        Write-Warning "VISE (vise_core.dll) not found in $dir — install VISE v1.0.1 first!"
    }
    $dest = Join-Path $dir "scripts"
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item -Force $scriptSrc (Join-Path $dest "enemy_blips.luau")
    Write-Host "Installed EnemyBlips to $dest\enemy_blips.luau" -ForegroundColor Green
}
