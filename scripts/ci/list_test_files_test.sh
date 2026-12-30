#!/bin/bash
#
# Manual test harness for scripts/ci/list_test_files.sh (CA-1715).
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. The search runs in a
# temporary git repository. The last cases read the real callers.
#
# Usage:
#   scripts/ci/list_test_files_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
TARGET="${SCRIPT_DIR}/list_test_files.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

add_file() {
  mkdir -p "${WORK_DIR}/$(dirname "$1")"
  echo "$1" >"${WORK_DIR}/$1"
}

commit_all() {
  git -C "$WORK_DIR" add -A
  git -C "$WORK_DIR" commit -q -m "$1"
}

run_target() {
  OUTPUT="$(cd "$WORK_DIR" && "$TARGET" "$@" 2>"${WORK_DIR}/.git/stderr")"
  EXIT_CODE=$?
}

assert_equals() {
  if [ "$2" = "$3" ]; then
    echo "✅ PASS: $1"
  else
    echo "❌ FAIL: $1"
    echo "   expected: $2"
    echo "   actual:   $3"
    FAILURES=$((FAILURES + 1))
  fi
}

git init -q -b main "$WORK_DIR"

run_target unit
assert_equals "fails when there is no test folder" 1 "$EXIT_CODE"

add_file test/app/shell/shell_module_helper.dart
run_target unit
assert_equals "fails when no test file is found" 1 "$EXIT_CODE"
assert_equals "says which kind was not found" \
  "❌ No unit test files found under test/." "$(cat "${WORK_DIR}/.git/stderr")"

add_file test/features/auth/units/auth_bloc_test.dart
run_target screenshot
assert_equals "fails when there are unit tests but no screenshot test" 1 "$EXIT_CODE"

add_file test/app/app_module_test.dart
add_file test/app/shell/shell_module_test.dart
add_file test/features/auth/widgets/pages/login_page_test.dart
add_file test/new_area/deep/folder/new_test.dart
add_file test/features/auth/units/fake_auth.dart
add_file test/features/auth/screenshots/login_screenshot_test.dart
add_file test/app/shell/screenshots/app_shell_screenshot_test.dart
add_file test/app/shell/screenshots/goldens/app_shell.png
add_file integration_test/login_test.dart
commit_all "main"

run_target unit
assert_equals "lists every test outside a screenshots folder, whatever the folder name" \
  "test/app/app_module_test.dart
test/app/shell/shell_module_test.dart
test/features/auth/units/auth_bloc_test.dart
test/features/auth/widgets/pages/login_page_test.dart
test/new_area/deep/folder/new_test.dart" "$OUTPUT"
assert_equals "succeeds for unit tests" 0 "$EXIT_CODE"

run_target screenshot
assert_equals "lists the tests of every screenshots folder" \
  "test/app/shell/screenshots/app_shell_screenshot_test.dart
test/features/auth/screenshots/login_screenshot_test.dart" "$OUTPUT"

BASE="$(git -C "$WORK_DIR" rev-parse HEAD)"

run_target unit --changed-since "$BASE"
assert_equals "lists nothing when no test changed" "" "$OUTPUT"
assert_equals "succeeds when no test changed" 0 "$EXIT_CODE"

echo "changed" >>"${WORK_DIR}/test/app/shell/shell_module_test.dart"
echo "changed" >>"${WORK_DIR}/test/features/auth/units/fake_auth.dart"
echo "changed" >>"${WORK_DIR}/test/app/shell/screenshots/app_shell_screenshot_test.dart"
echo "changed" >>"${WORK_DIR}/integration_test/login_test.dart"
rm "${WORK_DIR}/test/app/app_module_test.dart"
add_file test/features/auth/units/café_test.dart
commit_all "feature"

run_target unit --changed-since "$BASE"
assert_equals "lists only the changed and added unit tests" \
  "test/app/shell/shell_module_test.dart
test/features/auth/units/café_test.dart" "$OUTPUT"

run_target screenshot --changed-since "$BASE"
assert_equals "lists only the changed screenshot tests" \
  "test/app/shell/screenshots/app_shell_screenshot_test.dart" "$OUTPUT"

run_target unit --changed-since no-such-commit
assert_equals "fails when the commit does not exist" "true" \
  "$([ "$EXIT_CODE" -ne 0 ] && echo true)"

run_target widgets
assert_equals "rejects an unknown kind" 2 "$EXIT_CODE"
run_target
assert_equals "rejects a missing kind" 2 "$EXIT_CODE"
run_target unit --changed-since
assert_equals "rejects a missing commit" 2 "$EXIT_CODE"

callers_of() {
  grep -c "list_test_files.sh\"* $2" "${REPO_ROOT}/$1"
}
assert_equals "both full checks in codemagic.yaml use the unit list" 2 \
  "$(callers_of codemagic.yaml unit)"
assert_equals "both full checks in codemagic.yaml use the screenshot list" 2 \
  "$(callers_of codemagic.yaml screenshot)"
assert_equals "run_check.sh uses the unit list for the changed and the full run" 2 \
  "$(callers_of scripts/run_check.sh unit)"
assert_equals "run_check.sh uses the screenshot list" 1 \
  "$(callers_of scripts/run_check.sh screenshot)"
assert_equals "the changed-tests check uses the unit list" 1 \
  "$(callers_of scripts/ci/run_changed_tests_with_coverage.sh unit)"

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
