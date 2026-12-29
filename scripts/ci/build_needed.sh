#!/bin/bash
set -euo pipefail

# Decide whether a platform build must run for a list of changed files.
# Usage: ./scripts/ci/build_needed.sh <ios|android> < changed-files.txt
#        ./scripts/ci/build_needed.sh <ios|android> --classify <path>
#
# Reads one changed path per line from stdin and prints one line on stdout:
# "run: <reason>" or "skip: <reason>".
# "skip" is printed only when the list has at least one file and every file is
# listed as "other" in <platform>_build_paths.conf, next to this script. A file
# the list does not mention, an empty list and an unknown platform answer "run".
#
# --classify prints "<platform>", "other" or "unknown" for one path.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLATFORM="${1:-}"
case "$PLATFORM" in
  ios) PLATFORM_LABEL=iOS ;;
  android) PLATFORM_LABEL=Android ;;
  *)
    if [ "$PLATFORM" = "--classify" ] || [ "${2:-}" = "--classify" ]; then
      echo "Usage: $0 <ios|android> --classify <path>" >&2
      exit 2
    fi
    echo "run: \"$PLATFORM\" is not a known platform"
    exit 0
    ;;
esac
shift
PATHS_FILE="$SCRIPT_DIR/${PLATFORM}_build_paths.conf"

# Prints the platform, "other" or "unknown", then the matching pattern.
classify() {
  local path="$1" kind pattern
  while read -r kind pattern; do
    case "$kind" in
      "$PLATFORM" | other) ;;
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
  done < <(grep -E "^($PLATFORM|other)[[:space:]]" "$PATHS_FILE")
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
    "$PLATFORM "*) run_because "$file matches ${MATCH#"$PLATFORM" }" ;;
    unknown) run_because "$file is not listed in ${PLATFORM}_build_paths.conf" ;;
  esac
done <<< "$CHANGED_FILES"

echo "skip: no $PLATFORM_LABEL-related files changed ($TOTAL files checked)"
