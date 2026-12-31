#!/bin/bash
set -uo pipefail

# Decide whether a pull request needs a platform build, from the names of the
# files it changes. The names come from the GitHub API, so no code of the pull
# request is checked out or run.
# Usage: ./scripts/ci/decide_build_for_pr.sh <ios|android>
#
#   ios       the Codemagic ios-debug-build workflow
#   android   the "Build Android Debug" step of the Comprehensive Check. No
#             workflow asks for it now: our own build machine decides with
#             build_needed.sh and the same list of files
#
# Prints one line on stdout, "run: <reason>" or "skip: <reason>", and exits 0.
# The rules are build_needed.sh and <platform>_build_paths.conf next to this
# script. An unknown platform answers "run".
# Anything that goes wrong answers "run": a missing token, a failed request, a
# list that is not an array, or a list GitHub cuts off at 3000 files. A renamed
# file counts under both its old and its new name. A pull request that does not
# target main (a stacked pull request) is measured against main with the compare
# API, so the files of the branches below it count too, and a stack of 300 or
# more changed files answers "run". It also answers "run" when the head commit is
# no longer HEAD_SHA, when the pull request is read at the start or again just
# before the answer, because the files then belong to another commit.
#
# Environment:
#   GH_REPO, GITHUB_TOKEN, PR_NUMBER   required
#   HEAD_SHA                           the commit the answer is for, required
#   COMMENT_BODY                       "#RunCheck <platform>" always answers "run"
#   GITHUB_API_URL                     defaults to https://api.github.com

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/runcheck_words.sh
source "$SCRIPT_DIR/runcheck_words.sh"

API_URL="${GITHUB_API_URL:-https://api.github.com}"
BASE_BRANCH=main
FILES_PER_PAGE=100
FILE_LIST_LIMIT=3000
COMPARE_FILE_LIMIT=300
MAX_PAGES=$((FILE_LIST_LIMIT / FILES_PER_PAGE))

run_because() {
  echo "run: $1"
  exit 0
}

PLATFORM="${1:-}"
case "$PLATFORM" in
  ios | android) ;;
  *) run_because "\"$PLATFORM\" is not a known platform" ;;
esac

if comment_has_runcheck_word "$PLATFORM"; then
  run_because "the comment says #RunCheck $PLATFORM"
fi

[ -n "${GH_REPO:-}" ] && [ -n "${GITHUB_TOKEN:-}" ] && [ -n "${PR_NUMBER:-}" ] && [ -n "${HEAD_SHA:-}" ] ||
  run_because "GH_REPO, GITHUB_TOKEN, PR_NUMBER or HEAD_SHA is not set"

PR_JSON=$(curl -sS --fail-with-body --max-time 20 \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  "$API_URL/repos/$GH_REPO/pulls/$PR_NUMBER") ||
  run_because "could not read the pull request"
PR_BASE=$(jq -er '.base.ref' <<< "$PR_JSON") || run_because "the pull request has no base branch"
PR_HEAD=$(jq -er '.head.sha' <<< "$PR_JSON") || run_because "the pull request has no head commit"
[ "$PR_HEAD" = "$HEAD_SHA" ] ||
  run_because "the pull request head moved from $HEAD_SHA to $PR_HEAD while the files were read"

# Run because the head moved, when the pull request is read again just before
# the answer. The files read so far then belong to an older commit.
run_if_head_moved() {
  local json head
  json=$(curl -sS --fail-with-body --max-time 20 \
    -H "Authorization: Bearer $GITHUB_TOKEN" \
    -H "Accept: application/vnd.github+json" \
    "$API_URL/repos/$GH_REPO/pulls/$PR_NUMBER") ||
    run_because "could not read the pull request again"
  head=$(jq -er '.head.sha' <<< "$json") ||
    run_because "the pull request has no head commit"
  [ "$head" = "$HEAD_SHA" ] ||
    run_because "the pull request head moved from $HEAD_SHA to $head while the files were read"
}

if [ "$PR_BASE" != "$BASE_BRANCH" ]; then
  COMPARE_JSON=$(curl -sS --fail-with-body --max-time 20 \
    -H "Authorization: Bearer $GITHUB_TOKEN" \
    -H "Accept: application/vnd.github+json" \
    "$API_URL/repos/$GH_REPO/compare/$BASE_BRANCH...$HEAD_SHA") ||
    run_because "could not compare the stack with $BASE_BRANCH"
  [ "$(jq '.files | length' <<< "$COMPARE_JSON")" -lt "$COMPARE_FILE_LIMIT" ] ||
    run_because "the stack has $COMPARE_FILE_LIMIT or more changed files"
  CHANGED_PATHS=$(jq -r '.files[] | .filename, (.previous_filename // empty)' <<< "$COMPARE_JSON")
  run_if_head_moved
  DECISION=$(printf '%s' "$CHANGED_PATHS" | bash "$SCRIPT_DIR/build_needed.sh" "$PLATFORM") ||
    run_because "the decision script failed"
  case "$DECISION" in
    "run: "* | "skip: "*) echo "$DECISION"; exit 0 ;;
    *) run_because "the decision script gave no answer ($DECISION)" ;;
  esac
fi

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
    run_if_head_moved
    DECISION=$(printf '%s' "${CHANGED_PATHS%$'\n'}" | bash "$SCRIPT_DIR/build_needed.sh" "$PLATFORM") ||
      run_because "the decision script failed"
    case "$DECISION" in
      "run: "* | "skip: "*) echo "$DECISION"; exit 0 ;;
      *) run_because "the decision script gave no answer ($DECISION)" ;;
    esac
  fi
done

run_because "the pull request has $FILE_LIST_LIMIT or more changed files, and GitHub lists no more than that"
