#!/bin/bash
#
# Manual test harness for scripts/ci/trigger_codemagic_builds.sh (CA-1240, CA-1346).
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. curl is replaced by
# a fake on PATH, so no request ever leaves the machine.
#
# Usage:
#   scripts/ci/trigger_codemagic_builds_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="${SCRIPT_DIR}/trigger_codemagic_builds.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "${WORK_DIR}/bin"

# The fake records each request body under $FAKE_CURL_DIR/body.N, every
# argument it was called with under $FAKE_CURL_DIR/args.N, and answers
# according to FAKE_CURL_MODE:
#   ok            200 with a buildId
#   reject_first  HTTP error for the first request only, then ok
#   no_build_id   200 without a buildId
cat >"${WORK_DIR}/bin/curl" <<'EOF'
#!/bin/bash
n=$(find "$FAKE_CURL_DIR" -name 'body.*' | wc -l | tr -d ' ')
printf '%s\n' "$@" >"$FAKE_CURL_DIR/args.$((n + 1))"
body=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "-d" ]; then
    body="$2"
    shift
  fi
  shift
done
count=$(find "$FAKE_CURL_DIR" -name 'body.*' | wc -l | tr -d ' ')
count=$((count + 1))
echo "$body" >"$FAKE_CURL_DIR/body.$count"
case "$FAKE_CURL_MODE" in
  reject_first)
    if [ "$count" -eq 1 ]; then
      echo '{"message":"unauthorized"}'
      exit 22
    fi
    echo "{\"buildId\":\"build-$count\"}"
    ;;
  no_build_id)
    echo '{}'
    ;;
  *)
    echo "{\"buildId\":\"build-$count\"}"
    ;;
esac
EOF
chmod +x "${WORK_DIR}/bin/curl"

# run_target <mode> <args...>
#
# Runs the target with a clean request log and the fake curl first on PATH.
# Sets OUTPUT and EXIT_CODE.
run_target() {
  local mode="$1"
  shift
  rm -rf "${WORK_DIR}/calls"
  mkdir -p "${WORK_DIR}/calls"
  rm -f "${WORK_DIR}/summary.md"
  OUTPUT="$(
    cd "$WORK_DIR" &&
      PATH="${WORK_DIR}/bin:${PATH}" \
      FAKE_CURL_DIR="${WORK_DIR}/calls" \
      FAKE_CURL_MODE="$mode" \
      GITHUB_STEP_SUMMARY="${WORK_DIR}/summary.md" \
      "$TARGET" "$@" 2>&1
  )"
  EXIT_CODE=$?
}

