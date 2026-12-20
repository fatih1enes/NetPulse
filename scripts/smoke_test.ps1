[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$EngineExe,

    [string]$OuiDbPath = "",
    [string]$GroundTruthPath = "",
    [int]$Runs = 2,
    [string]$OutputJsonPath = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path $EngineExe)) {
    throw "Engine executable not found: $EngineExe"
}
if ($Runs -lt 1) {
    $Runs = 1
}

# Locked Phase 0a-3 initial acceptance thresholds (/24 reference).
$Thresholds = [ordered]@{
    discovery_count    = 1
    ip_accuracy        = 0.90
    mac_coverage_ratio = 0.85
    vendor_match_ratio = 0.80
    duration_p95_ms    = 15000
}

function Get-Percentile {
    param([double[]]$Values, [double]$Pct)
    if ($Values.Count -eq 0) { return 0 }
    $sorted = @($Values | Sort-Object)
    $idx = [int][Math]::Ceiling(($Pct / 100.0) * $sorted.Count) - 1
    if ($idx -lt 0) { $idx = 0 }
    if ($idx -ge $sorted.Count) { $idx = $sorted.Count - 1 }
    return [double]$sorted[$idx]
}

function Test-GlobalUnicastMac {
    param([string]$Mac)
    if ([string]::IsNullOrWhiteSpace($Mac)) { return $false }
    $hex = ($Mac -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    if ($hex.Length -ne 12) { return $false }
    $firstOctet = [Convert]::ToInt32($hex.Substring(0, 2), 16)
    return (($firstOctet -band 0x03) -eq 0)
}

$durations = New-Object System.Collections.Generic.List[double]
$lastScan = $null
for ($i = 0; $i -lt $Runs; $i++) {
    $cliArgs = @("scan-advanced", "--safe-sample-large-subnet=true", "--enable-multicast=false")
    if (-not [string]::IsNullOrWhiteSpace($OuiDbPath)) {
        $cliArgs += @("--oui-db", $OuiDbPath)
    }
    $raw = & $EngineExe @cliArgs
    if ($LASTEXITCODE -ne 0) {
        throw "scan-advanced exited with code $LASTEXITCODE on run $($i + 1)"
    }
    $lastScan = $raw | ConvertFrom-Json
    $durations.Add([double]$lastScan.duration_ms)
}

function Test-UnicastNeighborIP {
    param([string]$IpText)
    if ([string]::IsNullOrWhiteSpace($IpText)) { return $false }
    $clean = $IpText.Split('%')[0]
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($clean, [ref]$parsed)) { return $false }
    if ([System.Net.IPAddress]::IsLoopback($parsed)) { return $false }
    if ($parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
        $b = $parsed.GetAddressBytes()
        if ($b[0] -eq 0) { return $false }            # 0.0.0.0/8 unspecified
        if ($b[0] -ge 224) { return $false }          # multicast / reserved / 255.255.255.255
        # Directed broadcast on any prefix (incl. /22) is filtered via LinkLayerAddress FF-FF-FF-FF-FF-FF
        # so valid .255 unicast hosts inside supernets (/22, /23, /16) are never falsely dropped.
        return $true
    }
    if ($parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) {
        if ($parsed.IsIPv6Multicast) { return $false }
        if ($parsed.Equals([System.Net.IPAddress]::IPv6None)) { return $false }
        return $true
    }
    return $false
}

$activeIfIndexes = @($lastScan.active_adapters | ForEach-Object { [int]$_.if_index })
$refSource = "get_netneighbor"
$refIPs = New-Object System.Collections.Generic.HashSet[string]
$refRawCount = 0
$refFilteredOut = 0

if (-not [string]::IsNullOrWhiteSpace($GroundTruthPath)) {
    if (-not (Test-Path $GroundTruthPath)) {
        throw "GroundTruthPath not found: $GroundTruthPath"
    }
    $refSource = "ground_truth_file"
    $gt = Get-Content $GroundTruthPath -Raw | ConvertFrom-Json
    foreach ($ip in $gt.ips) {
        $refRawCount++
        if (Test-UnicastNeighborIP -IpText ([string]$ip)) {
            [void]$refIPs.Add([string]$ip)
        } else {
            $refFilteredOut++
        }
    }
} else {
    $allNeighbors = @(Get-NetNeighbor -ErrorAction SilentlyContinue | Where-Object {
        $activeIfIndexes -contains [int]$_.InterfaceIndex
    })
    $refRawCount = $allNeighbors.Count
    foreach ($n in $allNeighbors) {
        $isInvalidState = $n.State -in @("Unreachable", "Incomplete")
        $isInvalidMac = ($n.LinkLayerAddress -eq "00-00-00-00-00-00") -or ($n.LinkLayerAddress -eq "FF-FF-FF-FF-FF-FF")
        $isValidIp = Test-UnicastNeighborIP -IpText ([string]$n.IPAddress)
        if ($isInvalidState -or $isInvalidMac -or (-not $isValidIp)) {
            $refFilteredOut++
            continue
        }
        [void]$refIPs.Add([string]$n.IPAddress)
    }
}

