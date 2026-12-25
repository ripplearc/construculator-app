#!/bin/bash
#
# Manual test harness for scripts/ci/generate_env_file.sh (CA-1415).
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. Each case runs the
# script with a clean environment inside an empty temp directory.
#
# Usage:
#   scripts/ci/generate_env_file_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/generate_env_file.sh"
TEST_DSN="https://key@sentry.example.com/1"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# run_target <environment> <dsn>
run_target() {
  rm -rf "${WORK_DIR}/repo"
  mkdir -p "${WORK_DIR}/repo"
  OUTPUT="$(cd "${WORK_DIR}/repo" && env -i PATH="$PATH" ENVIRONMENT="$1" SENTRY_DSN="$2" bash "$TARGET" 2>&1)"
  EXIT_CODE=$?
}

# run_target_without_dsn <environment>
run_target_without_dsn() {
  rm -rf "${WORK_DIR}/repo"
  mkdir -p "${WORK_DIR}/repo"
  OUTPUT="$(cd "${WORK_DIR}/repo" && env -i PATH="$PATH" ENVIRONMENT="$1" bash "$TARGET" 2>&1)"
  EXIT_CODE=$?
}

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description} (exit ${EXIT_CODE})"
    echo "   output: ${OUTPUT}"
    FAILURES=$((FAILURES + 1))
  fi
}

exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }
output_contains() { echo "$OUTPUT" | grep -Fq -- "$1"; }
env_file_exists() { [ -f "${WORK_DIR}/repo/assets/env/$1" ]; }
env_file_missing() { [ ! -e "${WORK_DIR}/repo/assets/env/$1" ]; }
env_file_contains() { grep -Fxq -- "$2" "${WORK_DIR}/repo/assets/env/$1"; }

echo "--- An empty DSN stops a qa or prod build ---"
for environment in qa prod; do
  run_target "$environment" ""
  assert_true "${environment} fails" exit_code_is 1
  assert_true "${environment} names the variable and environment" \
    output_contains "SENTRY_DSN is not set; a ${environment} build"
  assert_true "${environment} writes no env file" env_file_missing ".env.${environment}"
done

echo "--- A DSN of only spaces, or no variable at all, also stops the build ---"
for environment in qa prod; do
  run_target "$environment" "   "
  assert_true "${environment} with only spaces fails" exit_code_is 1

  run_target_without_dsn "$environment"
  assert_true "${environment} with no SENTRY_DSN fails" exit_code_is 1
done

echo "--- An empty DSN is allowed for dev and perf ---"
run_target dev ""
assert_true "dev passes" exit_code_is 0
assert_true "dev warns" output_contains "WARNING: SENTRY_DSN is not set"
assert_true "dev writes .env.dev" env_file_exists .env.dev

run_target perf ""
assert_true "perf passes" exit_code_is 0
assert_true "perf writes .env.dev" env_file_exists .env.dev

run_target dev "   "
assert_true "dev with only spaces reports Sentry as disabled" output_contains "Sentry: Disabled"

echo "--- A configured DSN reaches the env file ---"
for environment in qa prod; do
  run_target "$environment" "$TEST_DSN"
  assert_true "${environment} with a DSN passes" exit_code_is 0
  assert_true "${environment} writes the DSN" \
    env_file_contains ".env.${environment}" "SENTRY_DSN=\"${TEST_DSN}\""
done

run_target perf "$TEST_DSN"
assert_true "perf drops a configured DSN" env_file_contains .env.dev 'SENTRY_DSN=""'

if [[ "$FAILURES" -gt 0 ]]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi

echo "✅ All generate_env_file.sh cases behaved as expected"