request_count() {
  find "${WORK_DIR}/calls" -name 'body.*' | wc -l | tr -d ' '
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
requests_sent() { [ "$(request_count)" -eq "$1" ]; }
summary_contains() { grep -Fq -- "$1" "${WORK_DIR}/summary.md"; }
args_contain() { grep -Fxq -- "$2" "${WORK_DIR}/calls/args.$1"; }
body_field_is() { [ "$(jq -r "$2" "${WORK_DIR}/calls/body.$1")" = "$3" ]; }

export CODEMAGIC_API_TOKEN="test-token"
export CODEMAGIC_APP_ID="test-app"

run_target ok feature/x android-debug-build ios-debug-build
assert_true "starts every workflow when the API accepts them" exit_code_is 0
assert_true "sends one request per workflow" requests_sent 2
assert_true "sends the workflow id" body_field_is 2 .workflowId ios-debug-build
assert_true "sends the app id" body_field_is 1 .appId test-app
assert_true "disables FORCE_FAIL" body_field_is 2 .environment.variables.FORCE_FAIL false
assert_true "records each started build in the job summary" summary_contains "Started \`ios-debug-build\` on \`feature/x\`: build \`build-2\`"
assert_true "sends the token header" args_contain 1 "x-auth-token: test-token"
assert_true "posts to /builds" args_contain 1 "https://api.codemagic.io/builds"
assert_true "fails on an HTTP error" args_contain 1 "--fail-with-body"

# shellcheck disable=SC2016 # the shell metacharacters must stay literal
HOSTILE_BRANCH='a";touch pwned;"$(touch pwned)'
run_target ok "$HOSTILE_BRANCH" ios-debug-build
assert_true "keeps a hostile branch name as plain data" body_field_is 1 .branch "$HOSTILE_BRANCH"
assert_true "does not run commands hidden in a branch name" test ! -e "${WORK_DIR}/pwned"

run_target reject_first feature/x android-debug-build ios-debug-build
assert_true "fails when Codemagic rejects a request" exit_code_is 1
assert_true "still tries the remaining workflows after a rejection" requests_sent 2
assert_true "reports the rejected workflow" output_contains "Codemagic rejected android-debug-build"
assert_true "records the rejection in the job summary" summary_contains "\`android-debug-build\` was not started"

run_target no_build_id feature/x ios-debug-build
assert_true "fails when the response has no buildId" exit_code_is 1
assert_true "records a missing buildId in the job summary" \
  summary_contains "\`ios-debug-build\` returned no buildId"

run_target ok "" android-debug-build
assert_true "rejects an empty branch" exit_code_is 2

unset CODEMAGIC_API_TOKEN CODEMAGIC_APP_ID

run_target ok feature/x ios-debug-build
assert_true "fails loudly when the token is missing" exit_code_is 1
assert_true "names the missing token" output_contains "CODEMAGIC_API_TOKEN is not set"
assert_true "sends nothing when the token is missing" requests_sent 0

CODEMAGIC_API_TOKEN="test-token" CODEMAGIC_APP_ID="" run_target ok feature/x android-debug-build
assert_true "names the missing app id" output_contains "CODEMAGIC_APP_ID is not set"

DRY_RUN=true run_target ok feature/x android-debug-build ios-debug-build
assert_true "dry run succeeds without credentials" exit_code_is 0
assert_true "dry run sends nothing" requests_sent 0
assert_true "dry run names the workflow it would start" output_contains "would start ios-debug-build on feature/x"
assert_true "records the dry run in the job summary" \
  summary_contains "DRY RUN: would start \`android-debug-build\`"
assert_true "dry run shows the request body" output_contains '"workflowId":"ios-debug-build","branch":"feature/x"' 

export CODEMAGIC_API_TOKEN="test-token"
export CODEMAGIC_APP_ID="test-app"

SKIP_WORKFLOWS="android-debug-build" run_target ok feature/x android-debug-build ios-debug-build
assert_true "starts the remaining workflows when one is skipped" exit_code_is 0
assert_true "sends one request fewer" requests_sent 1
assert_true "does not send the skipped workflow" body_field_is 1 .workflowId ios-debug-build
assert_true "says which workflow it skipped" output_contains "Skipping android-debug-build"
assert_true "records the skip in the job summary" summary_contains "Skipped \`android-debug-build\`"

SKIP_WORKFLOWS="android-debug-build ios-debug-build" run_target ok feature/x android-debug-build ios-debug-build
assert_true "can skip more than one workflow" requests_sent 0

SKIP_WORKFLOWS="android" run_target ok feature/x android-debug-build
assert_true "skips only an exact workflow id" requests_sent 1

SKIP_WORKFLOWS="" run_target ok feature/x android-debug-build ios-debug-build
assert_true "an empty skip list skips nothing" requests_sent 2

run_target ok feature/x
assert_true "rejects a call with no workflow ids" exit_code_is 2

# Codemagic costs money. Nothing may start one of these from GitHub.
for paid in comprehensive-check pre-check periodic-check dogfood-release "ios-debug-build comprehensive-check" ""; do
  run_target ok feature/x "$paid"
  assert_true "refuses \"$paid\"" exit_code_is 1
  assert_true "sends nothing for \"$paid\"" requests_sent 0
done
assert_true "records the refusal in the job summary" summary_contains "was not started: only the iOS build"
DRY_RUN=true run_target ok feature/x comprehensive-check
assert_true "refuses the Comprehensive Check in a dry run too" exit_code_is 1
run_target ok feature/x comprehensive-check ios-debug-build
assert_true "starts the iOS build next to a refused workflow" body_field_is 1 .workflowId ios-debug-build
assert_true "and sends only this one" requests_sent 1

assert_true "the #RunCheck workflow starts only the iOS build" \
  test "$(grep -F 'trigger_codemagic_builds.sh' "$REPO_ROOT/.github/workflows/run_c_check.yml" | sed 's/^ *//')" \
  = 'run: bash scripts/ci/trigger_codemagic_builds.sh "$BRANCH_NAME" ios-debug-build'

# has_lines <file> <line>...: these lines follow each other in the file, whatever
# the indentation.
has_lines() {
  local file="$1" text
  shift
  text="$(printf '%s\n' "$@")"
  [[ $'\n'"$(sed 's/^ *//' "$file")"$'\n' == *$'\n'"$text"$'\n'* ]]
}
RUNCHECK_YML="$REPO_ROOT/.github/workflows/run_c_check.yml"
# shellcheck disable=SC2016 # the lines of the workflow must stay literal
{
  assert_true "the first job gives on only the answer of its access step" \
    has_lines "$RUNCHECK_YML" 'outputs:' 'allowed: ${{ steps.access.outputs.allowed }}'
  assert_true "the access step asks for the person who wrote or edited the comment" \
    has_lines "$RUNCHECK_YML" 'PERSON: ${{ github.event.sender.login }}' 'run: |' \
    'ALLOWED=$(bash scripts/ci/has_write_access.sh "$PERSON")' 'echo "allowed=$ALLOWED" >> "$GITHUB_OUTPUT"'
  assert_true "only the access step says who is allowed" \
    test "$(grep -c 'allowed=' "$RUNCHECK_YML")" -eq 1
  assert_true "the second job waits for a yes of the first job" \
    has_lines "$RUNCHECK_YML" 'trigger:' 'needs: author' "if: needs.author.outputs.allowed == 'true'"
  assert_true "the iOS build starts only when it is needed" \
    has_lines "$RUNCHECK_YML" '- name: Start the iOS build on Source Branch' \
    "if: \"startsWith(steps.ios.outputs.decision, 'run: ')\"" 'env:'
  assert_true "the text of the comment reaches a script only as COMMENT_BODY, never as a command" \
    test -z "$(grep -E 'comment\.body|inputs\.comment' "$RUNCHECK_YML" |
      grep -vE '^ *(COMMENT_BODY: \$\{\{ github\.event\.comment\.body \|\| inputs\.comment \}\}|!?contains\(github\.event\.comment\.body, .*)$')"
}
assert_true "no workflow calls Codemagic past the script" \
  test -z "$(grep -rlE 'api\.codemagic\.io|CODEMAGIC_API_URL' "$REPO_ROOT/.github")"
assert_true "a #RunCheck comment starts the workflow" \
  grep -Fq "contains(github.event.comment.body, '#RunCheck') &&" "$REPO_ROOT/.github/workflows/run_c_check.yml"
assert_true "a #RunCheck comment with --avis starts no Codemagic build, whatever the spaces" \
  grep -Fq "!contains(github.event.comment.body, '--avis'))" "$REPO_ROOT/.github/workflows/run_c_check.yml"
assert_true "the nightly build still starts the iOS build, which then always builds" \
  grep -Fq "trigger_codemagic_builds.sh main ios-debug-build" "$REPO_ROOT/.github/workflows/nightly_ios_build.yml"
assert_true "the nightly Android build starts android-debug-build on main" \
  grep -Fq "trigger_codemagic_builds.sh main android-debug-build" "$REPO_ROOT/.github/workflows/nightly_android_build.yml"

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"

