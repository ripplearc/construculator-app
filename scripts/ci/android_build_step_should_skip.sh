#!/bin/bash
set -uo pipefail

# Decide whether a Comprehensive Check step that only the Android build needs
# may end at once. codemagic.yaml calls it from "Generate env file" and
# "Build Android Debug".
# Usage: bash scripts/ci/android_build_step_should_skip.sh
#
# Exit 0: skip the step. Any other exit: run the step. The log always says why.
#
# It skips only when both are true:
#   - ANDROID_BUILD_NEEDED is exactly "false". Our own build
#     machine sets it when the pull request changes no Android-related file.
#   - CM_COMMIT, the commit Codemagic builds, is exactly ANDROID_DECIDED_SHA,
#     the commit the decision is for. Another commit is built, not skipped.
# Every other case builds: no variables, another value, an empty or missing
# commit, or a different commit.
#
# Environment:
#   ANDROID_BUILD_NEEDED   "false" asks for the skip
#   ANDROID_DECIDED_SHA    the commit the decision is for
#   CM_COMMIT              the built commit. Codemagic and our own machine set it

NEEDED="${ANDROID_BUILD_NEEDED:-}"
DECIDED="${ANDROID_DECIDED_SHA:-}"
BUILT="${CM_COMMIT:-}"

if [ "$NEEDED" != "false" ]; then
  echo "Building Android: ANDROID_BUILD_NEEDED is ${NEEDED:-not set}, not \"false\"."
  exit 1
fi
if [ -z "$DECIDED" ]; then
  echo "Building Android: ANDROID_BUILD_NEEDED is \"false\", but ANDROID_DECIDED_SHA is not set, so the commit it is for is not known."
  exit 1
fi
if [ -z "$BUILT" ]; then
  echo "Building Android: ANDROID_BUILD_NEEDED is \"false\", but CM_COMMIT is not set, so the built commit is not known."
  exit 1
fi
if [ "$BUILT" != "$DECIDED" ]; then
  echo "Building Android: the answer was decided for commit $DECIDED, but this build is for commit $BUILT."
  exit 1
fi

echo "Skipping the Android build for commit $BUILT: the pull request changes no Android-related file."
echo "The nightly Android Debug Build on main still builds it."
echo "To build it for this pull request, run ./scripts/run_check.sh --comp on your computer."
exit 0
