# Security Policy

## Supported Versions

| Version | Supported |
|---|---|
| `1.0.x` (Windows x64 Sidecar) | Active development / supported upon release |
| `< 1.0.0` | Not supported |

## Reporting a Vulnerability

**Please do NOT open a public GitHub issue for suspected security vulnerabilities.**

Use **GitHub Private Vulnerability Reporting** directly on this repository:

1. Navigate to the **Security** tab of `fatih1enes/NetPulse`.
2. Click **Advisories** → **Report a vulnerability**.
3. Provide:
   - Affected component (`engine-go`, `app-flutter`, `contracts`, build/packaging scripts) and version/commit.
   - Minimal reproduction steps or proof of concept.
   - Expected security boundary vs. observed behavior.
   - Any sanitized logs or packet captures (never include real credentials, raw SSIDs, or personal MAC/IP histories).

### Response Targets
- Initial acknowledgment: within **72 hours**.
- Triage and severity assessment: within **7 days**.
- Coordinated disclosure: a fix and advisory will be published before public technical details are shared.

## Security Architecture & Threat Model Summary

NetPulse is designed as a **local-first, zero-cloud, zero-telemetry** diagnostic and discovery tool. Key security boundaries that are treated as hard invariants (and eligible for security reports if bypassed):

1. **Hardened Loopback IPC (`127.0.0.1:0`):**
   - Ephemeral loopback binding only; never binds `0.0.0.0` or external interfaces in v1.0.
   - A 256-bit random per-session Bearer token is passed strictly via `stdin` JSON handshake (never CLI arguments or environment variables, and redacted from structured `stderr` logs).
   - Requests with browser `Origin` / `Sec-Fetch-*` headers, query-string tokens, or mismatched `Host` headers are rejected (`401`/`403`).
   - Single-instance locking (`Global\` mutex + `LockFileEx` fallback on Windows) prevents conflicting engine instances; parent termination cleanly shuts down the sidecar via `stdin` EOF.

2. **Network Safety, SSRF & Parser Hardening:**
   - No password guessing, brute-force authentication, packet injection, ARP spoofing, or deauthentication.
   - Layer-1 camera auditing reads **protocol headers only** (HTTP/RTSP `Server` / `WWW-Authenticate`); arbitrary HTTP response bodies are discarded.
   - Discovery and camera-audit HTTP/XML parsers enforce on-link RFC1918 / link-local IP-literal allowlists, disable HTTP redirects and system proxies, reject XML DTD/XXE entities, cap XML depth/size, and are covered by Go fuzz tests.
   - Active scanning requires explicit approval on subnets larger than `/24` and a secondary high-risk confirmation on `/20+`, `full` + `fast_lan`, or off-link `custom_cidr` ranges. Limited broadcast WoL (`255.255.255.255`) and blind IPv6 `/64` or `ff02::1` sweeps are forbidden.

3. **Local Data & Privacy:**
   - All state is stored locally in `%LOCALAPPDATA%\NetPulse\netpulse.db` (SQLite WAL mode) with a per-installation 32-byte random `ssid_hmac` key (raw SSIDs are never stored or logged).
   - NetPulse does not collect GPS/location coordinates and does not send analytics or network inventories to any remote server.

## Responsible Use

NetPulse is intended strictly for networks you own or have explicit authorization to audit. Users are responsible for complying with applicable laws and organizational network policies.
