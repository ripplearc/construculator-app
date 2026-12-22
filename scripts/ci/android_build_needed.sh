#!/bin/bash
set -euo pipefail

# Decide whether the Android debug build in the Comprehensive Check must run
# for the checked-out commit.
# Usage: ./scripts/ci/android_build_needed.sh
#        ./scripts/ci/android_build_needed.sh --classify <path>
#
# Prints one line on stdout: "run: <reason>" or "skip: <reason>".
# "skip" is printed only when the commit changes at least one file compared with
# origin/main and every changed file is listed as not Android-related in
# android_build_paths.conf, next to this script. A file the list does not mention,
# an empty diff (for example the nightly build on main) and anything else the
# script cannot establish answers "run".
#
# --classify prints "android", "other" or "unknown" for one path.
#
# Environment:
#   FORCE_ANDROID_BUILD   "true" always answers "run" (set by #RunCheck android)
# No variable can make the script answer "skip".

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATHS_FILE="$SCRIPT_DIR/android_build_paths.conf"
BASE_BRANCH=main

# Prints "android", "other" or "unknown", then the matching pattern.
classify() {
  local path="$1" kind pattern
  while read -r kind pattern; do
    case "$kind" in
      android | other) ;;
      *) continue ;;
    esac
    case "$pattern" in
      */)
        case "$path" in "$pattern"*) echo "$kind $pattern"; return 0 ;; esac
        ;;
      *)
        # shellcheck disable=SC2254 # the pattern is a glob on purpose
        case "$path" in $pattern) echo "$kind $pattern"; return 0 ;; esac
        ;;
    esac
  done < <(grep -E '^(android|other)[[:space:]]' "$PATHS_FILE")
  echo "unknown"
}

if [ "${1:-}" = "--classify" ]; then
  classify "${2:?--classify needs a path}"
  exit 0
fi

run_because() {
  echo "run: $1"
  exit 0
}

if [ "${FORCE_ANDROID_BUILD:-false}" = "true" ]; then
  run_because "FORCE_ANDROID_BUILD is true (#RunCheck android)"
fi

# #RunCheck builds have no pull request destination, so the base is fetched by
# name, as scripts/run_check.sh does.
if [ "$(git rev-parse --is-shallow-repository)" = "true" ]; then
  git fetch --quiet --unshallow origin ||
    run_because "could not fetch the full history"
fi
git fetch --quiet origin "$BASE_BRANCH:refs/remotes/origin/$BASE_BRANCH" ||
  run_because "could not fetch $BASE_BRANCH"
MERGE_BASE=$(git merge-base HEAD "origin/$BASE_BRANCH") ||
  run_because "found no common commit with $BASE_BRANCH"
CHANGED_FILES=$(git diff --name-only --no-renames "$MERGE_BASE" HEAD) ||
  run_because "could not list the changed files"

if [ -z "$CHANGED_FILES" ]; then
  run_because "no file differs from $BASE_BRANCH, so there is nothing to classify"
fi

TOTAL=0
while IFS= read -r file; do
  TOTAL=$((TOTAL + 1))
  MATCH=$(classify "$file")
  case "$MATCH" in
    "android "*) run_because "$file matches ${MATCH#android }" ;;
    unknown) run_because "$file is not listed in android_build_paths.conf" ;;
  esac
done <<< "$CHANGED_FILES"

echo "skip: no Android-related files changed ($TOTAL files checked)"
