# Changelog

All notable changes to **NetPulse** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.1] - 2026-12-30

### Changed
- Each start now deletes events, observations, scan runs and camera findings older than 30 days, and unknown, unnamed random-MAC devices not seen for 7 days. Backup files are kept. Previously this only happened through the manual clean-up.
- Clean-up never removes a device that has a custom name.

### Fixed
- Devices that leave a small network now reach `offline` after 3 missed scans. The >30% bulk-flap suppression still silences the round in which the drop happens, but no longer freezes the missed-scan counter.
- Passive, sample, own `/24`, custom-range and cancelled scans no longer mark devices they did not probe as `stale` / `offline`.
- Returning devices emit `device_joined`.
- A reassigned DHCP address no longer raises a critical `mac_conflict` on every scan. The event now requires another device to have held the address within the last 10 minutes without having moved elsewhere.
- Devices with several addresses no longer raise false `ip_changed` events.
- Evidence found on a device's IPv4 address (services, open ports, ONVIF, mDNS, SSDP) is no longer hidden from the device list and the camera audit when its IPv6 address also answers.
- Scans record which of TCP 80, 443 and 554 are open on every probed device, including devices that answer ping.
- The "Proxy ARP / Extender" label now stops MAC conflict alerts for the labeled device, and `mac_conflict` events name both MAC addresses.
- "Mute alerts" now works: a muted device no longer raises events, while its status keeps updating. Merging devices also keeps the "Proxy ARP / Extender" label.
- A custom device name can be cleared again, and closing the rename or gateway approval dialog no longer causes an internal error.
- Theme and language are remembered between runs.

## [1.0.0] - 2026-12-22

### Added
- **Hardened Go Sidecar Engine (`engine-go/`):**
  - `CGO_ENABLED=0` Windows x64 binary with automated `debug/pe` MinGW DLL prohibition check and embedded Windows PE version metadata.
  - Ephemeral loopback API (`127.0.0.1:0`), 256-bit `stdin`-only session Bearer token, `Origin`/`Sec-Fetch-*` rejection, single-instance locking, and clean `stdin` EOF shutdown.
  - Progressive, rate-limited LAN discovery (`GetIpNetTable2`, bounded `SendARP`, ICMP/TCP probing, passive Windows 11 24H2+ `wlanapi` status handling) with `/24` explicit approval and `/20+` / `fast_lan` high-risk guardrails.
  - Live IEEE MA-L/MA-M/MA-S OUI SQLite database builder (`scripts/build_oui_db.py`) supporting 36/28/24-bit prefix lookup.
  - SQLite WAL storage with `query_only` reader pool, forward schema migrations (`v1`→`v3`), native SQLite Online Backup API (`DELETE` journal mode), per-installation 32-byte random `ssid_hmac` key, retention preview/purge, and JSON export.
  - Transactional data management and privacy cleanup endpoints (`DELETE /devices/{device_id}` protecting `known` and merge-referenced records, `DELETE /networks/{network_id}` with active-network protection unless `allow_active=true`, `POST /storage/cleanup-stale-devices`, and `POST /storage/reset` with optional backup/export file deletion and basename-only reporting), each followed by `PRAGMA wal_checkpoint(TRUNCATE)`.
  - Monotonic `seq` + `snapshot_seq` SSE event stream with `410 Gone` / `resync_required` recovery, 3-scan hysteresis (`stale`→`offline`), >30% bulk-flap suppression, and irreversible root-flattened device merging.
- **Diagnostics & Layer-1 Camera Audit:**
  - Cancellable, live-progress Ping (with P50/P95/jitter), Traceroute (`icmp_ttl`), multi-resolver DNS & DNSSEC (`DO=1` + negative `SERVFAIL`), active on-link TCP port scan, and subnet-directed Wake-on-LAN.
  - SSRF/XXE-hardened Layer-1 camera audit with all 5 contract layers active (`mdns`, `ssdp`, `onvif`, `port_probe` incl. `37777`/`34567`, and `http_rtsp_banner`; zero password attempts; `calibrated_confidence: null` until real multi-vendor calibration).
  - Bounded parallel post-scan enrichment (`rDNS` PTR, pure-Go `NBNS` UDP 137, `mDNS`, `SSDP` + SSRF-safe UPnP XML, `ONVIF WS-Discovery`), persisting metadata, deterministic device categories, `services[]`, `open_ports[]`, and `latest_measurement` in `device_observations`.
- **Flutter Windows Desktop Client (`app-flutter/`):**
  - Auto-starting sidecar lifecycle with clean already-running and error diagnostics.
  - Material 3 Light / Dark / System theme support (one-click AppBar brightness toggle + Settings `System / Light / Dark` selector) and complete English / Turkish (`flutter_localizations` + `gen-l10n`) localization across all screens, collapsible `SectionGuide` panels, searchable network glossary, advanced scan dialog, error helpers, singular/plural status bar (`1 event` / `N events`), and mandatory honesty notices.
  - 7 desktop views (Overview with 1-line summary, Networks with delete confirmation, Devices + Device Detail, Events, Camera Audit with "No camera indicators observed" note, Diagnostics, Capabilities/Settings with 4-action Data & Privacy Cleanup controls).
  - Crowded-network Devices inventory redesign: `SegmentedButton` scope toggle (`Active network` / `All networks`), single mutually-exclusive counted quick filter row (`All`, `Online`, `Known`, `Branded`, `Private-address`, `Stale / Offline`), counted `Category` dropdown (`Uncategorized` and deterministic `Possible network gear` hint filter), `Clear filters` button, numeric IPv4 / Last Seen / Status sorting + `Known first` pin, dismissible private-address helper banner (`>5`), inline `Known` / `Rename` actions, last-4-hex MAC search, RFC 4180 formula-safe CSV export, and one-tap Device Detail → Ping/Port Scan/Traceroute/Camera Audit/WoL shortcuts.
  - Custom NetPulse Windows icon and window title, simplified end-user status bar (internal `snapshot_seq` and `Resync:` counters hidden).
- **Contract, Governance & Release Automation:**
  - Single-source OpenAPI 3.1 contract (`contracts/openapi.yaml`, 26 paths / 61 schemas) with deterministic `oapi-codegen` (Go) and `swagger_parser` (Dart) zero-drift CI gates.
  - `Apache-2.0` `LICENSE`, `SECURITY.md`, `CONTRIBUTING.md`, GitHub Issue Forms (including anonymized camera fixture contributions), bilingual `README.md` (EN) + `README.tr.md` (TR), parked `ci-android-gate.yml` (`paths: ["app-flutter/android/**"]` + `workflow_dispatch`, bash `pipefail` SIGPIPE fix), deterministic Linux CI SSE overflow & portscan tests, and automated tag-triggered `.github/workflows/release.yml` with build provenance attestations.

### Known v1.0 Scope & Deferred Items
- Portable Windows x64 package is currently **unsigned** (SignPath Foundation signing and Winget/Scoop manifests are scheduled post-v1.0).
- Android Mode A (Track B), Windows Service + passive continuous background monitoring (`v1.1a`), and full Linux `netlink` discovery (`v2.0`) remain on the roadmap.
