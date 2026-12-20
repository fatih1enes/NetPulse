#!/usr/bin/env python3
"""Offline validator for data/fingerprint_rules.json and fixtures/golden_networks/."""

from __future__ import annotations

import json
import pathlib
import re
import sqlite3
import sys
from typing import Any

import yaml

# Reuse contract validator helper from scripts/validate_openapi.py
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import build_oui_db  # noqa: E402
import validate_openapi  # noqa: E402

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
CONTRACT_PATH = REPO_ROOT / "contracts" / "openapi.yaml"
RULES_PATH = REPO_ROOT / "data" / "fingerprint_rules.json"
GOLDEN_DIR = REPO_ROOT / "fixtures" / "golden_networks"
INPUTS_DIR = GOLDEN_DIR / "inputs"
PING_DIR = GOLDEN_DIR / "oem_ping_outputs"
OUI_TEST_DB = GOLDEN_DIR / "ieee_test_subset.db"

VALID_SCOPES = {"pc", "mod_a", "both"}
UUID_RE = re.compile(
    r"^uuid:([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-([0-9a-fA-F])[0-9a-fA-F]{3}-[0-9a-fA-F]{4}-([0-9a-fA-F]{12}))$"
)


def extract_ssdp_udn_mac(udn: str) -> tuple[str | None, str]:
    """Extract IEEE global unicast MAC from UUID v1 UDN node; reject v4/multicast/LAA."""
    match = UUID_RE.match(udn.strip())
    if not match:
        return None, "invalid_uuid_udn"
    version_nibble = match.group(2)
    node_hex = match.group(3).upper()
    if version_nibble == "4":
        return None, "random_uuid_v4_node"
    first_octet = int(node_hex[:2], 16)
    if first_octet & 0x01:
        return None, "multicast_bit_set"
    if first_octet & 0x02:
        return None, "locally_administered_bit_set"
    mac = ":".join(node_hex[i : i + 2] for i in range(0, 12, 2))
    return mac, "uuid_v1_unicast_global_node"


