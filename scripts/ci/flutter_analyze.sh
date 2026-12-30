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
ENTRY='^    - custom_lint[[:space:]]*$'
LOCK=".dart_tool/flutter_analyze"

# Puts the entry back. When somebody changed the file in the meantime, the change
# stays. Each write is a rename, so a killed run never leaves half a file.
put_entry_back() {
  if [ -s "$LOCK/during" ] && cmp -s "$LOCK/during" "$OPTIONS"; then
    cp "$LOCK/before" "$LOCK/next"
  elif [ -s "$LOCK/during" ] && ! grep -qE "$ENTRY" "$OPTIONS"; then
    awk '{ print } /^  plugins:/ { print "    - custom_lint" }' "$OPTIONS" >"$LOCK/next"
  else
    return 0
  fi
  mv -f "$LOCK/next" "$OPTIONS"
}

# Only one analysis at a time in a folder, because each one changes $OPTIONS.
mkdir -p .dart_tool
if ! mkdir "$LOCK" 2>/dev/null; then
  [ -s "$LOCK/pid" ] || sleep 1 # The other one may just have started.
  OTHER="$(cat "$LOCK/pid" 2>/dev/null || true)"
  if kill -0 "$OTHER" 2>/dev/null; then
    echo "❌ Another analysis runs in this folder (process $OTHER). Wait until it ends."
    echo "   If that process is something else, remove only the file $LOCK/pid and start again."
    exit 1
  fi
  # The other one was killed. Put the entry back that it took out.
  put_entry_back
  rm -rf "$LOCK"
  mkdir "$LOCK"
fi
echo $$ >"$LOCK/pid"

restore() {
  trap '' HUP INT TERM # A second signal must not stop this.
  put_entry_back
  rm -rf "$LOCK"
}
trap restore EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

if ! grep -qE "$ENTRY" "$OPTIONS"; then
  echo "❌ $OPTIONS has no custom_lint entry under analyzer > plugins."
  exit 1
fi

cp "$OPTIONS" "$LOCK/before"
grep -vE "$ENTRY" "$LOCK/before" >"$LOCK/during"
cp "$LOCK/during" "$LOCK/next"
mv -f "$LOCK/next" "$OPTIONS"

if [ $# -eq 0 ]; then
  set -- .
fi
fvm flutter analyze --fatal-infos --fatal-warnings "$@"
