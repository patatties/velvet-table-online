<#
.SYNOPSIS
  Bouwt Velvet Table: tests, build_info.json, export Windows + Linux, release-assets en checksums.
.DESCRIPTION
  Uitvoer: <OutRoot>\<versie>\windows, \linux (ruwe exports) en \release (de assets voor GitHub):
    VelvetTable-<versie>-windows-x64.zip, VelvetTable-<versie>-linux-x64.tar.gz, checksums.txt, twofly.json
  De versie komt uit project.godot (application/config/version). Maakt GEEN tags of releases.
.PARAMETER Godot     Pad naar de Godot-console-exe (anders $env:GODOT_CONSOLE, godot_console, of de winget-installatie).
.PARAMETER Dev       Ontwikkelbuild: label wordt v<versie>-dev+<hash> in plaats van v<versie>.
.PARAMETER SkipTests Tests overslaan (alleen voor snel proberen; een release-build draait ze altijd).
.PARAMETER AllowDirty Sta een build toe met niet-gecommitte wijzigingen (alleen met -Dev).
.PARAMETER OutRoot   Uitvoermap (standaard ..\..\work\build naast mod\).
#>
param(
  [string]$Godot = "",
  [switch]$Dev,
  [switch]$SkipTests,
  [switch]$AllowDirty,
  [string]$OutRoot = ""
)
$ErrorActionPreference = "Continue"   # stderr van Godot is geen fout; exitcodes worden zelf gecontroleerd
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if ($OutRoot -eq "") { $OutRoot = Join-Path (Split-Path $proj -Parent) "work\build" }

function Fail($msg) { Write-Host "FOUT: $msg" -ForegroundColor Red; exit 1 }

# --- Godot vinden
if ($Godot -eq "") { $Godot = $env:GODOT_CONSOLE }
if ($Godot -eq "" -or -not (Test-Path $Godot)) {
  $cmd = Get-Command godot_console -ErrorAction SilentlyContinue
  if ($cmd) { $Godot = $cmd.Source }
}
if ($Godot -eq "" -or -not (Test-Path $Godot)) {
  $hit = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*" -Filter "Godot_v4.8-stable_win64_console.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($hit) { $Godot = $hit.FullName }
}
if (-not (Test-Path $Godot)) { Fail "Godot-console niet gevonden; geef -Godot <pad> of zet GODOT_CONSOLE." }
$gv = (& $Godot --version | Select-Object -First 1)
if ($gv -notlike "4.8.stable*") { Fail "Godot 4.8-stable verwacht, gevonden: $gv" }
Write-Host "Godot: $gv"

# --- versie (enige bron: project.godot)
$pg = Get-Content (Join-Path $proj "project.godot") -Raw
if ($pg -notmatch 'config/version="(\d+\.\d+\.\d+)"') { Fail "application/config/version (semver x.y.z) ontbreekt in project.godot" }
$ver = $Matches[1]
$tf = Get-Content (Join-Path $proj "twofly.json") -Raw | ConvertFrom-Json
if ($tf.version -ne $ver) { Fail "twofly.json versie ($($tf.version)) wijkt af van project.godot ($ver)" }

# --- git
$hash = (git -C $proj rev-parse --short HEAD).Trim()
$dirty = [bool](git -C $proj status --porcelain)
if ($dirty -and -not ($Dev -and $AllowDirty)) { Fail "werkmap heeft niet-gecommitte wijzigingen; commit eerst (of gebruik -Dev -AllowDirty)" }
$release = -not $Dev
if ($release -and $SkipTests) { Fail "een release-build draait altijd de tests" }
Write-Host "Versie $ver  hash $hash  release=$release  dirty=$dirty"

# --- tests
if (-not $SkipTests) {
  & $Godot --headless --path $proj --import 2>&1 | Out-Null
  $out = & $Godot --headless --path $proj --script tests/run_tests.gd 2>&1
  $line = $out | Where-Object { $_ -like "TESTS:*" } | Select-Object -Last 1
  Write-Host $line
  if ($LASTEXITCODE -ne 0 -or -not $line -or $line -notmatch ' 0 mislukt') { $out | Select-Object -Last 40 | ForEach-Object { Write-Host $_ }; Fail "tests mislukt" }
} else { & $Godot --headless --path $proj --import 2>&1 | Out-Null }

