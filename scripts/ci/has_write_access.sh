#!/bin/bash
set -euo pipefail

# Say whether a person may start a paid build: "true" for write access to the
# repository, else "false".
# Usage: ./scripts/ci/has_write_access.sh <github-login>
#
# This asks GitHub for the person's access. The field author_association of a
# comment is not enough: people who keep their membership of the organization
# private can show up there as CONTRIBUTOR, like any stranger with one merged
# pull request.
#
# Prints exactly one word on stdout. When GitHub gives no clear answer, it prints
# "false" and exits 1. So a problem never starts a paid build, and the job is red.
#
# Environment:
#   GH_REPO, GITHUB_TOKEN   required
#   GITHUB_API_URL          defaults to https://api.github.com

: "${GH_REPO:?GH_REPO is not set}"
: "${GITHUB_TOKEN:?GITHUB_TOKEN is not set}"

LOGIN="${1:-}"
API_URL="${GITHUB_API_URL:-https://api.github.com}"

if ! [[ "$LOGIN" =~ ^[A-Za-z0-9_-]+$ ]]; then
  echo "This is not a GitHub login. No access." >&2
  echo false
  exit 0
fi

if ! RESPONSE=$(curl -sS --fail-with-body --max-time 20 \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  "$API_URL/repos/$GH_REPO/collaborators/$LOGIN/permission"); then
  echo "GitHub did not say which access $LOGIN has: $RESPONSE" >&2
  echo false
  exit 1
fi

# GitHub answers "write" here for the role "maintain" too.
case "$(jq -r '.permission // empty' <<< "$RESPONSE" 2> /dev/null || true)" in
  admin | write) echo true ;;
  read | none) echo false ;;
  *)
    echo "GitHub did not say which access $LOGIN has: $RESPONSE" >&2
    echo false
    exit 1
    ;;
esac
