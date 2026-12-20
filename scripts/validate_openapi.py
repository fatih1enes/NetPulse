#!/usr/bin/env python3
"""Validate NetPulse OpenAPI 3.1 contract and JSON example fixtures (no Node.js)."""

from __future__ import annotations

import copy
import json
import pathlib
import sys
from typing import Any

import jsonschema
from jsonschema import Draft202012Validator, FormatChecker
from openapi_spec_validator import validate
import yaml

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SPEC_PATH = REPO_ROOT / "contracts" / "openapi.yaml"
EXAMPLES_DIR = REPO_ROOT / "contracts" / "examples"

# Maps example filename prefix -> component schema name.
EXAMPLE_SCHEMA_MAP: dict[str, str] = {
    "device": "Device",
    "device_snapshot": "DeviceSnapshot",
    "camera_audit_finding": "CameraAuditFinding",
    "network_profile": "NetworkProfile",
    "capabilities": "Capabilities",
    "event_envelope": "EventEnvelope",
    "events_page": "EventsPage",
    "error_response": "ErrorResponse",
    "update_device_request": "UpdateDeviceRequest",
    "purge_storage_request": "PurgeStorageRequest",
    "ping_tool_report": "PingToolReport",
    "port_scan_tool_request": "PortScanToolRequest",
    "start_scan_request": "StartScanRequest",
    "scan_progress": "ScanProgress",
    "activity_progress": "ActivityProgress",
    "purge_preview": "PurgePreview",
    "dns_tool_request": "DnsToolRequest",
    "run_camera_audit_request": "RunCameraAuditRequest",
}


def walk_nodes(node: Any, path: str = "$") -> list[tuple[str, Any]]:
    results = [(path, node)]
    if isinstance(node, dict):
        for k, v in node.items():
            results.extend(walk_nodes(v, f"{path}.{k}"))
    elif isinstance(node, list):
        for i, item in enumerate(node):
            results.extend(walk_nodes(item, f"{path}[{i}]"))
    return results


def check_contract_rules(spec: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if str(spec.get("openapi", "")) != "3.1.0":
        errors.append(f"Expected openapi: '3.1.0', got {spec.get('openapi')!r}")

    for path, node in walk_nodes(spec):
        if isinstance(node, dict):
            if "nullable" in node:
                errors.append(f"{path}: forbidden OpenAPI 3.0 keyword 'nullable' found")
            if "$ref" in node:
                ref = node["$ref"]
                if not isinstance(ref, str) or not ref.startswith("#/"):
                    errors.append(f"{path}: external or non-local $ref forbidden: {ref!r}")
            if "const" in node and "type" not in node:
                errors.append(f"{path}: 'const' requires explicit 'type' (S-01 rule)")
    return errors


def build_validator(spec: dict[str, Any], schema_name: str) -> Draft202012Validator:
    schemas = spec.get("components", {}).get("schemas", {})
    if schema_name not in schemas:
        raise KeyError(f"Schema {schema_name!r} not found in components.schemas")

    root_schema: dict[str, Any] = copy.deepcopy(schemas[schema_name])
    root_schema["$schema"] = "https://json-schema.org/draft/2020-12/schema"
    root_schema["components"] = {"schemas": copy.deepcopy(schemas)}
    return Draft202012Validator(root_schema, format_checker=FormatChecker())


def match_schema_name(stem: str) -> str | None:
    for prefix in sorted(EXAMPLE_SCHEMA_MAP.keys(), key=len, reverse=True):
        if stem == prefix or stem.startswith(prefix + "_"):
            return EXAMPLE_SCHEMA_MAP[prefix]
    return None


def validate_examples(spec: dict[str, Any]) -> tuple[int, int, list[str]]:
    errors: list[str] = []
    valid_count = 0
    invalid_count = 0

    for subdir, expect_valid in (("valid", True), ("invalid", False)):
        folder = EXAMPLES_DIR / subdir
        if not folder.is_dir():
            errors.append(f"Missing examples directory: {folder}")
            continue
        files = sorted(folder.glob("*.json"))
        if not files:
            errors.append(f"No JSON fixtures found in: {folder}")
            continue
        for fp in files:
            schema_name = match_schema_name(fp.stem)
            if schema_name is None:
                errors.append(f"{fp}: cannot infer schema name from filename prefix")
                continue
            payload = json.loads(fp.read_text(encoding="utf-8"))
            validator = build_validator(spec, schema_name)
            validation_errors = list(validator.iter_errors(payload))
            if expect_valid:
                if validation_errors:
                    msgs = "; ".join(e.message for e in validation_errors[:3])
                    errors.append(f"VALID fixture failed ({fp.name} -> {schema_name}): {msgs}")
                else:
                    valid_count += 1
            else:
                if not validation_errors:
                    errors.append(
                        f"INVALID fixture unexpectedly passed ({fp.name} -> {schema_name})"
                    )
                else:
                    invalid_count += 1

    return valid_count, invalid_count, errors


def main() -> int:
    if not SPEC_PATH.is_file():
        print(f"ERROR: contract not found at {SPEC_PATH}", file=sys.stderr)
        return 1

    spec = yaml.safe_load(SPEC_PATH.read_text(encoding="utf-8"))
    if not isinstance(spec, dict):
        print("ERROR: OpenAPI document root must be a mapping", file=sys.stderr)
        return 1

    try:
        validate(spec)
    except Exception as exc:  # noqa: BLE001
        print(f"ERROR: openapi-spec-validator failed: {exc}", file=sys.stderr)
        return 1

    rule_errors = check_contract_rules(spec)
    valid_count, invalid_count, ex_errors = validate_examples(spec)
    all_errors = rule_errors + ex_errors

    if all_errors:
        print("VALIDATION FAILED:", file=sys.stderr)
        for err in all_errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    schema_count = len(spec.get("components", {}).get("schemas", {}))
    path_count = len(spec.get("paths", {}))
    print(
        f"OPENAPI_OK: version={spec['openapi']} paths={path_count} schemas={schema_count} "
        f"valid_examples={valid_count} invalid_examples_rejected={invalid_count}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
