#!/usr/bin/env python3
"""Offline unit tests for scripts/build_oui_db.py (zero network access)."""

from __future__ import annotations

import pathlib
import sqlite3
import tempfile
import unittest

import build_oui_db

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SAMPLE_CSV_DIR = REPO_ROOT / "fixtures" / "golden_networks" / "ieee_sample_csv"
TEST_DB_PATH = REPO_ROOT / "fixtures" / "golden_networks" / "ieee_test_subset.db"


class TestOuiDb(unittest.TestCase):
    def test_longest_prefix_priority_and_laa_multicast(self) -> None:
        self.assertTrue(TEST_DB_PATH.is_file(), f"Missing {TEST_DB_PATH}")
        conn = sqlite3.connect(TEST_DB_PATH)
        try:
            # 36-bit MA-S beats 28-bit MA-M and 24-bit MA-L.
            self.assertEqual(
                build_oui_db.lookup_vendor(conn, "00:D0:E0:12:34:56"),
                "TEST_SUBSET Overlap Corp MA-S",
            )
            # 28-bit MA-M beats 24-bit MA-L.
            self.assertEqual(
                build_oui_db.lookup_vendor(conn, "00:D0:E0:19:99:99"),
                "TEST_SUBSET Overlap Corp MA-M",
            )
            # Falls back to 24-bit MA-L when no MA-S/MA-M matches.
            self.assertEqual(
                build_oui_db.lookup_vendor(conn, "00:D0:E0:55:66:77"),
                "TEST_SUBSET Generic Overlap Corp MA-L",
            )
            # Locally administered bit (0x02) MUST return None even with matching prefix shape.
            self.assertIsNone(build_oui_db.lookup_vendor(conn, "02:12:34:56:78:9A"))
            self.assertIsNone(build_oui_db.lookup_vendor(conn, "DA:A1:19:00:00:01"))
            # Multicast bit (0x01) MUST return None.
            self.assertIsNone(build_oui_db.lookup_vendor(conn, "01:12:34:56:78:9A"))
            self.assertIsNone(build_oui_db.lookup_vendor(conn, "03:12:34:56:78:9A"))
            # Invalid length returns None.
            self.assertIsNone(build_oui_db.lookup_vendor(conn, "00:12:34"))

            meta = dict(conn.execute("SELECT key, value FROM metadata").fetchall())
            self.assertEqual(meta["source"], "test_subset")
            self.assertEqual(len(meta["sha256"]), 64)
            self.assertEqual(int(meta["mal_rows"]), 8)
            self.assertEqual(int(meta["mam_rows"]), 2)
            self.assertEqual(int(meta["mas_rows"]), 2)
        finally:
            conn.close()

    def test_atomic_replace_preserves_existing_db_on_threshold_failure(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            target = pathlib.Path(tmpdir) / "oui.db"
            rows = {
                reg: build_oui_db.parse_ieee_csv(reg, (SAMPLE_CSV_DIR / fname).read_bytes())
                for reg, fname in build_oui_db.LOCAL_FILES.items()
            }
            build_oui_db.build_sqlite_db(
                output_path=target,
                rows_by_registry=rows,
                source="test_subset",
                updated_at="2026-12-20T00:00:00Z",
                min_rows={"mal": 1, "mam": 1, "mas": 1},
            )
            before_bytes = target.read_bytes()
            with self.assertRaises(ValueError):
                build_oui_db.build_sqlite_db(
                    output_path=target,
                    rows_by_registry=rows,
                    source="test_subset",
                    updated_at="2026-12-20T01:00:00Z",
                    min_rows={"mal": 999, "mam": 1, "mas": 1},
                )
            self.assertEqual(target.read_bytes(), before_bytes)

    def test_refuses_test_subset_overwrite_of_production_db_path(self) -> None:
        code = build_oui_db.main(
            [
                "--input-dir",
                str(SAMPLE_CSV_DIR),
                "--output",
                str(REPO_ROOT / "data" / "ieee_prefixes.db"),
                "--source-label",
                "test_subset",
            ]
        )
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
