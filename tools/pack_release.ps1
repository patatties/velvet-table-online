<#
.SYNOPSIS
  Pakt de exports in tot de release-assets: windows-zip, linux-tar.gz, (macOS: dmg en zip als ze in <Root>\macos staan), twofly.json en checksums.txt. Stap van build.ps1.
.DESCRIPTION
  Vlak na de export kan de exe even vergrendeld zijn (waarschijnlijk de virusscanner). De zip wordt daarom een paar keer
  opnieuw geprobeerd en daarna gecontroleerd. Lukt het niet, dan stopt het script met exitcode 1 en is er geen checksums.txt.
  Ook los te gebruiken als alleen het inpakken mislukte: pack_release.ps1 -Version 0.5.0 -Root <OutRoot>\0.5.0
.PARAMETER Root      Map van de versie, met daarin windows\ en linux\; de assets komen in release\.
.PARAMETER Tries     Aantal pogingen voor de zip.
.PARAMETER WaitSecs  Wachttijd tussen twee pogingen.
#>
param(
  [Parameter(Mandatory = $true)][string]$Version,
  [Parameter(Mandatory = $true)][string]$Root,
  [int]$Tries = 6,
  [double]$WaitSecs = 10
)
$ErrorActionPreference = "Stop"
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$winExe = Join-Path $Root "windows\Velvet Table.exe"
$linDir = Join-Path $Root "linux"
$linExe = Join-Path $linDir "Velvet Table.x86_64"
$relDir = Join-Path $Root "release"
$winZip = Join-Path $relDir "VelvetTable-$Version-windows-x64.zip"
$linTgz = Join-Path $relDir "VelvetTable-$Version-linux-x64.tar.gz"
$macDmg = Join-Path $relDir "VelvetTable-$Version-macos-universal.dmg"
$macZip = Join-Path $relDir "VelvetTable-$Version-macos-universal.zip"
$macSrcDmg = Join-Path (Join-Path $Root "macos") (Split-Path $macDmg -Leaf)
$macSrcZip = Join-Path (Join-Path $Root "macos") (Split-Path $macZip -Leaf)
$twofly = Join-Path $relDir "twofly.json"
$sums = Join-Path $relDir "checksums.txt"

function Fail($msg) {
  Remove-Item $sums -Force -ErrorAction SilentlyContinue
  Write-Host "FOUT: $msg" -ForegroundColor Red
  exit 1
}

# Zit precies de hele exe in de zip? Een afgebroken poging kan een lege of halve zip achterlaten.
function Test-Zip($zip, $exe) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead($zip)
  try { return $z.Entries.Count -eq 1 -and $z.Entries[0].FullName -eq (Split-Path $exe -Leaf) -and $z.Entries[0].Length -eq (Get-Item $exe).Length }
  finally { $z.Dispose() }
}

foreach ($f in @($winExe, $linExe)) { if (-not (Test-Path $f)) { Fail "export ontbreekt: $f" } }
New-Item -ItemType Directory -Force $relDir | Out-Null
foreach ($f in @($winZip, $linTgz, $macDmg, $macZip, $twofly, $sums)) { if (Test-Path $f) { Remove-Item $f -Force } }

# --- windows-zip
$ok = $false
for ($n = 1; $n -le $Tries -and -not $ok; $n++) {
  try {
    if (Test-Path $winZip) { Remove-Item $winZip -Force }
    Compress-Archive -Path $winExe -DestinationPath $winZip -CompressionLevel Optimal
    $ok = Test-Zip $winZip $winExe
    if (-not $ok) { throw "de zip is onvolledig" }
  } catch {
    Write-Host "  zip maken, poging $n van ${Tries}: $($_.Exception.Message)" -ForegroundColor Yellow
    if ($n -lt $Tries) { Start-Sleep -Milliseconds ([int]($WaitSecs * 1000)) }
  }
}
if (-not $ok) {
  Remove-Item $winZip -Force -ErrorAction SilentlyContinue
  Fail "windows-zip niet gemaakt na $Tries pogingen; daarna alleen inpakken met pack_release.ps1 -Version $Version -Root `"$Root`""
}

# --- linux-tar.gz (stderr van tar is geen fout; de exitcode telt)
$ErrorActionPreference = "Continue"
$gnuTar = "C:\Program Files\Git\usr\bin\tar.exe"
if (Test-Path $gnuTar) {
  & $gnuTar --force-local --mode=0755 --owner=0 --group=0 -czf $linTgz -C $linDir "Velvet Table.x86_64"
} else {
  Write-Host "  (GNU tar niet gevonden; bsdtar gebruikt, uitvoerbit niet gegarandeerd)" -ForegroundColor Yellow
  tar -czf $linTgz -C $linDir "Velvet Table.x86_64"
}
if ($LASTEXITCODE -ne 0) { Fail "tar mislukt" }
$ErrorActionPreference = "Stop"
Copy-Item (Join-Path $proj "twofly.json") $twofly

# --- macOS-assets (komen uit de GitHub Actions-workflow .github\workflows\macos-dmg.yml): alleen als ze klaarstaan
$macAssets = @()
foreach ($p in @(@{ src = $macSrcDmg; dst = $macDmg }, @{ src = $macSrcZip; dst = $macZip })) {
  if (Test-Path $p.src) { Copy-Item $p.src $p.dst -Force; $macAssets += $p.dst }
}

# --- checksums.txt: alleen als elk asset er echt is
$lines = @()
foreach ($f in (@($winZip, $linTgz) + $macAssets + @($twofly))) {
  if (-not (Test-Path $f) -or (Get-Item $f).Length -eq 0) { Fail "asset ontbreekt of is leeg: $f" }
  if ((Get-Item $f).Length -ge 2GB) { Fail "$f is 2 GiB of groter (GitHub-limiet)" }
  $h = (Get-FileHash $f -Algorithm SHA256).Hash
  if (-not $h) { Fail "geen SHA-256 voor $f" }
  $lines += "$($h.ToLower())  $(Split-Path $f -Leaf)"
}
[IO.File]::WriteAllText($sums, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))

# --- de updater in het spel leest versie en bestandsnaam uit checksums.txt (game\updater.gd, pick_from_list). Wijkt de vorm
#     af, dan vinden uitgebrachte versies geen updates meer: liever hier stoppen.
$text = [IO.File]::ReadAllText($sums)
if ($Version -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.]+)?$') { Fail "versie '$Version' heeft niet de vorm X.Y.Z" }
$want = @("VelvetTable-$Version-windows-x64.zip", "VelvetTable-$Version-linux-x64.tar.gz") + @($macAssets | ForEach-Object { Split-Path $_ -Leaf }) + @("twofly.json")
$got = @()
foreach ($l in $text.TrimEnd("`n").Split("`n")) {
  if ($l -cnotmatch '^[0-9a-f]{64}  (\S+)$') { Fail "checksums.txt: regel heeft niet de vorm '<sha256>  <bestand>': $l" }
  $got += $Matches[1]
}
if (($got -join "|") -cne ($want -join "|")) { Fail "checksums.txt: verwacht $($want -join ', '), gevonden $($got -join ', ')" }
exit 0
