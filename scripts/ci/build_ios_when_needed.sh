#!/bin/bash
set -uo pipefail

# Last step of the Pre-check: build iOS unless the first step decided to skip it.
# Usage: ./scripts/ci/build_ios_when_needed.sh <branch> <decision-file> [commit]
#
# <decision-file> holds the line decide_ios_build.sh printed. Only a line that
# starts with "skip:" skips. A missing, empty or unreadable file, and any other
# text, starts the Mac build and waits for it (start_ios_build_and_wait.sh), so
# the decision cannot come from anywhere but that file. [commit] is passed on, so a
# start-only caller does not start a second Mac build for a commit that has one running.
#
# Environment:
#   CODEMAGIC_API_TOKEN   required when the build runs
#   CODEMAGIC_APP_ID      the Codemagic app id; CM_PROJECT_ID is used when it is empty

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  echo "Usage: $0 <branch> <decision-file> [commit]" >&2
  exit 2
fi
BRANCH="$1"
DECISION_FILE="$2"
COMMIT="${3:-}"

DECISION=$(cat "$DECISION_FILE" 2> /dev/null) || DECISION=""
case "$DECISION" in
  "skip:"*)
    echo "Skipped: $DECISION"
    exit 0
    ;;
esac

export CODEMAGIC_APP_ID="${CODEMAGIC_APP_ID:-${CM_PROJECT_ID:-}}"
exec bash "$SCRIPT_DIR/start_ios_build_and_wait.sh" "$BRANCH" "$COMMIT"
