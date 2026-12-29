#!/bin/bash
#
# Runs `flutter analyze` with the normal Dart checks only.
#
# The custom_lint plugin sends its results late, and `flutter analyze` does not
# wait for them. So the same commit could pass or fail. This script takes the
# plugin out of analysis_options.yaml while the analysis runs, and puts the file
# back at the end. The entry stays in the repository for the editor and for
# scripts/ci/custom_lint_check.py, which runs the ripplearc_linter rules.
#
# Usage (from the repository root):
#   scripts/ci/flutter_analyze.sh [file or folder ...]    default: .

set -euo pipefail

OPTIONS="analysis_options.yaml"

if ! grep -qE '^    - custom_lint[[:space:]]*$' "$OPTIONS"; then
  echo "❌ $OPTIONS has no custom_lint entry under analyzer > plugins."
  exit 1
fi

BACKUP="$(mktemp)"
cp "$OPTIONS" "$BACKUP"
restore() {
  cat "$BACKUP" >"$OPTIONS"
  rm -f "$BACKUP"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

grep -vE '^    - custom_lint[[:space:]]*$' "$BACKUP" >"$OPTIONS"

if [ $# -eq 0 ]; then
  set -- .
fi
fvm flutter analyze --fatal-infos --fatal-warnings "$@"
