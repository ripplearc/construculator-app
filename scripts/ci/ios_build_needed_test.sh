#!/bin/bash
#
# Manual test harness for scripts/ci/ios_build_needed.sh (CA-1240, CA-1346).
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. The script reads the
# changed paths from stdin. The last cases run against the real repository:
# every top-level path must be classified in ios_build_paths.conf, so a new
# top-level directory cannot silently skip the iOS build.
#
# Usage:
#   scripts/ci/ios_build_needed_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="${SCRIPT_DIR}/ios_build_needed.sh"

FAILURES=0

# run_target <path>...   answers for exactly these changed paths
run_target() {
  STDOUT_TEXT="$(printf '%s\n' "$@" | "$TARGET" 2>&1)"
  EXIT_CODE=$?
}

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description}"
    echo "   output: ${STDOUT_TEXT}"
    FAILURES=$((FAILURES + 1))
  fi
}

starts_with() { case "$STDOUT_TEXT" in "$1"*) return 0 ;; esac; return 1; }
contains() { echo "$STDOUT_TEXT" | grep -Fq -- "$1"; }
exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }

run_target lib/a.dart test/a_test.dart docs/x.md scripts/run_check.sh
assert_true "skips a Dart, test, docs and script change" starts_with "skip:"
assert_true "counts the files it checked" contains "4 files checked"
assert_true "exits 0" exit_code_is 0

for ios_file in ios/Podfile pubspec.yaml pubspec.lock pubspec_overrides.yaml .fvmrc codemagic.yaml \
  .github/workflows/run_c_check.yml assets/env/.env.dev config/flavors/fishfood.json \
  scripts/ci/generate_env_file.sh l10n.yaml build.yaml flutter_launcher_icons-prod.yaml; do
  run_target lib/a.dart "$ios_file"
  assert_true "runs iOS when $ios_file changes" starts_with "run: $ios_file matches"
done

run_target .github/workflows/e2e_cuj.yml scripts/perf/x.sh scripts/dashboard/y.dart android/app/build.gradle
assert_true "skips other workflows, scripts/perf, scripts/dashboard and android/" starts_with "skip:"

run_target lib/a.dart brand_new_dir/file.txt
assert_true "runs iOS for a file the list does not mention" contains "brand_new_dir/file.txt is not listed in ios_build_paths.conf"

run_target
assert_true "runs iOS when the list is empty" contains "no file differs from main"
assert_true "still exits 0 for an empty list" exit_code_is 0

# Classification against the real repository
for entry in $(cd "$REPO_ROOT" && git ls-tree --name-only HEAD); do
  [ -d "$REPO_ROOT/$entry" ] && entry="$entry/"
  STDOUT_TEXT="$("$TARGET" --classify "$entry" 2>&1)"
  assert_true "classifies the top-level path $entry" bash -c "[ '$STDOUT_TEXT' != unknown ]"
done

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
