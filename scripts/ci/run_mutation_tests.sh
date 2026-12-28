#!/bin/bash
set -euo pipefail

# Run mutation tests. Used by the Comprehensive Check, by
# ./scripts/run_check.sh --mutations, and by the nightly mutation run.
#
# Usage:
#   scripts/ci/run_mutation_tests.sh <base-ref>
#       Pull request mode. Runs only the rules that the branch added or
#       changed, compared with <base-ref> (for example origin/main).
#       A new mutation XML runs in full. See mutation_rule_diff.py.
#   scripts/ci/run_mutation_tests.sh --nightly <since-ref>
#       Runs every rule of each mutation XML whose XML or listed source
#       files changed between <since-ref> and HEAD.
#   scripts/ci/run_mutation_tests.sh --files <xml>...
#       Runs every rule of the given XML files. The nightly Codemagic build
#       uses this: the GitHub workflow already chose the files and split
#       them into builds (mutation_rule_diff.py shards).
#
# Environment:
#   MUTATION_DART      the dart command (default: "fvm dart" if fvm exists, else "dart")
#   MUTATION_PLAN_DIR  where reduced XML files go (default: build/mutation-plan)
#   MUTATION_DRY_RUN   "true": print the XML files that would run, run nothing

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULE_DIFF="$SCRIPT_DIR/mutation_rule_diff.py"
PLAN_DIR="${MUTATION_PLAN_DIR:-build/mutation-plan}"
DRY_RUN="${MUTATION_DRY_RUN:-false}"

if [ -n "${MUTATION_DART:-}" ]; then
  DART_CMD="$MUTATION_DART"
elif command -v fvm >/dev/null 2>&1; then
  DART_CMD="fvm dart"
else
  DART_CMD="dart"
fi

run_xml_files() {
  if [ "$#" -eq 0 ]; then
    return 0
  fi
  echo "🧪 Running mutation tests on $# XML file(s):"
  printf '  %s\n' "$@"
  if [ "$DRY_RUN" = "true" ]; then
    echo "DRY RUN: mutation_test was not started."
    return 0
  fi
  # shellcheck disable=SC2086
  $DART_CMD run mutation_test "$@" --no-builtin
}

pr_mode() {
  local base="$1"
  echo "🧬 Checking for changed mutation config files against $base..."
  local changed
  changed=$(git diff --name-only --diff-filter=d "$base" -- \
    "test/features/**/mutations/*.xml" \
    "test/libraries/**/mutations/*.xml" \
    "test/app/**/mutations/*.xml" \
    "test/tools/**/mutations/*.xml")

  local covered
  covered=$(python3 "$RULE_DIFF" targets "$base" 2>/dev/null || true)
  local source_only=""
  local xml
  for xml in $covered; do
    if ! grep -Fxq -- "$xml" <<<"$changed"; then
      source_only+="$xml"$'\n'
    fi
  done
  if [ -n "$source_only" ]; then
    echo "ℹ️  These mutation files cover source files this branch changed, but the XML did not change."
    echo "   They do not run here. The nightly mutation run on main runs them in full:"
    printf '%s' "$source_only" | sed 's/^/  /'
  fi

  if [ -z "$changed" ]; then
    echo "✅ No changed mutation config files detected (checked test/features/**/mutations, test/libraries/**/mutations, test/app/**/mutations, test/tools/**/mutations). Skipping mutation tests."
    return 0
  fi

  echo "Found changed mutation config files:"
  echo "$changed"
  echo "🧬 Comparing rules with $base (only added or changed rules run):"
  rm -rf "$PLAN_DIR"
  local planned
  # shellcheck disable=SC2086
  planned=$(python3 "$RULE_DIFF" plan "$base" "$PLAN_DIR" $changed)
  if [ -z "$planned" ]; then
    echo "✅ No added or changed mutation rules. Skipping mutation tests."
    return 0
  fi
  # shellcheck disable=SC2086
  run_xml_files $planned
}

nightly_mode() {
  local since="$1"
  echo "🌙 Mutation files whose XML or source files changed since $since:"
  local targets
  targets=$(python3 "$RULE_DIFF" targets "$since")
  if [ -z "$targets" ]; then
    echo "✅ No mutation file is affected. Nothing to run."
    return 0
  fi
  # shellcheck disable=SC2086
  run_xml_files $targets
}

files_mode() {
  local existing=()
  local xml
  for xml in "$@"; do
    if [ -f "$xml" ]; then
      existing+=("$xml")
    else
      echo "ℹ️  $xml no longer exists. Skipping it."
    fi
  done
  if [ "${#existing[@]}" -eq 0 ]; then
    echo "✅ No mutation file to run."
    return 0
  fi
  run_xml_files "${existing[@]}"
}

if [ "${1:-}" = "--nightly" ]; then
  [ -n "${2:-}" ] || { echo "Usage: $0 --nightly <since-ref>" >&2; exit 2; }
  nightly_mode "$2"
elif [ "${1:-}" = "--files" ]; then
  shift
  files_mode "$@"
elif [ -n "${1:-}" ]; then
  pr_mode "$1"
else
  echo "Usage: $0 <base-ref> | --nightly <since-ref> | --files <xml>..." >&2
  exit 2
fi
