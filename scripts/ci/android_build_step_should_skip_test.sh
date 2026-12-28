#!/bin/bash
#
# Manual test harness for scripts/ci/android_build_step_should_skip.sh, and for
# the places that use it: the two Android steps of the Comprehensive Check in
# codemagic.yaml, and the #RunCheck workflow that sends the answer.
#
# Follows the repo's bash test convention: no shell-test framework, non-zero
# exit if any case fails. It reads the YAML files with awk, so it needs no
# YAML tool on the build machine.
#
# Usage:
#   scripts/ci/android_build_step_should_skip_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="${SCRIPT_DIR}/android_build_step_should_skip.sh"
CODEMAGIC_YAML="${REPO_ROOT}/codemagic.yaml"
RUNCHECK_YML="${REPO_ROOT}/.github/workflows/run_c_check.yml"

FAILURES=0
SHA_A="1111111111111111111111111111111111111111"
SHA_B="2222222222222222222222222222222222222222"

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description}"
    echo "   output: ${OUTPUT:-}"
    FAILURES=$((FAILURES + 1))
  fi
}

exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }
exit_code_is_not() { [ "$EXIT_CODE" -ne "$1" ]; }
output_contains() { echo "$OUTPUT" | grep -Fq -- "$1"; }
output_lacks() { ! echo "$OUTPUT" | grep -Fq -- "$1"; }

# run_with <needed|-> <decided|-> <commit|-> <command...>
# "-" leaves the variable unset. Sets OUTPUT and EXIT_CODE.
run_with() {
  local needed="$1" decided="$2" commit="$3"
  shift 3
  local -a vars=("PATH=$PATH")
  [ "$needed" != "-" ] && vars+=("ANDROID_BUILD_NEEDED=$needed")
  [ "$decided" != "-" ] && vars+=("ANDROID_DECIDED_SHA=$decided")
  [ "$commit" != "-" ] && vars+=("CM_COMMIT=$commit")
  OUTPUT="$(cd "$REPO_ROOT" && env -i "${vars[@]}" "$@" 2>&1)"
  EXIT_CODE=$?
}

# --- The script itself ----------------------------------------------------

run_with false "$SHA_A" "$SHA_A" bash "$TARGET"
assert_true "skips when the answer is false for the built commit" exit_code_is 0
assert_true "names the skipped commit" output_contains "Skipping the Android build for commit $SHA_A"

run_with false "$SHA_A" "$SHA_B" bash "$TARGET"
assert_true "builds when a newer commit is built" exit_code_is 1
assert_true "names both commits" output_contains "decided for commit $SHA_A, but this build is for commit $SHA_B"

run_with - - - bash "$TARGET"
assert_true "builds when no variable is set" exit_code_is 1
assert_true "says the answer is not set" output_contains "ANDROID_BUILD_NEEDED is not set"

run_with false - "$SHA_A" bash "$TARGET"
assert_true "builds when the decided commit is missing" exit_code_is 1
assert_true "says the decided commit is missing" output_contains "ANDROID_DECIDED_SHA is not set"

run_with false "" "" bash "$TARGET"
assert_true "builds when both commits are empty" exit_code_is 1

run_with false "$SHA_A" - bash "$TARGET"
assert_true "builds when CM_COMMIT is missing" exit_code_is 1
assert_true "says CM_COMMIT is missing" output_contains "CM_COMMIT is not set"

for value in "" true FALSE no 0 "false "; do
  run_with "$value" "$SHA_A" "$SHA_A" bash "$TARGET"
  assert_true "builds for ANDROID_BUILD_NEEDED=\"$value\"" exit_code_is 1
done

# --- codemagic.yaml: both steps call the script, and only exit 0 skips ----

# step_script <workflow id> <step name>
# Prints the script block of one step of one workflow.
step_script() {
  awk -v workflow="  $1:" -v step="- name: $2" '
    $0 == workflow { in_wf = 1; next }
    in_wf && /^  [A-Za-z0-9_-]+:/ { in_wf = 0 }
    !in_wf { next }
    { line = $0; sub(/^ +/, "", line) }
    line == step { in_step = 1; next }
    in_step && line ~ /^- name:/ { exit }
    in_step && !in_script && line ~ /^script: *\|/ {
      in_script = 1
      match($0, /^ */); indent = RLENGTH
      next
    }
    in_script {
      if ($0 ~ /^ *$/) { print ""; next }
      match($0, /^ */)
      if (RLENGTH <= indent) exit
      print substr($0, indent + 3)
    }
  ' "$CODEMAGIC_YAML"
}

