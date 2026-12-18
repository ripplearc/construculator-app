#!/bin/bash
set -euo pipefail

# Decide whether the Codemagic iOS debug build must run for a list of changed files.
# Usage: ./scripts/ci/ios_build_needed.sh < changed-files.txt
#        ./scripts/ci/ios_build_needed.sh --classify <path>
#
# Reads one changed path per line from stdin and prints one line on stdout:
# "run: <reason>" or "skip: <reason>".
# "skip" is printed only when the list has at least one file and every file is
# listed as not iOS-related in ios_build_paths.conf, next to this script. A file
# the list does not mention and an empty list answer "run".
#
# --classify prints "ios", "other" or "unknown" for one path.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATHS_FILE="$SCRIPT_DIR/ios_build_paths.conf"

# Prints "ios", "other" or "unknown", then the matching pattern.
classify() {
  local path="$1" kind pattern
  while read -r kind pattern; do
    case "$kind" in
      ios | other) ;;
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
  done < <(grep -E '^(ios|other)[[:space:]]' "$PATHS_FILE")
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

CHANGED_FILES=$(cat)
if [ -z "$CHANGED_FILES" ]; then
  run_because "no file differs from main, so there is nothing to classify"
fi

TOTAL=0
while IFS= read -r file; do
  TOTAL=$((TOTAL + 1))
  MATCH=$(classify "$file")
  case "$MATCH" in
    "ios "*) run_because "$file matches ${MATCH#ios }" ;;
    unknown) run_because "$file is not listed in ios_build_paths.conf" ;;
  esac
done <<< "$CHANGED_FILES"

echo "skip: no iOS-related files changed ($TOTAL files checked)"
