#!/bin/bash
set -euo pipefail

# Report "Ios Debug Build" as passed on a commit that needs no iOS build.
# Usage: ./scripts/ci/post_ios_skip_status.sh <commit-sha> "<decision line>"
#
# Posts a commit status named "Ios Debug Build" with the state success, and only
# when the decision line starts with "skip:". Any other line, including an empty
# one, posts nothing, so a missing answer can never turn the check green. When
# the decision is "run", Codemagic alone posts the check of this name. If a skip
# status is already on the commit, GitHub needs it and the Codemagic check to
# pass, so a failed Mac build still blocks the merge.
#
# Environment:
#   GH_REPO, GITHUB_TOKEN   required unless DRY_RUN=true (needs statuses: write)
#   TARGET_URL              optional link shown next to the status
#   GITHUB_API_URL          defaults to https://api.github.com
#   DRY_RUN=true            print the request body and send nothing

STATUS_CONTEXT="Ios Debug Build"

COMMIT_SHA="${1:-}"
DECISION="${2:-}"
if [ -z "$COMMIT_SHA" ]; then
  echo "Usage: $0 <commit-sha> \"<decision line>\"" >&2
  exit 2
fi

case "$DECISION" in
  "skip: "*) ;;
  *)
    echo "The decision is not a skip ($DECISION). No status posted."
    exit 0
    ;;
esac

BODY=$(jq -nc \
  --arg context "$STATUS_CONTEXT" \
  --arg description "No iOS build needed. ${DECISION#skip: }" \
  --arg targetUrl "${TARGET_URL:-}" \
  '{state: "success", context: $context, description: $description[0:140]}
   + (if $targetUrl == "" then {} else {target_url: $targetUrl} end)')

if [ "${DRY_RUN:-false}" = "true" ]; then
  echo "DRY RUN: would post to $COMMIT_SHA: $BODY"
  exit 0
fi

: "${GH_REPO:?GH_REPO is not set}"
: "${GITHUB_TOKEN:?GITHUB_TOKEN is not set}"

API_URL="${GITHUB_API_URL:-https://api.github.com}"
if ! RESPONSE=$(curl -sS --fail-with-body -X POST \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  -d "$BODY" \
  "$API_URL/repos/$GH_REPO/statuses/$COMMIT_SHA"); then
  echo "❌ GitHub rejected the \"$STATUS_CONTEXT\" status on $COMMIT_SHA: $RESPONSE"
  exit 1
fi
echo "✅ Posted \"$STATUS_CONTEXT\" as success on $COMMIT_SHA"
