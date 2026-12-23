#!/bin/bash
#
# Manual test harness for scripts/ci/post_ios_skip_status.sh.
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. curl is replaced by
# a fake on PATH that records the URL and the request body.
#
# Usage:
#   scripts/ci/post_ios_skip_status_test.sh

set -uo pipefail

unset TARGET_URL

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/post_ios_skip_status.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "${WORK_DIR}/bin" "${WORK_DIR}/fake"

cat >"${WORK_DIR}/bin/curl" <<'EOF2'
#!/bin/bash
body=""
url=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "-d" ]; then body="$2"; shift; fi
  url="$1"
  shift
done
echo "$url" >"$FAKE_DIR/url"
echo "$body" >"$FAKE_DIR/body"
if [ "${FAKE_CURL_FAIL:-false}" = "true" ]; then
  echo '{"message":"Resource not accessible by integration"}'
  exit 22
fi
echo '{"id":1}'
EOF2
chmod +x "${WORK_DIR}/bin/curl"

run_target() {
  rm -f "${WORK_DIR}"/fake/*
  OUTPUT="$(
    cd "$WORK_DIR" &&
      PATH="${WORK_DIR}/bin:${PATH}" FAKE_DIR="${WORK_DIR}/fake" \
      GH_REPO="owner/repo" GITHUB_TOKEN="token" \
      "$TARGET" "$@" 2>&1
  )"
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
nothing_posted() { [ ! -e "${WORK_DIR}/fake/url" ]; }
posted_url_is() { [ "$(cat "${WORK_DIR}/fake/url")" = "$1" ]; }
body_field_is() { [ "$(jq -r ".$1" "${WORK_DIR}/fake/body")" = "$2" ]; }

run_target abc123 "skip: no iOS-related files changed (3 files checked)"
assert_true "posts the status" exit_code_is 0
assert_true "posts to the commit's status endpoint" posted_url_is "https://api.github.com/repos/owner/repo/statuses/abc123"
assert_true "names the status like the required check" body_field_is context "Ios Debug Build"
assert_true "reports success" body_field_is state success
assert_true "explains why no build ran" body_field_is description "No iOS build needed. no iOS-related files changed (3 files checked)"
assert_true "sends no link without one" body_field_is target_url null

TARGET_URL="https://github.com/owner/repo/actions/runs/9" run_target abc123 "skip: nothing"
assert_true "sends the link when given" body_field_is target_url "https://github.com/owner/repo/actions/runs/9"

run_target abc123 "skip: $(printf 'x%.0s' $(seq 1 300))"
assert_true "cuts the description to 140 characters" test "$(jq -r '.description | length' "${WORK_DIR}/fake/body")" -eq 140

run_target abc123 "run: ios/Podfile matches ios/"
assert_true "a run decision is not an error" exit_code_is 0
assert_true "a run decision posts nothing" nothing_posted

run_target abc123 ""
assert_true "an empty decision posts nothing" nothing_posted

run_target abc123 "skipped"
assert_true "text that is not a skip line posts nothing" nothing_posted

FAKE_CURL_FAIL=true run_target abc123 "skip: nothing"
assert_true "fails when GitHub rejects the status" exit_code_is 1
assert_true "shows GitHub's reason" output_contains "Resource not accessible by integration"

DRY_RUN=true run_target abc123 "skip: nothing"
assert_true "a dry run succeeds" exit_code_is 0
assert_true "a dry run posts nothing" nothing_posted
assert_true "a dry run shows the request" output_contains '"state":"success"'

run_target
assert_true "rejects a missing commit argument" exit_code_is 2

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
