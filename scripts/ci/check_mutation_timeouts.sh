#!/bin/bash
set -euo pipefail

# Fail if a mutation test command runs `flutter test` without `--timeout`.
# Usage: ./scripts/ci/check_mutation_timeouts.sh [repo-root]
#
# Why: a mutation can turn a loop into one that never ends. With no
# --timeout, `flutter test` then waits 30 seconds or more for each such
# mutation, and a large file can use the whole Comprehensive Check time.
# The team guide (.claude/skills/write-tests-mutation/SKILL.md) says to
# always use `--timeout 2s`.
#
# Checks every test/**/mutations/*.xml. Commands inside XML comments
# (<!-- ... -->) are ignored.

ROOT="${1:-.}"

if [ ! -d "$ROOT/test" ]; then
  echo "❌ $ROOT/test not found."
  exit 1
fi

FAILURES=0
CHECKED=0

while IFS= read -r -d '' XML; do
  CHECKED=$((CHECKED + 1))
  MISSING=$(perl -0777 -ne '
    s/<!--.*?-->//gs;
    while (/<command(?:\s[^>]*)?>(.*?)<\/command>/gs) {
      my $cmd = $1;
      $cmd =~ s/\s+/ /g;
      $cmd =~ s/^ | $//g;
      print "  $cmd\n" if $cmd =~ /\bflutter\s+test\b/ && $cmd !~ /--timeout\b/;
    }' "$XML")
  if [ -n "$MISSING" ]; then
    echo "❌ ${XML#"$ROOT"/} has a flutter test command with no --timeout:"
    echo "$MISSING"
    FAILURES=$((FAILURES + 1))
  fi
done < <(find "$ROOT/test" -type f -path '*/mutations/*.xml' -print0 | sort -z)

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ $FAILURES mutation file(s) need --timeout. Add --timeout 2s to each flutter test command."
  echo "   See .claude/skills/write-tests-mutation/SKILL.md."
  exit 1
fi
echo "✅ Every flutter test command in $CHECKED mutation file(s) has --timeout"
