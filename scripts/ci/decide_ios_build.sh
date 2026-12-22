#!/bin/bash
set -uo pipefail

# Decide whether the iOS debug build is needed, with the rules on origin/main.
# Usage: ./scripts/ci/decide_ios_build.sh
#
# Kept so the Pre-check and the Comprehensive Check can call it by this name.
# The work is done by decide_platform_build.sh, which also decides for Android.
# Prints one line on stdout, "run: <reason>" or "skip: <reason>", and exits 0.
#
# Environment:
#   FORCE_IOS_BUILD   "true" always answers "run" (set by #RunCheck ios)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ ! -f "$SCRIPT_DIR/decide_platform_build.sh" ]; then
  echo "run: scripts/ci/decide_platform_build.sh is missing"
  exit 0
fi
exec bash "$SCRIPT_DIR/decide_platform_build.sh" ios
