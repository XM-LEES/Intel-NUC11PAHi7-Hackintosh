#!/bin/bash
# Apply the NUC11 MacPro7,1 VideoToolbox board-id patch to a clean WhateverXe
# source tree and build a RELEASE WhateverXe.kext on macOS.
#
# Usage (on macOS with Xcode CLT installed):
#   bash scripts/apply_nuc11_patch.sh /path/to/WhateverXe [output_dir]
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 /path/to/WhateverXe [output_dir]"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PATCH_FILE="$REPO_ROOT/patches/whateverxe-0.8.7-nuc11-vt-boardid.patch"
XE_DIR="$(cd "$1" && pwd)"
OUT_DIR="${2:-$XE_DIR/build/RELEASE-nuc11}"

if [[ ! -f "$PATCH_FILE" ]]; then
  echo "Error: patch file not found: $PATCH_FILE"
  exit 1
fi
if [[ ! -f "$XE_DIR/tools/build.py" || ! -f "$XE_DIR/WhateverXe/kern_host.cpp" ]]; then
  echo "Error: $XE_DIR does not look like a WhateverXe repository."
  exit 1
fi

cd "$XE_DIR"

if [[ -f "WhateverXe/kern_nuc11_vt_boardid.cpp" ]]; then
  echo "Patch appears already applied in $XE_DIR; skipping apply."
else
  echo "Applying $PATCH_FILE ..."
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git apply --check "$PATCH_FILE"
    git apply "$PATCH_FILE"
  else
    patch -p1 < "$PATCH_FILE"
  fi
fi

echo "Building RELEASE kext into $OUT_DIR ..."
python3 tools/build.py --release --output "$OUT_DIR"

echo ""
echo "Build complete:"
shasum -a 256 "$OUT_DIR/WhateverXe.kext/Contents/MacOS/WhateverXe"
echo "Output kext: $OUT_DIR/WhateverXe.kext"