def validate_rules(spec: dict[str, Any], rules: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    schemas = spec["components"]["schemas"]
    if not rules.get("rule_version"):
        errors.append("fingerprint_rules.json missing rule_version")
    if rules.get("calibrated_confidence") is not None:
        errors.append("fingerprint_rules.json calibrated_confidence must remain null")
    if rules.get("allowed_source_layers_v1") != ["lan"]:
        errors.append("fingerprint_rules.json allowed_source_layers_v1 must be ['lan']")

    excluded = set(rules.get("camera_protocol_evidence", {}).get("excluded_generic_http_banners", []))
    for required_excluded in ("GoAhead-Webs", "Boa", "lighttpd"):
        if required_excluded not in excluded:
            errors.append(f"excluded_generic_http_banners missing {required_excluded!r}")

    generic_soc = rules.get("generic_iot_soc", {})
    if generic_soc.get("max_risk_level") != "low":
        errors.append("generic_iot_soc.max_risk_level must be 'low'")
    if generic_soc.get("can_emit_camera_device_detected_alone") is not False:
        errors.append("generic_iot_soc.can_emit_camera_device_detected_alone must be false")

    allowed_categories = set(schemas["DeviceClassification"]["properties"]["category"]["enum"])
    rule_categories = set(rules.get("device_categories", []))
    if rule_categories != allowed_categories:
        errors.append(
            f"device_categories mismatch with openapi.yaml: rules={sorted(rule_categories)} spec={sorted(allowed_categories)}"
        )

    allowed_risks = set(schemas["CameraAuditFinding"]["properties"]["risk_level"]["enum"])
    for key in ("high", "medium", "low"):
        if rules.get("risk_thresholds", {}).get(key, {}).get("risk_level") not in allowed_risks:
            errors.append(f"risk_thresholds.{key}.risk_level invalid")
    return errors


def validate_oem_pings() -> tuple[int, list[str]]:
    errors: list[str] = []
    expected_files = ("xiaomi_hyperos.txt", "samsung_oneui.txt", "aosp_generic.txt")
    count = 0
    for fname in expected_files:
        fp = PING_DIR / fname
        if not fp.is_file():
            errors.append(f"Missing OEM ping fixture: {fp}")
            continue
        text = fp.read_text(encoding="utf-8")
        for marker in ("=== CASE: success ===", "=== CASE: partial_loss ===", "=== CASE: timeout ==="):
            if marker not in text:
                errors.append(f"{fname} missing required case marker {marker!r}")
        if "0% packet loss" not in text or "100% packet loss" not in text:
            errors.append(f"{fname} must include both 0% and 100% packet loss samples")
        count += 1
    return count, errors


def validate_golden_scenarios(spec: dict[str, Any], rules: dict[str, Any]) -> tuple[int, int, list[str]]:
    errors: list[str] = []
    device_val = validate_openapi.build_validator(spec, "Device")
    net_val = validate_openapi.build_validator(spec, "NetworkProfile")
    finding_val = validate_openapi.build_validator(spec, "CameraAuditFinding")
    event_val = validate_openapi.build_validator(spec, "EventEnvelope")

    input_files = sorted(INPUTS_DIR.glob("*.json"))
    expected_files = sorted(GOLDEN_DIR.glob("expected_*.json"))
    if len(input_files) < 5:
        errors.append(f"Expected >= 5 golden inputs, found {len(input_files)}")

    conn = sqlite3.connect(OUI_TEST_DB)
    try:
        for inp_path in input_files:
            inp = json.loads(inp_path.read_text(encoding="utf-8"))
            scope = inp.get("platform_scope")
            if scope not in VALID_SCOPES:
                errors.append(f"{inp_path.name}: invalid platform_scope {scope!r}")
            exp_path = GOLDEN_DIR / f"expected_{inp_path.stem}.json"
            if not exp_path.is_file():
                errors.append(f"Missing expected output for {inp_path.name}: {exp_path.name}")
                continue
            exp = json.loads(exp_path.read_text(encoding="utf-8"))
            if exp.get("platform_scope") != scope:
                errors.append(f"{exp_path.name}: platform_scope mismatch with input")

            if "network_profile" in exp:
                for e in net_val.iter_errors(exp["network_profile"]):
                    errors.append(f"{exp_path.name} network_profile: {e.message}")

            for i, dev in enumerate(exp.get("devices", [])):
                for e in device_val.iter_errors(dev):
                    errors.append(f"{exp_path.name} devices[{i}]: {e.message}")
                if dev["classification"]["calibrated_confidence"] is not None:
                    errors.append(f"{exp_path.name} devices[{i}]: calibrated_confidence must be null")
                # Enforce LAA MAC vendor null invariant using test subset DB.
                for addr in dev["addresses"]:
                    if addr.get("mac"):
                        cleaned = build_oui_db.normalize_mac(addr["mac"])
                        if cleaned and build_oui_db.is_locally_administered_or_multicast(cleaned):
                            if dev["identity"]["vendor"] is not None:
                                errors.append(f"{exp_path.name} devices[{i}]: LAA MAC must yield vendor=null")
                        else:
                            expected_vendor = build_oui_db.lookup_vendor(conn, addr["mac"])
                            if expected_vendor is not None and dev["identity"]["vendor"] != expected_vendor:
                                errors.append(
                                    f"{exp_path.name} devices[{i}]: vendor {dev['identity']['vendor']!r} != {expected_vendor!r}"
                                )

            generic_iot_ips = set()
            for i, fnd in enumerate(exp.get("camera_audit_findings", [])):
                for e in finding_val.iter_errors(fnd):
                    errors.append(f"{exp_path.name} camera_audit_findings[{i}]: {e.message}")
                if fnd["calibrated_confidence"] is not None:
                    errors.append(f"{exp_path.name} camera_audit_findings[{i}]: calibrated_confidence must be null")
                ev_codes = {ev["code"] for ev in fnd["evidence"]}
                if "generic_iot_soc" in ev_codes:
                    generic_iot_ips.add(fnd["ip"])
                    if fnd["risk_level"] != "low":
                        errors.append(f"{exp_path.name} camera_audit_findings[{i}]: generic_iot_soc must be low risk")
                if "generic_http_banner_only" in ev_codes and fnd["risk_level"] != "low":
                    errors.append(f"{exp_path.name} camera_audit_findings[{i}]: generic_http_banner_only must be low risk")

            for i, evt in enumerate(exp.get("expected_background_events", [])):
                for e in event_val.iter_errors(evt):
                    errors.append(f"{exp_path.name} expected_background_events[{i}]: {e.message}")
                if evt["event_type"] == "camera_device_detected":
                    if evt["details"].get("calibrated_confidence") is not None:
                        errors.append(f"{exp_path.name} event[{i}]: calibrated_confidence must be null")
                    for ip in generic_iot_ips:
                        if ip in evt["dedup_key"]:
                            errors.append(f"{exp_path.name}: generic_iot_soc IP {ip} must not emit camera_device_detected")

            # Verify SSDP UDN extraction rules deterministically against expected output.
            if inp_path.stem == "ssdp_udn_mac_extraction":
                exp_by_id = {r["id"]: r for r in exp.get("results", [])}
                for sample in inp.get("udn_samples", []):
                    got_mac, got_reason = extract_ssdp_udn_mac(sample["udn"])
                    want = exp_by_id.get(sample["id"])
                    if not want:
                        errors.append(f"ssdp_udn_mac_extraction: missing expected result for {sample['id']}")
                        continue
                    if got_mac != want["extracted_mac"] or got_reason != want["reason"]:
                        errors.append(
                            f"ssdp_udn_mac_extraction[{sample['id']}]: got=({got_mac},{got_reason}) want=({want['extracted_mac']},{want['reason']})"
                        )
    finally:
        conn.close()

    return len(input_files), len(expected_files), errors


def main() -> int:
    spec = yaml.safe_load(CONTRACT_PATH.read_text(encoding="utf-8"))
    rules = json.loads(RULES_PATH.read_text(encoding="utf-8"))

    all_errors: list[str] = []
    all_errors.extend(validate_rules(spec, rules))
    ping_count, ping_errors = validate_oem_pings()
    all_errors.extend(ping_errors)
    inp_count, exp_count, sc_errors = validate_golden_scenarios(spec, rules)
    all_errors.extend(sc_errors)

    if all_errors:
        print("GOLDEN_VALIDATION_FAILED:", file=sys.stderr)
        for err in all_errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"GOLDEN_OK: rule_version={rules['rule_version']} inputs={inp_count} "
        f"expected={exp_count} oem_pings={ping_count}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
