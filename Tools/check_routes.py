"""Compare TailDeck's Swift request templates against the public API spec, offline.

Usage: python3 Tools/check_routes.py openapi.yaml (requires PyYAML).
"""
import re
import sys
from pathlib import Path

import yaml

root = Path(__file__).resolve().parents[1]
client = (root / "TailDeck/Services/TailscaleAPIClient.swift").read_text()
spec = yaml.safe_load(Path(sys.argv[1]).read_text())
known = {}
for path, operations in spec["paths"].items():
    for method, op in operations.items():
        if isinstance(op, dict) and "responses" in op:
            route = re.sub(r"{[^}]+}", "{}", path)
            known[method.upper(), route] = path

seen = set()
errors = []
calls = re.findall(r'path: "([^"]+)"(?:,\s*method: "([A-Z]+)")?', client)
for template, method in calls:
    path = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', "{}", template)
    path = path.replace("/organizations/-/", "/organizations/{}/")
    key = method or "GET", path
    if key not in known:
        errors.append(f"Unknown route {key}")
        continue
    seen.add(key)
    print(f"{key[0]:6} {known[key]}")
print(f"{len(calls)} call sites, {len(seen)} distinct documented operations, "
      f"{len(known) - len(seen)} outside client coverage. OAuth token exchange checked separately.")
for key in sorted(known.keys() - seen):
    print(f"Missing {key[0]} {known[key]}")
if len(calls) != len(re.findall(r'path:\s*"', client)):
    errors.append("Unrecognized request template")
if not calls or errors:
    raise SystemExit("\n".join(errors) or "No templates found")
