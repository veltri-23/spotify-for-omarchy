#!/usr/bin/python3
"""Static checks: the manifest names real entry points, and every string the panel asks for exists."""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
problems = []

manifest = json.loads((ROOT / "manifest.json").read_text())
for field in ("schemaVersion", "id", "name", "version", "kinds", "entryPoints"):
  if field not in manifest:
    problems.append(f"manifest.json is missing {field}")
for kind, entry in manifest.get("entryPoints", {}).items():
  if not (ROOT / entry).is_file():
    problems.append(f"entry point {kind} names a missing file: {entry}")

strings = json.loads((ROOT / "i18n/en.json").read_text())
# Literal keys passed to the translation helpers; keys built at runtime
# (repeat_*, error names from spotify.py) are checked below instead.
for path in sorted(ROOT.glob("*.qml")):
  for key in re.findall(r'\b(?:t|tr)\("([a-z0-9_]+)"\)', path.read_text()):
    if key not in strings:
      problems.append(f"{path.name} uses missing string {key}")
for mode in ("off", "context", "track"):
  if f"repeat_{mode}" not in strings:
    problems.append(f"missing string repeat_{mode}")
backend = (ROOT / "spotify.py").read_text()
for key in sorted(set(re.findall(r'PanelError\("([a-z_]+)"\)', backend))
                  | {"connect", "spotify_denied", "no_device", "rate_limited", "request_failed", "offline"}):
  if key != "connect" and key not in strings:
    problems.append(f"spotify.py can report {key}, which has no string")

for problem in problems:
  print(problem)
sys.exit(1 if problems else 0)
