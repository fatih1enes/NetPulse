#!/usr/bin/env python3
"""Deterministic builder and lookup helper for IEEE MA-L / MA-M / MA-S SQLite DB.

Modes:
  --input-dir DIR   Read local oui.csv, mam.csv, mas.csv (offline / PR CI / golden tests).
  --fetch-live      Fetch official IEEE CSV registries (manual or weekly cron only).

Never modifies an existing output DB on failure: builds into a temp file in the
destination directory, validates schema & minimum row thresholds, then atomically replaces.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import io
import os
import pathlib
import re
import sqlite3
import sys
import tempfile
import time
import urllib.error
import urllib.request
from typing import Iterable

IEEE_URLS: dict[str, str] = {
    "mal": "https://standards-oui.ieee.org/oui/oui.csv",
    "mam": "https://standards-oui.ieee.org/oui28/mam.csv",
    "mas": "https://standards-oui.ieee.org/oui36/oui36.csv",
}

LOCAL_FILES: dict[str, str] = {
    "mal": "oui.csv",
    "mam": "mam.csv",
    "mas": "mas.csv",
}

EXPECTED_HEX_LEN: dict[str, int] = {
    "mal": 6,   # 24-bit MA-L
    "mam": 7,   # 28-bit MA-M
    "mas": 9,   # 36-bit MA-S
}

DEFAULT_LIVE_MIN_ROWS: dict[str, int] = {
    "mal": 25000,
    "mam": 3000,
    "mas": 3000,
}

SCHEMA_SQL = """
CREATE TABLE prefixes (
    prefix_hex TEXT NOT NULL,
    prefix_bits INTEGER NOT NULL CHECK (prefix_bits IN (24, 28, 36)),
    registry TEXT NOT NULL CHECK (registry IN ('mal', 'mam', 'mas')),
    organization TEXT NOT NULL,
    PRIMARY KEY (prefix_bits, prefix_hex)
);
CREATE INDEX idx_prefixes_lookup ON prefixes (prefix_hex);
CREATE TABLE metadata (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"""

BITS_BY_REGISTRY = {"mal": 24, "mam": 28, "mas": 36}
HEX_RE = re.compile(r"^[0-9A-F]+$")
MAC_CLEAN_RE = re.compile(r"[^0-9A-Fa-f]")


def normalize_mac(mac: str) -> str | None:
    """Return 12 uppercase hex chars for a valid unicast MAC, or None."""
    cleaned = MAC_CLEAN_RE.sub("", mac).upper()
    if len(cleaned) != 12 or not HEX_RE.match(cleaned):
        return None
    return cleaned


def is_locally_administered_or_multicast(mac_hex12: str) -> bool:
    """Check IEEE 802 first-octet I/G (multicast, bit 0) and U/L (LAA, bit 1)."""
    first_octet = int(mac_hex12[:2], 16)
    return bool(first_octet & 0x03)


def lookup_vendor(conn: sqlite3.Connection, mac: str) -> str | None:
    """Longest-prefix lookup: MA-S (36) -> MA-M (28) -> MA-L (24).

    Returns None for invalid MACs, multicast MACs, or locally administered MACs.
    """
    cleaned = normalize_mac(mac)
    if cleaned is None or is_locally_administered_or_multicast(cleaned):
        return None
    for bits, length in ((36, 9), (28, 7), (24, 6)):
        row = conn.execute(
            "SELECT organization FROM prefixes WHERE prefix_bits = ? AND prefix_hex = ?",
            (bits, cleaned[:length]),
        ).fetchone()
        if row is not None:
            return str(row[0])
    return None


def parse_ieee_csv(registry: str, raw_bytes: bytes) -> list[tuple[str, int, str, str]]:
    """Parse IEEE CSV bytes into sorted unique (prefix_hex, prefix_bits, registry, org) rows."""
    text = raw_bytes.decode("utf-8-sig")
    reader = csv.DictReader(io.StringIO(text))
    if not reader.fieldnames:
        raise ValueError(f"{registry}: empty CSV header")
    fields = {f.strip(): f for f in reader.fieldnames}
    assign_col = fields.get("Assignment")
    org_col = fields.get("Organization Name")
    if not assign_col or not org_col:
        raise ValueError(
            f"{registry}: missing required columns 'Assignment'/'Organization Name'; got {reader.fieldnames}"
        )

    expected_len = EXPECTED_HEX_LEN[registry]
    prefix_bits = BITS_BY_REGISTRY[registry]
    dedup: dict[str, str] = {}
    for row in reader:
        raw_prefix = (row.get(assign_col) or "").strip().upper().replace("-", "").replace(":", "")
        org = " ".join((row.get(org_col) or "").strip().split())
        if not raw_prefix or not org:
            continue
        if len(raw_prefix) != expected_len or not HEX_RE.match(raw_prefix):
            raise ValueError(f"{registry}: invalid prefix {raw_prefix!r} (expected {expected_len} hex chars)")
        dedup[raw_prefix] = org

    return [(prefix, prefix_bits, registry, dedup[prefix]) for prefix in sorted(dedup)]


def fetch_csv_bytes(
    url: str,
    timeout_s: float,
    retries: int = 3,
    backoff_s: float = 3.0,
) -> bytes:
    """Fetch a single IEEE CSV with retries on transient network/5xx errors.

    Never retries HTTP 418/429 or other 4xx responses.
    """
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "NetPulse-OUI-Builder/1.0 (+https://github.com/fatih1enes/NetPulse)",
            "Accept": "text/csv,text/plain,*/*",
        },
    )
    attempts = max(1, retries + 1)
    for attempt in range(1, attempts + 1):
        try:
            with urllib.request.urlopen(req, timeout=timeout_s) as resp:
                status = getattr(resp, "status", 200)
                if status in (418, 429):
                    raise RuntimeError(f"IEEE rate-limit/bot response HTTP {status} from {url}")
                if status != 200:
                    raise RuntimeError(f"Unexpected HTTP {status} from {url}")
                return resp.read()
        except urllib.error.HTTPError as exc:
            if exc.code in (418, 429):
                raise RuntimeError(f"IEEE rate-limit/bot response HTTP {exc.code} from {url}") from exc
            if exc.code >= 500 and attempt < attempts:
                wait = backoff_s * (2 ** (attempt - 1))
                print(
                    f"WARN: HTTP {exc.code} fetching {url} (attempt {attempt}/{attempts}); retrying in {wait:.1f}s",
                    file=sys.stderr,
                )
                time.sleep(wait)
                continue
            raise RuntimeError(f"HTTP error {exc.code} fetching {url}: {exc.reason}") from exc
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            if attempt < attempts:
                wait = backoff_s * (2 ** (attempt - 1))
                print(
                    f"WARN: transient error fetching {url} (attempt {attempt}/{attempts}): {exc}; retrying in {wait:.1f}s",
                    file=sys.stderr,
                )
                time.sleep(wait)
                continue
            raise
    raise RuntimeError(f"Failed to fetch {url} after {attempts} attempts")


def canonical_sha256(rows_by_registry: dict[str, list[tuple[str, int, str, str]]]) -> str:
    """Compute deterministic SHA-256 across canonical parsed prefix rows."""
    h = hashlib.sha256()
    for reg in ("mas", "mam", "mal"):
        for prefix, bits, registry, org in rows_by_registry[reg]:
            h.update(f"{registry}|{bits}|{prefix}|{org}\n".encode("utf-8"))
    return h.hexdigest()


def build_sqlite_db(
    output_path: pathlib.Path,
    rows_by_registry: dict[str, list[tuple[str, int, str, str]]],
    source: str,
    updated_at: str,
    min_rows: dict[str, int],
) -> dict[str, int | str]:
    """Build and validate SQLite DB atomically via temp file + os.replace."""
    counts = {reg: len(rows_by_registry[reg]) for reg in ("mal", "mam", "mas")}
    for reg in ("mal", "mam", "mas"):
        if counts[reg] < min_rows[reg]:
            raise ValueError(
                f"Registry {reg} row count {counts[reg]} is below minimum threshold {min_rows[reg]}"
            )

    digest = canonical_sha256(rows_by_registry)
    output_path.parent.mkdir(parents=True, exist_ok=True)

    fd, tmp_name = tempfile.mkstemp(prefix=".oui_build_", suffix=".db", dir=str(output_path.parent))
    os.close(fd)
    tmp_path = pathlib.Path(tmp_name)
    try:
        conn = sqlite3.connect(tmp_path)
        try:
            conn.executescript(SCHEMA_SQL)
            all_rows: Iterable[tuple[str, int, str, str]] = (
                row for reg in ("mas", "mam", "mal") for row in rows_by_registry[reg]
            )
            conn.executemany(
                "INSERT INTO prefixes (prefix_hex, prefix_bits, registry, organization) VALUES (?, ?, ?, ?)",
                all_rows,
            )
            meta = {
                "schema_version": "1",
                "source": source,
                "updated_at": updated_at,
                "sha256": digest,
                "mal_rows": str(counts["mal"]),
                "mam_rows": str(counts["mam"]),
                "mas_rows": str(counts["mas"]),
                "total_rows": str(sum(counts.values())),
            }
            conn.executemany("INSERT INTO metadata (key, value) VALUES (?, ?)", sorted(meta.items()))
            conn.commit()

            # Integrity and count verification before replacing target.
            integrity = conn.execute("PRAGMA integrity_check").fetchone()
            if not integrity or integrity[0] != "ok":
                raise RuntimeError(f"SQLite integrity check failed: {integrity!r}")
            total_in_db = conn.execute("SELECT COUNT(*) FROM prefixes").fetchone()[0]
            if total_in_db != sum(counts.values()):
                raise RuntimeError(f"Row count mismatch: db={total_in_db} expected={sum(counts.values())}")
        finally:
            conn.close()

        os.replace(tmp_path, output_path)
    except Exception:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        raise

    return {
        "source": source,
        "updated_at": updated_at,
        "sha256": digest,
        "mal_rows": counts["mal"],
        "mam_rows": counts["mam"],
        "mas_rows": counts["mas"],
        "total_rows": sum(counts.values()),
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Build IEEE MA-L/MA-M/MA-S SQLite prefix database.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--input-dir", type=pathlib.Path, help="Offline dir containing oui.csv, mam.csv, mas.csv")
    mode.add_argument("--fetch-live", action="store_true", help="Fetch live IEEE CSVs (manual/cron only)")
    parser.add_argument("--output", type=pathlib.Path, required=True, help="Output SQLite DB path")
    parser.add_argument("--source-label", choices=("ieee_live", "test_subset"), help="Override metadata source label")
    parser.add_argument("--min-rows", type=int, default=None, help="Override minimum row threshold per registry")
    parser.add_argument("--timeout", type=float, default=30.0, help="HTTP timeout in seconds (--fetch-live)")
    parser.add_argument("--retries", type=int, default=3, help="Retry count for transient network/5xx errors (--fetch-live)")
    parser.add_argument(
        "--updated-at",
        type=str,
        default=None,
        help="Optional ISO-8601 UTC timestamp for deterministic test builds",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    updated_at = args.updated_at or dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    if args.input_dir is not None:
        source = args.source_label or "test_subset"
        if source == "test_subset" and args.output.name == "ieee_prefixes.db" and "data" in args.output.parts:
            print(
                "ERROR: refusing to write test_subset into production data/ieee_prefixes.db",
                file=sys.stderr,
            )
            return 2
        rows_by_registry: dict[str, list[tuple[str, int, str, str]]] = {}
        for reg, fname in LOCAL_FILES.items():
            csv_path = args.input_dir / fname
            if not csv_path.is_file():
                print(f"ERROR: missing input CSV: {csv_path}", file=sys.stderr)
                return 1
            rows_by_registry[reg] = parse_ieee_csv(reg, csv_path.read_bytes())
        min_rows = (
            {r: args.min_rows for r in ("mal", "mam", "mas")}
            if args.min_rows is not None
            else {"mal": 1, "mam": 1, "mas": 1}
        )
    else:
        source = args.source_label or "ieee_live"
        rows_by_registry = {}
        for reg, url in IEEE_URLS.items():
            raw = fetch_csv_bytes(url, timeout_s=args.timeout, retries=args.retries)
            rows_by_registry[reg] = parse_ieee_csv(reg, raw)
        min_rows = (
            {r: args.min_rows for r in ("mal", "mam", "mas")}
            if args.min_rows is not None
            else DEFAULT_LIVE_MIN_ROWS
        )

    summary = build_sqlite_db(
        output_path=args.output,
        rows_by_registry=rows_by_registry,
        source=source,
        updated_at=updated_at,
        min_rows=min_rows,
    )
    print(
        f"OUI_DB_OK: output={args.output} source={summary['source']} "
        f"mal={summary['mal_rows']} mam={summary['mam_rows']} mas={summary['mas_rows']} "
        f"sha256={summary['sha256']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
