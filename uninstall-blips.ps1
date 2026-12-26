# EnemyBlips Uninstaller
$ErrorActionPreference = "Stop"

$runners = @(
    "$env:LOCALAPPDATA\larp-more-better\bin",
    "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka\target\release",
    "$env:LOCALAPPDATA\VIctoryBogdy",
    "$env:LOCALAPPDATA\PengVIn"
)

foreach ($dir in $runners) {
    $f = Join-Path $dir "scripts\enemy_blips.luau"
    if (Test-Path $f) {
        Remove-Item -Force $f
        Write-Host "Removed $f" -ForegroundColor Green
    }
}
