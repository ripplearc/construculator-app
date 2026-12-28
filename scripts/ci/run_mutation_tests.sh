#!/bin/bash
set -euo pipefail

# Run mutation tests. Used by the Comprehensive Check and by
# ./scripts/run_check.sh --mutations.
#
# Usage:
#   scripts/ci/run_mutation_tests.sh <base-ref>
#       Runs only the rules that the branch added or changed, compared with
#       <base-ref> (for example origin/main). A new mutation XML runs in
#       full. See mutation_rule_diff.py.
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
    echo "   They do not run here. The Friday full run covers them:"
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

if [ -n "${1:-}" ]; then
  pr_mode "$1"
else
  echo "Usage: $0 <base-ref>" >&2
  exit 2
fi
