[CmdletBinding()]
param(
    [string]$Version = "1.0.0",
    [switch]$SkipSmokeTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$engineDir = Join-Path $repoRoot "engine-go"
$flutterDir = Join-Path $repoRoot "app-flutter"
$distRoot = Join-Path $repoRoot "dist"
$pkgName = "NetPulse-v$Version-windows-x64"
$stageDir = Join-Path $distRoot $pkgName
$zipPath = Join-Path $distRoot "$pkgName.zip"
$shaPath = Join-Path $distRoot "$pkgName.zip.sha256"

$ouiSource = Join-Path $repoRoot "data\ieee_prefixes.db"
if (-not (Test-Path $ouiSource)) {
    throw "Missing live IEEE OUI database at '$ouiSource'. Run '.venv\Scripts\python.exe scripts\build_oui_db.py --fetch-live --output data\ieee_prefixes.db' first (never package ieee_test_subset.db)."
}

New-Item -ItemType Directory -Path $distRoot -Force | Out-Null
if (Test-Path $stageDir) {
    Remove-Item -Path $stageDir -Recurse -Force
}
New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

# 1. Build clean CGO_ENABLED=0 Go sidecar and verify PE imports.
$engineOut = Join-Path $stageDir "netpulse-engine.exe"
Write-Host "[1/4] Building CGO_ENABLED=0 netpulse-engine.exe..."
Push-Location $engineDir
$prevCgo = $env:CGO_ENABLED
$prevRel = $env:NETPULSE_RELEASE_EXE
try {
    $env:CGO_ENABLED = "0"
    go build -trimpath -o $engineOut ./cmd/netpulse-engine
    if ($LASTEXITCODE -ne 0) {
        throw "go build failed with exit code $LASTEXITCODE"
    }
    $env:NETPULSE_RELEASE_EXE = $engineOut
    go test -count=1 -v -tags=pe_verify ./cmd/netpulse-engine
    if ($LASTEXITCODE -ne 0) {
        throw "pe_verify failed with exit code $LASTEXITCODE"
    }
}
finally {
    $env:CGO_ENABLED = $prevCgo
    if ($null -eq $prevRel) { Remove-Item Env:NETPULSE_RELEASE_EXE -ErrorAction SilentlyContinue } else { $env:NETPULSE_RELEASE_EXE = $prevRel }
    Pop-Location
}

# 2. Build Flutter Windows Release.
Write-Host "[2/4] Building Flutter Windows Release..."
Push-Location $flutterDir
try {
    flutter build windows --release --build-name=$Version
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build windows --release failed with exit code $LASTEXITCODE"
    }
}
finally {
    Pop-Location
}

$flutterReleaseDir = Join-Path $flutterDir "build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $flutterReleaseDir "netpulse_app.exe"))) {
    throw "Expected Flutter release binary missing in '$flutterReleaseDir'"
}

# 3. Assemble portable package directory.
Write-Host "[3/4] Assembling portable package '$pkgName'..."
Copy-Item -Path (Join-Path $flutterReleaseDir "*") -Destination $stageDir -Recurse -Force
Copy-Item -Path $ouiSource -Destination (Join-Path $stageDir "ieee_prefixes.db") -Force
Copy-Item -Path (Join-Path $repoRoot "README.md") -Destination (Join-Path $stageDir "README.md") -Force
Copy-Item -Path (Join-Path $repoRoot "THIRD_PARTY_NOTICES.md") -Destination (Join-Path $stageDir "THIRD_PARTY_NOTICES.md") -Force

# 4. Create ZIP + SHA256 checksum.
Write-Host "[4/4] Creating ZIP archive and SHA256 checksum..."
if (Test-Path $zipPath) { Remove-Item -Path $zipPath -Force }
Compress-Archive -Path $stageDir -DestinationPath $zipPath -CompressionLevel Optimal -Force

$zipHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
"$zipHash  $pkgName.zip" | Set-Content -Path $shaPath -Encoding ASCII

$zipSize = (Get-Item $zipPath).Length
Write-Host "PACKAGE_ZIP=$zipPath"
Write-Host ("PACKAGE_SIZE={0} ({1:N2} MB)" -f $zipSize, ($zipSize / 1MB))
Write-Host "PACKAGE_SHA256=$zipHash"
Write-Host "PACKAGE_SHA256_FILE=$shaPath"

if (-not $SkipSmokeTest) {
    Write-Host "[Smoke] Extracting ZIP into temp directory and verifying --sidecar + oui_db_loaded..."
    $smokeDir = Join-Path $env:TEMP ("netpulse_pkg_smoke_" + [guid]::NewGuid().ToString("N"))
    try {
        Expand-Archive -Path $zipPath -DestinationPath $smokeDir -Force
        $extractedPkg = Join-Path $smokeDir $pkgName
        $extractedEngine = Join-Path $extractedPkg "netpulse-engine.exe"
        $smokeDb = Join-Path $smokeDir "smoke_state.db"
        if (-not (Test-Path $extractedEngine)) {
            throw "Extracted package missing netpulse-engine.exe"
        }
        $token = ("a" * 64)
        $handshake = (@{ token = $token; db_path = $smokeDb } | ConvertTo-Json -Compress)

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $extractedEngine
        $psi.Arguments = "--sidecar"
        $psi.WorkingDirectory = $extractedPkg
        $psi.UseShellExecute = $false
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.StandardInput.WriteLine($handshake)
        $readyLine = $proc.StandardOutput.ReadLine()
        $proc.StandardInput.Close()
        if (-not $proc.WaitForExit(10000)) {
            $proc.Kill()
            throw "Extracted sidecar did not exit cleanly within 10s"
        }
        $stderrOut = $proc.StandardError.ReadToEnd()
        if ($proc.ExitCode -ne 0) {
            throw "Extracted sidecar exited with code $($proc.ExitCode): $stderrOut"
        }
        if ($readyLine -notmatch '"event":"ready"') {
            throw "Missing ready line from extracted sidecar: $readyLine"
        }
        if ($stderrOut -notmatch '"event":"oui_db_loaded"' -or $stderrOut -notmatch '"source":"ieee_live"') {
            throw "Extracted sidecar did not load ieee_live OUI DB: $stderrOut"
        }
        Write-Host "SMOKE_READY=$readyLine"
        Write-Host "SMOKE_OUI_OK=ieee_live"
    }
    finally {
        Remove-Item -Path $smokeDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