# --- exportinstellingen laten aansluiten op de versie
$presetPath = Join-Path $proj "export_presets.cfg"
$presets = Get-Content $presetPath -Raw
$presets = $presets -replace 'application/file_version="[^"]*"', "application/file_version=`"$ver.0`""
$presets = $presets -replace 'application/product_version="[^"]*"', "application/product_version=`"$ver.0`""
$presets = $presets -replace 'application/short_version="[^"]*"', "application/short_version=`"$ver`""
$presets = $presets -replace '(?m)^application/version="[^"]*"', "application/version=`"$ver`""
[IO.File]::WriteAllText($presetPath, $presets, (New-Object Text.UTF8Encoding($false)))

# --- uitvoermappen
$root = Join-Path $OutRoot $ver
if (Test-Path $root) { Remove-Item $root -Recurse -Force }
$winDir = Join-Path $root "windows"; $linDir = Join-Path $root "linux"; $relDir = Join-Path $root "release"
New-Item -ItemType Directory -Force $winDir, $linDir, $relDir | Out-Null

# --- build_info.json (alleen tijdens de export aanwezig)
$infoPath = Join-Path $proj "build_info.json"
$info = [ordered]@{ version = $ver; hash = $hash; release = $release; dirty = $dirty; built_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ") }
[IO.File]::WriteAllText($infoPath, ($info | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
try {
  foreach ($t in @(@{ preset = "Windows Desktop"; file = Join-Path $winDir "Velvet Table.exe" }, @{ preset = "Linux"; file = Join-Path $linDir "Velvet Table.x86_64" })) {
    Write-Host "Exporteren: $($t.preset)"
    $o = & $Godot --headless --path $proj --export-release $t.preset $t.file 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $t.file)) { $o | Select-Object -Last 30 | ForEach-Object { Write-Host $_ }; Fail "export $($t.preset) mislukt" }
    $o | Where-Object { $_ -match 'WARNING|ERROR' } | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
  }
} finally {
  if (Test-Path $infoPath) { Remove-Item $infoPath -Force }
}

# --- Windows: DPI-awareness PerMonitorV2 in het manifest (Godot zet zelf alleen system-aware)
& (Join-Path $PSScriptRoot "set_dpi_manifest.ps1") -Exe (Join-Path $winDir "Velvet Table.exe")
if (-not $?) { Fail "DPI-manifest zetten mislukt" }

# --- release-assets
$winZip = Join-Path $relDir "VelvetTable-$ver-windows-x64.zip"
$linTgz = Join-Path $relDir "VelvetTable-$ver-linux-x64.tar.gz"
Compress-Archive -Path (Join-Path $winDir "Velvet Table.exe") -DestinationPath $winZip -CompressionLevel Optimal
$gnuTar = "C:\Program Files\Git\usr\bin\tar.exe"
if (Test-Path $gnuTar) {
  & $gnuTar --force-local --mode=0755 --owner=0 --group=0 -czf $linTgz -C $linDir "Velvet Table.x86_64"
} else {
  Write-Host "  (GNU tar niet gevonden; bsdtar gebruikt, uitvoerbit niet gegarandeerd)" -ForegroundColor Yellow
  tar -czf $linTgz -C $linDir "Velvet Table.x86_64"
}
if ($LASTEXITCODE -ne 0) { Fail "tar mislukt" }
Copy-Item (Join-Path $proj "twofly.json") (Join-Path $relDir "twofly.json")

$lines = @()
foreach ($f in @($winZip, $linTgz, (Join-Path $relDir "twofly.json"))) {
  $h = (Get-FileHash $f -Algorithm SHA256).Hash.ToLower()
  $lines += "$h  $(Split-Path $f -Leaf)"
}
[IO.File]::WriteAllText((Join-Path $relDir "checksums.txt"), (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "Klaar: $relDir"
Get-ChildItem $relDir | ForEach-Object { "{0,-44} {1,12:N0} bytes" -f $_.Name, $_.Length }
Get-Content (Join-Path $relDir "checksums.txt")
foreach ($f in @($winZip, $linTgz)) { if ((Get-Item $f).Length -ge 2GB) { Fail "$f is 2 GiB of groter (GitHub-limiet)" } }