# run_step <needed|-> <decided|-> <commit|-> <step script>
# Runs the whole step in a copy of the repo with a fake fvm and fake build
# scripts. Each fake prints "RAN: <command>", so a case can see whether the
# real build command was reached. An early exit anywhere in the step shows.
STEP_SANDBOX="$(mktemp -d)"
trap 'rm -rf "$STEP_SANDBOX"' EXIT
mkdir -p "$STEP_SANDBOX/repo/scripts/ci" "$STEP_SANDBOX/bin"
cp "$TARGET" "$STEP_SANDBOX/repo/scripts/ci/"
for fake in generate_env_file.sh assert_flavor_environment.sh; do
  printf '#!/bin/bash\necho "RAN: %s $*"\n' "$fake" >"$STEP_SANDBOX/repo/scripts/ci/$fake"
done
printf '#!/bin/bash\necho "RAN: fvm $*"\n' >"$STEP_SANDBOX/bin/fvm"
chmod +x "$STEP_SANDBOX/bin/fvm"

run_step() {
  local needed="$1" decided="$2" commit="$3" script="$4"
  local -a vars=("PATH=$STEP_SANDBOX/bin:$PATH" "HOME=$STEP_SANDBOX" "FCI_BUILD_DIR=$STEP_SANDBOX/repo")
  [ "$needed" != "-" ] && vars+=("ANDROID_BUILD_NEEDED=$needed")
  [ "$decided" != "-" ] && vars+=("ANDROID_DECIDED_SHA=$decided")
  [ "$commit" != "-" ] && vars+=("CM_COMMIT=$commit")
  OUTPUT="$(cd "$STEP_SANDBOX/repo" && env -i "${vars[@]}" bash -c "$script" 2>&1)"
  EXIT_CODE=$?
}

# The last command of each step. The step built only if it ran.
step_work() {
  case "$1" in
    "Generate env file") echo "RAN: fvm dart run scripts/ci/resolve_build_features.dart fishfood" ;;
    "Build Android Debug") echo "RAN: fvm flutter build apk" ;;
  esac
}

for step in "Generate env file" "Build Android Debug"; do
  STEP_SCRIPT="$(step_script comprehensive-check "$step")"
  assert_true "codemagic.yaml has the step \"$step\" in the Comprehensive Check" \
    test -n "$STEP_SCRIPT"
  assert_true "\"$step\" calls android_build_step_should_skip.sh" \
    grep -Fq "bash scripts/ci/android_build_step_should_skip.sh" <<< "$STEP_SCRIPT"

  WORK="$(step_work "$step")"

  run_step false "$SHA_A" "$SHA_A" "$STEP_SCRIPT"
  assert_true "\"$step\" stops before the build when the script says skip" \
    output_lacks "RAN: "
  assert_true "\"$step\" ends with success when it skips" exit_code_is 0

  run_step - - - "$STEP_SCRIPT"
  assert_true "\"$step\" builds when no variable is set" output_contains "$WORK"

  run_step true "$SHA_A" "$SHA_A" "$STEP_SCRIPT"
  assert_true "\"$step\" builds when the answer is true" output_contains "$WORK"

  run_step false "$SHA_A" "$SHA_B" "$STEP_SCRIPT"
  assert_true "\"$step\" builds a commit pushed after the decision" output_contains "$WORK"
done

STEP_SCRIPT="$(step_script android-debug-build "Build Android Debug")"
assert_true "the nightly android-debug-build always builds" \
  test -n "$STEP_SCRIPT" -a -z "$(grep -F android_build_step_should_skip.sh <<< "$STEP_SCRIPT")"

# --- run_c_check.yml: what the #RunCheck workflow sends --------------------

START_STEP="$(awk '
  { line = $0; sub(/^ +/, "", line) }
  line == "- name: Start Codemagic builds on Source Branch" { in_step = 1; next }
  in_step && line ~ /^- name:/ { exit }
  in_step { print line }
' "$RUNCHECK_YML")"

assert_true "the #RunCheck workflow sends false only on a \"skip: \" answer" \
  grep -Fxq "ANDROID_BUILD_NEEDED: \"\${{ startsWith(steps.android.outputs.decision, 'skip: ') && 'false' || 'true' }}\"" <<< "$START_STEP"
assert_true "the #RunCheck workflow sends the commit it decided for" \
  grep -Fxq 'ANDROID_DECIDED_SHA: ${{ steps.extract-branch.outputs.head_sha }}' <<< "$START_STEP"
assert_true "the Android decision is made for the same commit" \
  grep -Fq 'DECISION=$(bash scripts/ci/decide_build_for_pr.sh android)' "$RUNCHECK_YML"

DECIDE_STEP="$(awk '
  { line = $0; sub(/^ +/, "", line) }
  line == "- name: Decide whether the Android build is needed" { in_step = 1; next }
  in_step && line ~ /^- name:/ { exit }
  in_step { print line }
' "$RUNCHECK_YML")"
assert_true "the Android decision gets the comment, so \"#RunCheck android\" forces the build" \
  grep -Fxq 'COMMENT_BODY: ${{ github.event.comment.body || inputs.comment }}' <<< "$DECIDE_STEP"

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
