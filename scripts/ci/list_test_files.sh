#!/bin/bash
set -euo pipefail

# Print the test files one CI step runs, one path per line. It is the only place
# that decides this, so codemagic.yaml, run_changed_tests_with_coverage.sh and
# run_check.sh always run the same files.
# Usage: ./scripts/ci/list_test_files.sh unit|screenshot [--changed-since <commit>]
#
#   unit        every test/**/*_test.dart outside a "screenshots" folder
#   screenshot  every test/**/*_test.dart inside a "screenshots" folder
#
# CA-1715: the search does not depend on any other folder name, so a test in a
# new folder runs too. integration_test/ is not under test/ and is not listed.
# Finding no test at all fails, because a step with nothing to run would pass.
# With --changed-since an empty list is a normal answer.

usage() {
  echo "Usage: $0 unit|screenshot [--changed-since <commit>]" >&2
  exit 2
}

KIND="${1:-}"
case "$KIND" in
  unit) FILTER='!/\/screenshots\//' ;;
  screenshot) FILTER='/\/screenshots\//' ;;
  *) usage ;;
esac

if [ "$#" -eq 1 ]; then
  FILES=$(find test -type f -name '*_test.dart' | awk "$FILTER" | LC_ALL=C sort)
  if [ -z "$FILES" ]; then
    echo "❌ No $KIND test files found under test/." >&2
    exit 1
  fi
elif [ "$#" -eq 3 ] && [ "$2" = "--changed-since" ]; then
  FILES=$(git -c core.quotePath=false diff --name-only --diff-filter=d "$3" -- 'test/*_test.dart' | awk "$FILTER")
else
  usage
fi

if [ -n "$FILES" ]; then
  echo "$FILES"
fi
