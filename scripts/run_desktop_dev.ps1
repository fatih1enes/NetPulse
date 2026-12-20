[CmdletBinding()]
param(
    [switch]$Launch,
    [string]$TargetDir = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$engineDir = Join-Path $repoRoot "engine-go"

if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    $TargetDir = Join-Path $repoRoot "app-flutter\build\windows\x64\runner\Debug"
}

if (-not (Test-Path $TargetDir)) {
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
}

$outExe = Join-Path $TargetDir "netpulse-engine.exe"
$tmpExe = Join-Path $TargetDir "netpulse-engine.exe.tmp"

Write-Host "Building clean CGO_ENABLED=0 netpulse-engine.exe..."
Push-Location $engineDir
$prevCgo = $env:CGO_ENABLED
try {
    $env:CGO_ENABLED = "0"
    go build -trimpath -o $tmpExe ./cmd/netpulse-engine
    if ($LASTEXITCODE -ne 0) {
        throw "go build failed with exit code $LASTEXITCODE"
    }
}
finally {
    $env:CGO_ENABLED = $prevCgo
    Pop-Location
}

try {
    if (Test-Path $outExe) {
        Remove-Item -Path $outExe -Force -ErrorAction Stop
    }
    Move-Item -Path $tmpExe -Destination $outExe -Force -ErrorAction Stop
}
catch {
    Remove-Item -Path $tmpExe -Force -ErrorAction SilentlyContinue
    throw "Cannot replace '$outExe' (is netpulse_app.exe or netpulse-engine.exe still running? Close it and retry). Inner error: $($_.Exception.Message)"
}
$hash = (Get-FileHash $outExe -Algorithm SHA256).Hash
Write-Host "Installed: $outExe"
Write-Host "SHA256:    $hash"

$srcOuiDb = Join-Path $repoRoot "data\ieee_prefixes.db"
if (Test-Path $srcOuiDb) {
    $dstOuiDb = Join-Path $TargetDir "ieee_prefixes.db"
    $tmpOuiDb = Join-Path $TargetDir "ieee_prefixes.db.tmp"
    Copy-Item -Path $srcOuiDb -Destination $tmpOuiDb -Force
    Move-Item -Path $tmpOuiDb -Destination $dstOuiDb -Force
    $ouiHash = (Get-FileHash $dstOuiDb -Algorithm SHA256).Hash
    Write-Host "Installed: $dstOuiDb"
    Write-Host "OUI SHA256: $ouiHash"
}
else {
    Write-Host "Note: data\ieee_prefixes.db not found; skipping OUI DB copy (run scripts\build_oui_db.py --fetch-live)."
}

if ($Launch) {
    $appExe = Join-Path $TargetDir "netpulse_app.exe"
    if (-not (Test-Path $appExe)) {
        throw "Flutter desktop binary not found: $appExe (run 'flutter build windows --debug' first)"
    }
    Write-Host "Launching: $appExe"
    Start-Process -FilePath $appExe -WorkingDirectory $TargetDir
}
else {
    Write-Host "GUI launch skipped (pass -Launch to start netpulse_app.exe)."
}
