#!/bin/bash
#
# Manual test harness for scripts/ci/build_needed.sh (CA-1240, CA-1346).
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. The script reads the
# changed paths from stdin. The last cases run against the real repository:
# every top-level path must be classified in ios_build_paths.conf and in
# android_build_paths.conf, so a new top-level directory cannot silently skip
# a build.
#
# Usage:
#   scripts/ci/build_needed_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="${SCRIPT_DIR}/build_needed.sh"
PLATFORM=ios

FAILURES=0

# run_target <path>...   answers for exactly these changed paths
run_target() {
  STDOUT_TEXT="$(printf '%s\n' "$@" | "$TARGET" "$PLATFORM" 2>&1)"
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

# Android
PLATFORM=android

run_target lib/a.dart test/a_test.dart docs/x.md scripts/run_check.sh ios/Podfile .github/workflows/e2e_cuj.yml
assert_true "android: skips a Dart, test, docs, script, ios/ and other workflow change" starts_with "skip: no Android-related files changed (6 files checked)"

for android_file in android/app/build.gradle pubspec.yaml pubspec.lock pubspec_overrides.yaml .fvmrc .fvm/fvm_config.json \
  codemagic.yaml .github/workflows/run_c_check.yml .github/workflows/nightly_android_build.yml assets/env/.env.dev \
  config/flavors/fishfood.json scripts/ci/generate_env_file.sh l10n.yaml build.yaml flutter_launcher_icons-fishfood.yaml \
  lib/libraries/config/feature_availability.dart lib/libraries/config/build_features.dart; do
  run_target lib/a.dart "$android_file"
  assert_true "android: builds when $android_file changes" starts_with "run: $android_file matches"
done

for check_file in build_needed_test.sh check_mutation_timeouts.sh custom_lint_baseline.tsv custom_lint_check.py \
  flutter_analyze.sh list_test_files.sh mutation_rule_diff.py run_changed_tests_with_coverage.sh \
  run_code_analysis.sh run_golden_replay.sh run_mutation_tests.sh; do
  run_target lib/a.dart "scripts/ci/$check_file"
  assert_true "android: skips scripts/ci/$check_file, which only checks or tests" starts_with "skip:"
  assert_true "android: scripts/ci/$check_file still exists" test -f "$REPO_ROOT/scripts/ci/$check_file"
done

run_target lib/a.dart CLAUDE.md
assert_true "android: skips CLAUDE.md" starts_with "skip:"

for build_file in android_build_paths.conf android_build_step_should_skip.sh assert_flavor_environment.sh build_needed.sh \
  decide_build_for_pr.sh generate_env_file.sh resolve_build_features.dart trigger_codemagic_builds.sh brand_new_script.sh; do
  run_target scripts/ci/custom_lint_baseline.tsv "scripts/ci/$build_file"
  assert_true "android: builds when scripts/ci/$build_file changes" starts_with "run: scripts/ci/$build_file matches"
done

# The Android steps of codemagic.yaml must not call a file that the list calls "other".
ANDROID_STEPS="$(awk '/^ *- name: /{on = /name: (Generate env file|Build Android Debug)$/} on' "$REPO_ROOT/codemagic.yaml")"
STEP_FILES="$(echo "$ANDROID_STEPS" | grep -oE 'scripts/ci/[A-Za-z0-9_.-]+\.(sh|py|dart)' | sort -u)"
STDOUT_TEXT="$STEP_FILES"
assert_true "android: finds the scripts of the Android steps" contains "scripts/ci/generate_env_file.sh"
for step_file in $STEP_FILES; do
  run_target "$step_file"
  assert_true "android: builds when $step_file changes, because an Android step calls it" starts_with "run:"
done

run_target lib/libraries/config/app_config_impl.dart
assert_true "android: skips other files in lib/libraries/config/" starts_with "skip:"

run_target lib/a.dart brand_new_dir/file.txt
assert_true "android: builds for a file the list does not mention" contains "brand_new_dir/file.txt is not listed in android_build_paths.conf"

run_target
assert_true "android: builds when the list is empty" contains "no file differs from main"

PLATFORM=windows
run_target docs/x.md
assert_true "runs for an unknown platform" starts_with "run: \"windows\" is not a known platform"
assert_true "exits 0 for an unknown platform" exit_code_is 0

STDOUT_TEXT="$("$TARGET" --classify docs/x.md 2>&1)"
EXIT_CODE=$?
assert_true "--classify without a platform is a usage error" exit_code_is 2

# Classification against the real repository
for PLATFORM in ios android; do
  for entry in $(cd "$REPO_ROOT" && git ls-tree --name-only HEAD); do
    [ -d "$REPO_ROOT/$entry" ] && entry="$entry/"
    STDOUT_TEXT="$("$TARGET" "$PLATFORM" --classify "$entry" 2>&1)"
    assert_true "$PLATFORM: classifies the top-level path $entry" bash -c "[ '$STDOUT_TEXT' != unknown ]"
  done
done

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