$hosts = @($lastScan.hosts)
$discoveryCount = $hosts.Count
$matchedRef = 0
$withMac = 0
$globalMacCount = 0
$globalVendorMatched = 0

foreach ($h in $hosts) {
    if ($refIPs.Contains([string]$h.ip)) {
        $matchedRef++
    }
    if (-not [string]::IsNullOrWhiteSpace($h.mac)) {
        $withMac++
        if (Test-GlobalUnicastMac -Mac ([string]$h.mac)) {
            $globalMacCount++
            if (-not [string]::IsNullOrWhiteSpace($h.vendor)) {
                $globalVendorMatched++
            }
        }
    }
}

$refValidCount = $refIPs.Count
$ipPrecision = if ($discoveryCount -gt 0) { [Math]::Round($matchedRef / $discoveryCount, 4) } else { $null }
$ipRecall = if ($refValidCount -gt 0) { [Math]::Round($matchedRef / $refValidCount, 4) } else { $null }
$ipAccuracy = $ipPrecision
$macCoverage = if ($discoveryCount -gt 0) { [Math]::Round($withMac / $discoveryCount, 4) } else { $null }
$vendorRatio = if ($globalMacCount -gt 0 -and -not [string]::IsNullOrWhiteSpace($lastScan.oui_source)) {
    [Math]::Round($globalVendorMatched / $globalMacCount, 4)
} else {
    $null
}
$p50 = [Math]::Round((Get-Percentile -Values $durations.ToArray() -Pct 50), 2)
$p95 = [Math]::Round((Get-Percentile -Values $durations.ToArray() -Pct 95), 2)

$skippedReasons = New-Object System.Collections.Generic.List[string]
if ($lastScan.large_subnet_guard_active) {
    $skippedReasons.Add("large_subnet_guard_active: connected subnet larger than /24; full sweep refused")
}
if ([string]::IsNullOrWhiteSpace($lastScan.oui_source)) {
    $skippedReasons.Add("oui_db_missing: vendor_match_ratio cannot be evaluated")
} elseif ($lastScan.oui_source -eq "test_subset") {
    $skippedReasons.Add("oui_source_is_test_subset: vendor_match_ratio is non-production")
}

$checksPass = $true
if (-not $lastScan.no_synthetic_devices) { $checksPass = $false }
if ($discoveryCount -lt $Thresholds.discovery_count) { $checksPass = $false }
if ($null -eq $ipAccuracy -or $ipAccuracy -lt $Thresholds.ip_accuracy) { $checksPass = $false }
if ($null -eq $macCoverage -or $macCoverage -lt $Thresholds.mac_coverage_ratio) { $checksPass = $false }
if ($p95 -gt $Thresholds.duration_p95_ms) { $checksPass = $false }

$status = if (-not $checksPass) {
    "fail"
} elseif ($skippedReasons.Count -gt 0) {
    "inconclusive"
} else {
    if ($null -eq $vendorRatio -or $vendorRatio -lt $Thresholds.vendor_match_ratio) {
        "fail"
    } else {
        "pass"
    }
}

$report = [ordered]@{
    status                        = $status
    reference_source              = $refSource
    reference_raw_count           = $refRawCount
    reference_valid_count         = $refValidCount
    reference_filtered_out_count  = $refFilteredOut
    reference_ip_count            = $refValidCount
    matched_ref_count             = $matchedRef
    runs                          = $Runs
    os_version                    = $lastScan.os_version
    wifi_ssid_access              = $lastScan.wlan_access.wifi_ssid_access
    oui_source                    = $lastScan.oui_source
    no_synthetic_devices          = [bool]$lastScan.no_synthetic_devices
    large_subnet_guard_active     = [bool]$lastScan.large_subnet_guard_active
    discovery_count               = $discoveryCount
    ip_precision                  = $ipPrecision
    ip_recall                     = $ipRecall
    ip_accuracy                   = $ipAccuracy
    ip_accuracy_definition        = "ip_precision (matched_ref_count / discovery_count)"
    mac_coverage_ratio            = $macCoverage
    vendor_match_ratio            = $vendorRatio
    duration_p50_ms               = $p50
    duration_p95_ms               = $p95
    ipv4_neighbors_read           = $lastScan.ipv4_neighbors_read
    ipv6_neighbors_read           = $lastScan.ipv6_neighbors_read
    filtered_multicast_broadcast  = $lastScan.filtered_multicast_broadcast
    filtered_incomplete_unreach   = $lastScan.filtered_incomplete_unreachable
    filtered_offlink              = $lastScan.filtered_offlink
    thresholds                    = $Thresholds
    skipped_reasons               = $skippedReasons.ToArray()
}

$json = $report | ConvertTo-Json -Depth 5
if (-not [string]::IsNullOrWhiteSpace($OutputJsonPath)) {
    Set-Content -Path $OutputJsonPath -Value $json -Encoding utf8
}
Write-Output $json
if ($status -eq "fail") {
    exit 1
}
exit 0
