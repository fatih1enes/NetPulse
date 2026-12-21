# Changelog

All notable changes to **NetPulse** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased] — v1.0.0 Preparation (Windows x64 Desktop Sidecar)

### Added
- **Hardened Go Sidecar Engine (`engine-go/`):**
  - `CGO_ENABLED=0` Windows x64 binary with automated `debug/pe` MinGW DLL prohibition check and embedded Windows PE version metadata.
  - Ephemeral loopback API (`127.0.0.1:0`), 256-bit `stdin`-only session Bearer token, `Origin`/`Sec-Fetch-*` rejection, single-instance locking, and clean `stdin` EOF shutdown.
  - Progressive, rate-limited LAN discovery (`GetIpNetTable2`, bounded `SendARP`, ICMP/TCP probing, passive Windows 11 24H2+ `wlanapi` status handling) with `/24` explicit approval and `/20+` / `fast_lan` high-risk guardrails.
  - Live IEEE MA-L/MA-M/MA-S OUI SQLite database builder (`scripts/build_oui_db.py`) supporting 36/28/24-bit prefix lookup.
  - SQLite WAL storage with `query_only` reader pool, forward schema migrations (`v1`→`v3`), native SQLite Online Backup API (`DELETE` journal mode), per-installation 32-byte random `ssid_hmac` key, retention preview/purge, and JSON export.
  - Monotonic `seq` + `snapshot_seq` SSE event stream with `410 Gone` / `resync_required` recovery, 3-scan hysteresis (`stale`→`offline`), >30% bulk-flap suppression, and irreversible root-flattened device merging.
- **Diagnostics & Layer-1 Camera Audit:**
  - Cancellable, live-progress Ping (with P50/P95/jitter), Traceroute (`icmp_ttl`), multi-resolver DNS & DNSSEC (`DO=1` + negative `SERVFAIL`), active on-link TCP port scan, and subnet-directed Wake-on-LAN.
  - SSRF/XXE-hardened Layer-1 camera audit with all 5 contract layers active (`mdns`, `ssdp`, `onvif`, `port_probe` incl. `37777`/`34567`, and `http_rtsp_banner`; zero password attempts; `calibrated_confidence: null` until real multi-vendor calibration).
  - Bounded parallel post-scan enrichment (`rDNS` PTR, pure-Go `NBNS` UDP 137, `mDNS`, `SSDP` + SSRF-safe UPnP XML, `ONVIF WS-Discovery`), persisting metadata, deterministic device categories, `services[]`, `open_ports[]`, and `latest_measurement` in `device_observations`.
- **Flutter Windows Desktop Client (`app-flutter/`):**
  - Auto-starting sidecar lifecycle with clean already-running and error diagnostics.
  - Material 3 Light / Dark / System theme switcher and built-in English / Turkish (`flutter_localizations` + `gen-l10n`) localization preserving mandatory honesty notices in both languages.
  - 7 desktop views (Overview, Networks, Devices + Device Detail, Events, Camera Audit, Diagnostics, Capabilities/Settings) with collapsible `SectionGuide` panels, searchable network glossary, separated 1-click quick scan vs. advanced scan dialog, custom device name display/search, numeric IPv4 sorting, category icons/filters, RFC 4180 formula-safe CSV export, one-tap Device Detail → Ping/Port Scan/Traceroute/Camera Audit/WoL shortcuts, and custom NetPulse Windows icon and title.
- **Contract, Governance & Release Automation:**
  - Single-source OpenAPI 3.1 contract (`contracts/openapi.yaml`) with deterministic `oapi-codegen` (Go) and `swagger_parser` (Dart) zero-drift CI gates.
  - `Apache-2.0` `LICENSE`, `SECURITY.md`, `CONTRIBUTING.md`, GitHub Issue Forms (including anonymized camera fixture contributions), bilingual `README.md` (EN) + `README.tr.md` (TR), parked `ci-android-gate.yml` (`paths: ["app-flutter/android/**"]` + `workflow_dispatch`, bash `pipefail` SIGPIPE fix), and automated tag-triggered `.github/workflows/release.yml` with build provenance attestations.

### Known v1.0 Scope & Deferred Items
- Portable Windows x64 package is currently **unsigned** (SignPath Foundation signing and Winget/Scoop manifests are scheduled post-v1.0).
- Android Mode A (Track B), Windows Service + passive continuous background monitoring (`v1.1a`), and full Linux `netlink` discovery (`v2.0`) remain on the roadmap.
