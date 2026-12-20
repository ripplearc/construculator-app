#!/bin/bash
#
# Manual test harness for scripts/ci/check_mutation_timeouts.sh.
#
# Follows the repo's bash test convention (see check_flutter_version_pins_test.sh):
# no shell-test framework, non-zero exit if any case fails. Each case builds a
# small repo layout in a temp directory.
#
# Usage:
#   scripts/ci/check_mutation_timeouts_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/check_mutation_timeouts.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

new_repo() {
  rm -rf "${WORK_DIR}/repo"
  mkdir -p "${WORK_DIR}/repo/test"
}

# add_xml <path under test/> <body inside <commands>>
add_xml() {
  local file="${WORK_DIR}/repo/test/$1"
  mkdir -p "$(dirname "$file")"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<mutations version="1.0">\n    <commands>\n%s\n    </commands>\n</mutations>\n' \
    "$2" >"$file"
}

run_target() {
  OUTPUT="$("$TARGET" "${WORK_DIR}/repo" 2>&1)"
  EXIT_CODE=$?
}

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description}"
    echo "   output: ${OUTPUT}"
    FAILURES=$((FAILURES + 1))
  fi
}

exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }
output_contains() { echo "$OUTPUT" | grep -Fq -- "$1"; }
output_lacks() { ! echo "$OUTPUT" | grep -Fq -- "$1"; }

WITH='       <command group="a" expected-return="0">flutter test --timeout 2s test/a_test.dart</command>'
WITHOUT='       <command group="b" expected-return="0">flutter test test/b_test.dart</command>'

new_repo
add_xml features/auth/mutations/a.xml "$WITH"
add_xml libraries/calc/mutations/b.xml '       <command group="b" expected-return="0">fvm flutter test --timeout=2s test/b_test.dart</command>'
run_target
assert_true "passes when every command has --timeout" exit_code_is 0
assert_true "says how many files it checked" output_contains "in 2 mutation file(s)"

new_repo
add_xml features/auth/mutations/a.xml "$WITH"
add_xml features/auth/mutations/b.xml "$WITHOUT"
run_target
assert_true "fails when one command has no --timeout" exit_code_is 1
assert_true "names the file with no --timeout" output_contains "test/features/auth/mutations/b.xml"
assert_true "shows the command with no --timeout" output_contains "flutter test test/b_test.dart"
assert_true "does not name the file that is fine" output_lacks "mutations/a.xml"
assert_true "tells the reader what to add" output_contains "Add --timeout 2s"

new_repo
add_xml app/mutations/c.xml "$WITH
$WITHOUT"
run_target
assert_true "fails when the second command of a file has no --timeout" exit_code_is 1

new_repo
add_xml features/x/mutations/d.xml '       <command group="d" expected-return="0">env TZ=Pacific/Auckland fvm flutter test test/d_test.dart</command>'
run_target
assert_true "fails on a command with env and fvm in front" exit_code_is 1

new_repo
add_xml features/x/mutations/e.xml '       <command group="e" expected-return="0">flutter test
           test/e_test.dart</command>'
run_target
assert_true "fails on a command split over two lines" exit_code_is 1

new_repo
add_xml features/x/mutations/f.xml "$WITH
       <!-- <command group=\"old\">flutter test test/old_test.dart</command> -->"
run_target
assert_true "ignores a command inside an XML comment" exit_code_is 0

new_repo
add_xml features/x/mutations/g.xml '       <command group="g" expected-return="0">dart run build_runner build</command>'
run_target
assert_true "ignores a command that does not run flutter test" exit_code_is 0

new_repo
add_xml features/x/other/h.xml "$WITHOUT"
run_target
assert_true "ignores XML files outside a mutations folder" exit_code_is 0

new_repo
rmdir "${WORK_DIR}/repo/test"
run_target
assert_true "fails when the test folder is missing" exit_code_is 1

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
