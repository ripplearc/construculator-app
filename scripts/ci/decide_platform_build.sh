#!/bin/bash
set -uo pipefail

# Decide whether the iOS or the Android debug build is needed, with the rules on
# origin/main instead of the rules in the checked-out commit, so a pull request
# cannot loosen the path list or the decision script for its own files. This
# script and the Codemagic step that calls it still run from the checked-out
# commit.
# Usage: ./scripts/ci/decide_platform_build.sh <ios|android>
#
# Copies <platform>_build_needed.sh and <platform>_build_paths.conf from
# origin/main into a temporary directory and runs that copy on the checked-out
# commit. Prints one line on stdout, "run: <reason>" or "skip: <reason>", and
# exits 0. Anything that goes wrong answers "run".
#
# Environment:
#   FORCE_IOS_BUILD       "true" always answers "run" for ios (set by #RunCheck ios)
#   FORCE_ANDROID_BUILD   "true" always answers "run" for android (set by #RunCheck android)

run_because() {
  echo "run: $1"
  exit 0
}

PLATFORM="${1:-}"
case "$PLATFORM" in
  ios | android) ;;
  *) run_because "unknown platform '$PLATFORM' (expected ios or android)" ;;
esac

RULES_DIR=$(mktemp -d) || run_because "could not create a temporary directory"
trap 'rm -rf "$RULES_DIR"' EXIT

git fetch --quiet origin main:refs/remotes/origin/main ||
  run_because "could not fetch main to read the rules from it"
for rules_file in "${PLATFORM}_build_needed.sh" "${PLATFORM}_build_paths.conf"; do
  git show "origin/main:scripts/ci/$rules_file" > "$RULES_DIR/$rules_file" ||
    run_because "could not read scripts/ci/$rules_file from main"
done

DECISION=$(bash "$RULES_DIR/${PLATFORM}_build_needed.sh") ||
  run_because "the decision script on main failed"

case "$DECISION" in
  "run: "* | "skip: "*) echo "$DECISION" ;;
  *) run_because "the decision script on main gave no answer ($DECISION)" ;;
esac
