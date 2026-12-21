# Contributing to NetPulse

Thank you for your interest in contributing to **NetPulse**! NetPulse is licensed under the [Apache License 2.0](LICENSE).

## Core Engineering Principles

Before opening a pull request, please review the non-negotiable standards that govern this codebase:

1. **Local-First & Zero Telemetry:** No cloud accounts, no analytics, no remote phone-home.
2. **Scientific Honesty & Anti-Shortcut:**
   - Never return fabricated IPs, MACs, SSIDs, or sentinel placeholders (`UNKNOWN_SSID`, `02:00:00:00:00:00`, etc.) at runtime; return `null` when unavailable.
   - Never display uncalibrated probability/percentage scores for camera detection (`calibrated_confidence` stays `null` until validated against a real labeled multi-vendor dataset).
   - Never claim a phone magnetometer detects hidden cameras or RF emissions.
   - Gate tests must never pass via `t.Skip()`, empty stubs, or `// TODO`.
3. **Zero External RF Hardware:** ESP32, nRF24, CC1101, HackRF/SDR, and external dongles are out of scope.
4. **Permissive Runtime Licenses Only:** Runtime dependencies linked into the distributed binaries must remain permissive (`MIT`, `BSD`, `Apache-2.0`, `ISC`). Do not bundle `GPL`/`NPSL` binaries (e.g. Nmap) or copy code from GPL-licensed network tools.
5. **Single-Source OpenAPI 3.1 Contract:** All REST endpoints and schemas live in [`contracts/openapi.yaml`](contracts/openapi.yaml) with embedded JSON Schema 2020-12 types (`type: ["string", "null"]`, never `nullable: true`). No Node.js tooling is added to CI.

## Repository Layout

- `engine-go/` — Go local discovery, diagnostics, reconciliation, SQLite storage, and sidecar HTTP/SSE API (`CGO_ENABLED=0` for release builds).
- `app-flutter/` — Flutter desktop (and upcoming Android Mod A) client using `flutter_riverpod`, `go_router`, and `dio`.
- `contracts/` — Normative OpenAPI 3.1 contract (`openapi.yaml`).
- `data/` — Rule engine configuration (`fingerprint_rules.json`) and locally built `ieee_prefixes.db` (ignored by git).
- `fixtures/` — Deterministic golden datasets and protocol simulators.
- `scripts/` — Python validation/OUI scripts and Windows dev/release PowerShell helpers.

## Local Development & Verification

### Prerequisites
- **Go** `1.27.5` (`CGO_ENABLED=0` for release; 64-bit MinGW-w64 + `CGO_ENABLED=1` for `-race` tests on Windows)
- **Flutter** `3.50.3` / **Dart** `3.14.3`
- **Python** `3.13+` (`python -m pip install -r scripts/requirements.txt`)

### Required Checks Before Opening a PR

```powershell
# 1. OpenAPI 3.1 contract & golden dataset validation
python scripts/validate_openapi.py
python scripts/validate_golden.py
python -m unittest discover -s scripts -p "test_oui_db.py" -v

# 2. Go vet, release build + PE import check, and unit/race tests
cd engine-go
go vet -unsafeptr ./...
$env:CGO_ENABLED="0"; go test -count=1 ./...
# With 64-bit MinGW-w64 on PATH:
$env:CGO_ENABLED="1"; go test -race -count=1 ./...

# 3. Flutter static analysis and tests
cd ..\app-flutter
flutter analyze
flutter test --timeout 30s
```

If you modify `contracts/openapi.yaml`, regenerate both Go and Dart bindings and confirm zero drift:

```powershell
cd engine-go
oapi-codegen -config oapi-codegen.yaml ../contracts/openapi.yaml

cd ..\app-flutter
dart run swagger_parser -f swagger_parser.yaml
dart run swagger_parser --check -f swagger_parser.yaml
```

## Helping Calibrate Camera Detection

One of the highest-impact contributions you can make is submitting **anonymized** HTTP/RTSP/ONVIF header captures (cameras/NVRs and non-camera negative devices such as routers, printers, NAS, smart TVs, or VLC/GStreamer streams) using the **Camera Fixture / False Positive** issue template. Please never upload real MAC addresses, public IPs, SSIDs, or credentials.

## Pull Request Guidelines

- Keep commits focused and atomic.
- Include unit or widget tests for every behavior change.
- Do not open public issues for security vulnerabilities — see [SECURITY.md](SECURITY.md).
- By submitting a contribution, you agree that it is licensed under the [Apache License 2.0](LICENSE).
