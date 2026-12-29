# NetPulse

**English** | [Türkçe](README.tr.md)

[![CI Tier 1 - Fast PR Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-fast-pr.yml)
[![CI Tier 2 - Windows Gate](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml/badge.svg)](https://github.com/fatih1enes/NetPulse/actions/workflows/ci-windows-gate.yml)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

**See which devices are on your network, what they are, and whether anything looks out of place.**

NetPulse is a free, open-source Windows app. You start a scan, and it lists the phones, computers, TVs, cameras and other devices it finds on your network. Everything stays on your computer: no account, no cloud, no telemetry, and no extra drivers to install.

**[⬇ Download for Windows](https://github.com/fatih1enes/NetPulse/releases/latest)** · unzip and run `netpulse_app.exe` ([details](#installation--running-windows-x64-portable))

### What you can do with it
- **See your devices:** name, IP address, manufacturer, and common open ports. Give devices your own names and mark the ones you know.
- **Spot changes between scans:** new unknown devices, devices that left, and address conflicts appear in an event list.
- **Look for network cameras:** checks connected devices for signs of a camera and shows the evidence behind each result. It cannot find cameras that are not on your network.
- **Troubleshoot:** ping, traceroute, DNS, port scan, and Wake-on-LAN in one place.
- **Use it your way:** English and Turkish, light and dark themes, CSV and JSON export.

> Only scan networks you own or have permission to scan.
>
> The app is not code-signed yet, so Windows SmartScreen may show a warning the first time you run it.

---

## Screenshots

| Overview | Device Inventory |
| :---: | :---: |
| ![NetPulse Overview](docs/images/overview.png) | ![NetPulse Device Inventory](docs/images/devices.png) |

| Diagnostics (Ping) | Camera & Environment Audit (Live) |
| :---: | :---: |
| ![NetPulse Diagnostics Ping](docs/images/diagnostics.png) | ![NetPulse Camera Audit](docs/images/camera-audit.png) |

<sub>*Personal hostnames and short MAC discriminators in the Device Inventory screenshot have been masked for privacy.*</sub>

---

## What NetPulse Explicitly Does NOT Do (Scientific Honesty & Limits)

- **Zero external RF/SDR hardware:** ESP32, nRF24, CC1101, HackRF/SDR, and external dongles are out of scope.
- **No brute-force or credential testing:** Never tries default passwords or unauthorized logins.
- **Cannot detect offline / SD-card-only cameras:** Devices not connected to the network cannot be discovered over LAN protocols.
- **No uncalibrated probability percentages:** Until evaluated against a real multi-vendor labeled dataset (`>= 3` camera/NVR vendors and `>= 5` negative device classes), `calibrated_confidence` stays `null` and heuristic scores are never presented as `%` certainty.
- **No magnetometer "hidden camera" claims:** Compass/magnetometer readings are never presented as RF or hidden-camera detectors.
- **Client isolation transparency:** On guest Wi-Fi, AP-isolated networks, or segmented VLANs, peer devices may be invisible (`0 devices found ≠ empty network`).
- **Hard network safety red lines:** Limited broadcast WoL (`255.255.255.255`) and blind IPv6 `/64` or `ff02::1` sweeps are forbidden. Use NetPulse strictly on networks you own or have permission to audit.

---

## Technical Highlights

- **Progressive, Safe LAN Discovery:** Discovers IPv4/IPv6 neighbors (`GetIpNetTable2` / bounded `SendARP`), performs ICMP/TCP reachability probes, resolves hardware vendors via a local 36/28/24-bit IEEE OUI SQLite database (`MA-L`/`MA-M`/`MA-S`), and runs bounded parallel enrichment (`rDNS` PTR, pure-Go `NBNS` UDP 137, `mDNS`, `SSDP` + SSRF-safe UPnP XML, and `ONVIF WS-Discovery`) to populate hostnames, services, open ports, and deterministic device categories. Enforces explicit approval on subnets larger than `/24` and a secondary high-risk confirmation on `/20+`, `full` + `fast_lan`, or off-link `custom_cidr` ranges (`passive_only`, `own_24`, `sample`, `full` capped at `/16`, `custom_cidr`; `gentle`/`balanced`/`fast_lan` profiles).
- **Network Diagnostics Center:** Live-progress, immediately cancellable **Ping** (P50/P95/jitter), **Traceroute** (`icmp_ttl`), multi-resolver **DNS & DNSSEC** (`DO=1` + negative `SERVFAIL` check), active on-link **TCP Port Scan**, and subnet-directed **Wake-on-LAN** — launchable in one click from any device detail page.
- **Evidence-Based Layer-1 Camera Audit:** All 5 Layer-1 LAN layers are wired (`mdns`, `ssdp`, `onvif`, `port_probe` incl. `37777`/`34567`, and `http_rtsp_banner` — HTTP/RTSP `Server` and `WWW-Authenticate` headers only; response bodies are never read and passwords are never attempted) paired with IEEE OUI and deterministic rules (`data/fingerprint_rules.json`).
- **Desktop Polish & Privacy Controls:** Material 3 **Light / Dark / System** themes, **English / Turkish (`l10n`)** switching, numeric IPv4 sorting, category icons/filters, formula-safe RFC 4180 **CSV export**, monotonic `seq` + `snapshot_seq` event stream with `410 Gone` / `resync_required` recovery, retention preview, one-click JSON export, and WAL-truncate cleanup.

---

## Supported Platforms

| Platform | Status |
|---|---|
| **Windows 11 (x64)** | Supported |
| **Windows 10 22H2 (x64)** | Best effort |
| **Android, Linux** | Not planned at the moment |
| **macOS, iOS** | Out of scope |

The repository still contains early Android and Linux groundwork, but neither is a working app.

---

## Architecture Overview

- **Go Local Engine (`engine-go/`):** Single `CGO_ENABLED=0` Windows sidecar binary (`127.0.0.1:0` ephemeral loopback, 256-bit `stdin`-only session Bearer token, `Origin`/`Sec-Fetch-*` and query-token rejection, single-instance lock, clean `stdin` EOF shutdown, `debug/pe` verified zero MinGW DLL imports).
- **Single-Source OpenAPI 3.1 Contract (`contracts/openapi.yaml`):** Embedded JSON Schema 2020-12 (`type: ["string", "null"]`, zero `nullable: true`) with deterministic zero-drift codegen for Go (`oapi-codegen`) and Dart (`swagger_parser`), validated in Python without Node.js.
- **Flutter Desktop Client (`app-flutter/`):** `flutter_riverpod` state management, `go_router` navigation, auto-starting sidecar lifecycle, Material 3 Light/Dark/System themes, EN/TR `flutter_localizations`, collapsible single `SectionGuide` per view, searchable glossary, and live cancellable activity cards.
- **SQLite Storage:** Single WAL writer + `query_only` reader pool via `modernc.org/sqlite`, forward migrations with pre-migration native Online Backup API (`DELETE` journal mode), and a per-installation 32-byte random `ssid_hmac` key (raw SSIDs are never persisted).

---

## Installation & Running (Windows x64 Portable)

### Requirements
- **OS:** Windows 11 (x64, full support) or Windows 10 22H2+ (x64, best-effort).
- **Runtime DLLs:** `netpulse_app.exe` depends on `MSVCP140.dll`, `VCRUNTIME140.dll`, and `VCRUNTIME140_1.dll`. Most Windows machines already have these; if Windows reports a missing DLL, install Microsoft's official **Microsoft Visual C++ 2015–2022 Redistributable (x64)**.
- **Code Signing & SmartScreen:** Portable v1.0 packages are currently **unsigned** (open-source code signing via SignPath Foundation is planned post-v1.0). Before extracting the `.zip`, you can right-click → **Properties → Unblock**, or choose **More info → Run anyway** on the Windows SmartScreen prompt.

### Download & Verify Integrity
1. Download `NetPulse-v<version>-windows-x64.zip` and `NetPulse-v<version>-windows-x64.zip.sha256` from [GitHub Releases](https://github.com/fatih1enes/NetPulse/releases) or build from source below.
2. Verify the SHA-256 checksum:

```powershell
# Windows PowerShell
$expected = (Get-Content .\NetPulse-v1.0.1-windows-x64.zip.sha256).Split(' ')[0].Trim().ToLowerInvariant()
$actual = (Get-FileHash .\NetPulse-v1.0.1-windows-x64.zip -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -eq $expected) { "SHA256 OK" } else { throw "SHA256 MISMATCH" }
```

```bash
# Linux / macOS / Git Bash (POSIX)
sha256sum -c NetPulse-v1.0.1-windows-x64.zip.sha256
```

3. Extract the `.zip`, open the **`NetPulse-v1.0.1-windows-x64\`** folder, and run **`netpulse_app.exe`** (`netpulse-engine.exe` and `ieee_prefixes.db` must remain in the same folder).

### Local Data Location & Uninstall
- NetPulse stores its SQLite database and migration backups under **`%LOCALAPPDATA%\NetPulse\`** (`netpulse.db`, `preferences.json` and `backups\`); it never writes state into the portable application folder.
- On each start it deletes history older than 30 days and unknown, unnamed random-MAC devices not seen for 7 days. Export first if you want to keep them; backups are not touched.
- To uninstall: close NetPulse, delete the extracted portable folder, and optionally remove local history:

```powershell
Remove-Item -Path "$env:LOCALAPPDATA\NetPulse" -Recurse -Force
```

---

## Building from Source & Verification

### Build the Portable Windows Release Package (`.zip`)
The live `data\ieee_prefixes.db` database is intentionally excluded from git to keep the repository lean. Build it from official IEEE CSV registries before packaging:

```powershell
python -m pip install -r scripts\requirements.txt
python scripts\build_oui_db.py --fetch-live --output data\ieee_prefixes.db
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package_windows_release.ps1
```

Outputs are written to `dist\NetPulse-v1.0.1-windows-x64.zip` and LF-terminated `dist\NetPulse-v1.0.1-windows-x64.zip.sha256`, followed by an automated extracted `--sidecar` + `ieee_live` smoke test in a temporary path containing Unicode characters and spaces.

### Developer Quick Launch (`Debug\`)
```powershell
.\scripts\launch_dev.cmd
# or force rebuild:
.\scripts\launch_dev.cmd --rebuild
```

To rebuild and copy only the Go engine into Flutter's `Debug\` directory:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_desktop_dev.ps1
```

### Verification Commands
```powershell
# Contract & golden dataset checks
python scripts\validate_openapi.py
python scripts\validate_golden.py
python -m unittest discover -s scripts -p "test_oui_db.py" -v

# Go engine (CGO_ENABLED=0 for release; 64-bit MinGW-w64 + CGO_ENABLED=1 for -race)
cd engine-go
go vet -unsafeptr ./...
$env:CGO_ENABLED="0"; go test -count=1 ./...
$env:CGO_ENABLED="1"; go test -race -count=1 ./...

# Flutter static analysis & tests
cd ..\app-flutter
flutter analyze
flutter test --timeout 30s

# Optional real /24 network smoke test
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\smoke_test.ps1
```

---

## License & Third-Party Notices

NetPulse is licensed under the **[Apache License 2.0](LICENSE)**.

Third-party runtime/build dependency notices and IEEE Registration Authority OUI (`MA-L`/`MA-M`/`MA-S`) attribution/raw-CSV distribution notes are documented in **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)**.

## Documentation
- [Turkish README (`README.tr.md`)](README.tr.md)
- [Security Policy (`SECURITY.md`)](SECURITY.md)
- [Contributing Guide (`CONTRIBUTING.md`)](CONTRIBUTING.md)
- [Changelog (`CHANGELOG.md`)](CHANGELOG.md)
- [Roadmap (`docs/ROADMAP.md`)](docs/ROADMAP.md)
- [Product & UX Principles (`docs/UX_PRINCIPLES.md`)](docs/UX_PRINCIPLES.md)
- [Technical Spike Reports (`docs/spikes/`)](docs/spikes/README.md)
- [Third-Party Notices (`THIRD_PARTY_NOTICES.md`)](THIRD_PARTY_NOTICES.md)
