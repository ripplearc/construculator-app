#!/bin/bash
set -uo pipefail

# Start the ios-debug-build workflow through the Codemagic API and wait for it to end.
# Usage: ./scripts/ci/start_ios_build_and_wait.sh <branch> [commit]
#
# Exits 0 only when the Mac build finished successfully. Every other end fails the
# calling build: a failed, canceled or timed out Mac build, an unknown status, a
# Codemagic API error (on start or while waiting), or no end after MAX_POLLS
# polls. Whenever the script stops while the Mac build may still be running (a
# polling error, the last poll, an unknown status word or SIGTERM; SIGINT takes
# the same path but is not tested) it tries to cancel that build.
#
# Environment:
#   CODEMAGIC_API_TOKEN, CODEMAGIC_APP_ID  required
#   CODEMAGIC_API_URL                      defaults to https://api.codemagic.io
#   POLL_INTERVAL_SECONDS                  seconds between polls, defaults to 30
#   MAX_POLLS                              polls before giving up, defaults to 90
#                                          (45 minutes at the default interval)
#   WAIT_FOR_IOS_BUILD                     "false" starts the Mac build and exits 0
#                                          at once, without waiting or cancelling it.
#                                          The Mac build posts its own "Ios Debug Build"
#                                          check, so the caller need not wait for it.
#                                          Any other value waits. When [commit] is
#                                          given too, it does not start a second Mac
#                                          build while one for that commit is unfinished.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

BRANCH="${1:-}"
COMMIT="${2:-}"
if [ -z "$BRANCH" ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 <branch> [commit]" >&2
  exit 2
fi

: "${CODEMAGIC_API_TOKEN:?CODEMAGIC_API_TOKEN is not set}"
: "${CODEMAGIC_APP_ID:?CODEMAGIC_APP_ID is not set}"

API_URL="${CODEMAGIC_API_URL:-https://api.codemagic.io}"
POLL_INTERVAL_SECONDS="${POLL_INTERVAL_SECONDS:-30}"
MAX_POLLS="${MAX_POLLS:-90}"
WORKFLOW_ID="ios-debug-build"

BUILD_ID=""
BUILD_MAY_BE_RUNNING=false

# shellcheck disable=SC2329 # runs from the EXIT trap
cancel_unfinished_build() {
  if [ "$BUILD_MAY_BE_RUNNING" = "true" ]; then
    bash "$SCRIPT_DIR/cancel_codemagic_builds.sh" "$BUILD_ID"
  fi
}
trap cancel_unfinished_build EXIT

fail() {
  echo "❌ $1"
  exit 1
}

# A start-only caller can finish before the Mac build does, and #RunCheck force then
# calls this script again on the same commit.
ios_build_already_running_for() {
  local builds
  builds=$(bash "$SCRIPT_DIR/list_codemagic_builds.sh" "$BRANCH" 2> /dev/null) ||
    fail "Could not list the builds of $BRANCH to look for a running $WORKFLOW_ID"
  jq -e --arg workflow "$WORKFLOW_ID" --arg commit "$1" \
    'any(.[]; .workflow == $workflow and .commit == $commit and
      (.status | IN("queued", "preparing", "fetching", "testing", "building", "publishing", "finishing")))' \
    <<< "$builds" > /dev/null
}

if [ "${WAIT_FOR_IOS_BUILD:-true}" = "false" ] && [ -n "$COMMIT" ] && ios_build_already_running_for "$COMMIT"; then
  echo "An $WORKFLOW_ID build for $COMMIT is already running. Not starting another."
  exit 0
fi

BODY=$(jq -nc \
  --arg appId "$CODEMAGIC_APP_ID" \
  --arg workflowId "$WORKFLOW_ID" \
  --arg branch "$BRANCH" \
  '{appId: $appId, workflowId: $workflowId, branch: $branch}')

RESPONSE=$(curl -sS --fail-with-body --max-time 30 -X POST \
  -H "Content-Type: application/json" \
  -H "x-auth-token: $CODEMAGIC_API_TOKEN" \
  -d "$BODY" \
  "$API_URL/builds") ||
  fail "Codemagic rejected $WORKFLOW_ID on $BRANCH: $(head -c 300 <<< "$RESPONSE")"
BUILD_ID=$(jq -er '.buildId' <<< "$RESPONSE") ||
  fail "No buildId in the Codemagic response for $WORKFLOW_ID: $(head -c 300 <<< "$RESPONSE")"
case "$BUILD_ID" in
  "" | *[!A-Za-z0-9]*) fail "The buildId Codemagic sent is not an id: $BUILD_ID" ;;
esac
BUILD_MAY_BE_RUNNING=true
echo "Started $WORKFLOW_ID on $BRANCH: build $BUILD_ID"

if [ "${WAIT_FOR_IOS_BUILD:-true}" = "false" ]; then
  BUILD_MAY_BE_RUNNING=false
  echo "Not waiting for build $BUILD_ID: it posts its own Ios Debug Build check"
  exit 0
fi

for ((POLL = 1; POLL <= MAX_POLLS; POLL++)); do
  RESPONSE=$(curl -sS --fail-with-body --max-time 30 \
    -H "x-auth-token: $CODEMAGIC_API_TOKEN" \
    "$API_URL/builds/$BUILD_ID") ||
    fail "Could not read build $BUILD_ID while waiting: $(head -c 300 <<< "$RESPONSE")"
  STATUS=$(jq -er '.build.status' <<< "$RESPONSE") ||
    fail "No build status in the Codemagic response for build $BUILD_ID: $(head -c 300 <<< "$RESPONSE")"

  case "$STATUS" in
    finished)
      BUILD_MAY_BE_RUNNING=false
      echo "✅ $WORKFLOW_ID build $BUILD_ID finished"
      exit 0
      ;;
    queued | preparing | fetching | testing | building | publishing | finishing)
      echo "$WORKFLOW_ID build $BUILD_ID is $STATUS (poll $POLL of $MAX_POLLS)"
      [ "$POLL" -lt "$MAX_POLLS" ] && sleep "$POLL_INTERVAL_SECONDS"
      ;;
    failed | canceled | timeout | skipped)
      BUILD_MAY_BE_RUNNING=false
      fail "$WORKFLOW_ID build $BUILD_ID ended with status $STATUS"
      ;;
    *)
      fail "$WORKFLOW_ID build $BUILD_ID ended with status $STATUS, a word this script does not know"
      ;;
  esac
done

fail "$WORKFLOW_ID build $BUILD_ID did not end within $MAX_POLLS polls"
