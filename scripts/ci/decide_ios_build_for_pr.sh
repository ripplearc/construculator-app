#!/bin/bash
set -uo pipefail

# Decide whether a pull request needs the Codemagic iOS debug build, from the
# names of the files it changes. The names come from the GitHub API, so no code
# of the pull request is checked out or run.
# Usage: ./scripts/ci/decide_ios_build_for_pr.sh
#
# Prints one line on stdout, "run: <reason>" or "skip: <reason>", and exits 0.
# The rules are ios_build_needed.sh and ios_build_paths.conf next to this script.
# Anything that goes wrong answers "run": a missing token, a failed request, a
# list that is not an array, or a list GitHub cuts off at 3000 files. A renamed
# file counts under both its old and its new name.
#
# Environment:
#   GH_REPO, GITHUB_TOKEN, PR_NUMBER   required
#   COMMENT_BODY                       "#RunCheck ios" always answers "run"
#   GITHUB_API_URL                     defaults to https://api.github.com

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/runcheck_words.sh
source "$SCRIPT_DIR/runcheck_words.sh"

API_URL="${GITHUB_API_URL:-https://api.github.com}"
FILES_PER_PAGE=100
FILE_LIST_LIMIT=3000
MAX_PAGES=$((FILE_LIST_LIMIT / FILES_PER_PAGE))

run_because() {
  echo "run: $1"
  exit 0
}

if comment_has_runcheck_word ios; then
  run_because "the comment says #RunCheck ios"
fi

[ -n "${GH_REPO:-}" ] && [ -n "${GITHUB_TOKEN:-}" ] && [ -n "${PR_NUMBER:-}" ] ||
  run_because "GH_REPO, GITHUB_TOKEN or PR_NUMBER is not set"

CHANGED_PATHS=""
for PAGE in $(seq 1 "$MAX_PAGES"); do
  PAGE_JSON=$(curl -sS --fail-with-body --max-time 20 \
    -H "Authorization: Bearer $GITHUB_TOKEN" \
    -H "Accept: application/vnd.github+json" \
    "$API_URL/repos/$GH_REPO/pulls/$PR_NUMBER/files?per_page=$FILES_PER_PAGE&page=$PAGE") ||
    run_because "could not read page $PAGE of the changed files"
  jq -e 'type == "array" and all(.[]; (.filename | type) == "string")' <<< "$PAGE_JSON" > /dev/null 2>&1 ||
    run_because "the changed files on page $PAGE are not a list of files"
  PAGE_PATHS=$(jq -r '.[] | .filename, (.previous_filename // empty)' <<< "$PAGE_JSON")
  CHANGED_PATHS="${CHANGED_PATHS}${PAGE_PATHS}"$'\n'
  if [ "$(jq 'length' <<< "$PAGE_JSON")" -lt "$FILES_PER_PAGE" ]; then
    DECISION=$(printf '%s' "${CHANGED_PATHS%$'\n'}" | bash "$SCRIPT_DIR/ios_build_needed.sh") ||
      run_because "the decision script failed"
    case "$DECISION" in
      "run: "* | "skip: "*) echo "$DECISION"; exit 0 ;;
      *) run_because "the decision script gave no answer ($DECISION)" ;;
    esac
  fi
done

run_because "the pull request has $FILE_LIST_LIMIT or more changed files, and GitHub lists no more than that"
