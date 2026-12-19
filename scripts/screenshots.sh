#!/bin/bash
# Runs the demo-mode screenshot tests and saves <scene>-<appearance>.png
# files into the given folder (default: build/screenshots).
#
# Usage: scripts/screenshots.sh [output-dir]

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$ROOT/build/screenshots}" && cd "${1:-$ROOT/build/screenshots}" && pwd)"
RESULT="$ROOT/build/screenshots.xcresult"
cd "$ROOT"

if command -v xcodegen >/dev/null; then xcodegen generate --quiet; fi
rm -rf "$RESULT" "$OUT"/*.png "$OUT/raw"

xcodebuild -project DriveWipe.xcodeproj -scheme DriveWipeScreenshots \
    -destination 'platform=macOS' -derivedDataPath build/ui \
    -resultBundlePath "$RESULT" -quiet test

xcrun xcresulttool export attachments --path "$RESULT" --output-path "$OUT/raw"

# The manifest maps exported files to the names the tests gave them.
python3 - "$OUT" <<'PY'
import json, os, shutil, sys
out = sys.argv[1]
raw = os.path.join(out, "raw")
manifest = json.load(open(os.path.join(raw, "manifest.json")))
count = 0
for test in manifest:
    for item in test.get("attachments", []):
        name = item.get("suggestedHumanReadableName", "")
        base = name.split("_")[0]
        if not base or not item["exportedFileName"].endswith(".png"):
            continue
        shutil.copy(os.path.join(raw, item["exportedFileName"]), os.path.join(out, base + ".png"))
        count += 1
shutil.rmtree(raw)
print(f"Saved {count} screenshots to {out}")
PY
ls "$OUT"
