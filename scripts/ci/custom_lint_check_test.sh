#!/bin/bash
#
# Manual test harness for scripts/ci/custom_lint_check.py and
# scripts/ci/flutter_analyze.sh.
#
# Follows the repo's bash test convention (see check_flutter_version_pins_test.sh):
# no shell-test framework, non-zero exit if any case fails. Each case uses a
# small repo in a temp directory and a fake fvm, so no Flutter is needed.
#
# Usage:
#   scripts/ci/custom_lint_check_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILURES=0
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
REPO="${WORK_DIR}/repo"
BASELINE="scripts/ci/custom_lint_baseline.tsv"

mkdir -p "${WORK_DIR}/bin"
# The fake reports every line with BAD in lib/, unless a case sets FAKE_MODE.
cat >"${WORK_DIR}/bin/fvm" <<'EOF'
#!/bin/bash
if [ "$1" = flutter ]; then
  echo "args: $*"
  cp analysis_options.yaml seen_options.yaml
  [ "${FAKE_MODE:-}" = slow ] && exec sleep 30
  exit "${FAKE_EXIT:-0}"
fi
case "${FAKE_MODE:-}" in
  crash) echo "Unhandled exception: boom" >&2; exit 255 ;;
  empty) exit 0 ;;
  cut) echo '{"version":1,"diagnostics":[{"code"'; exit 1 ;;
  nothing) echo '{"version":1,"diagnostics":[]}'; exit 0 ;;
  slow) sleep 30 & echo $! >child.pid; wait ;;
  touched) cp analysis_options.yaml o && mv o analysis_options.yaml; echo '{"version":1,"diagnostics":[]}'; exit 0 ;;
esac
python3 - <<'PY'
import json, os
found = []
for name in sorted(os.listdir("lib")):
    for number, line in enumerate(open("lib/" + name), 1):
        if "BAD" in line:
            found.append({"code": "rule_a", "location": {"file": os.path.abspath("lib/" + name), "range": {"start": {"line": number}}}, "problemMessage": "Do not.", "correctionMessage": "Do this."})
print("Resolving dependencies...")
print(json.dumps({"version": 1, "diagnostics": found}, separators=(",", ":")))
raise SystemExit(1 if found else 0)
PY
status=$?
if [ "${FAKE_MODE:-}" = half ]; then echo "Bad state: Exception in rule_a" >&2; fi
exit $status
EOF
chmod +x "${WORK_DIR}/bin/fvm"
export PATH="${WORK_DIR}/bin:${PATH}"

new_repo() {
  rm -rf "$REPO"
  mkdir -p "${REPO}/lib" "${REPO}/scripts/ci"
  cp "${SCRIPT_DIR}/custom_lint_check.py" "${SCRIPT_DIR}/flutter_analyze.sh" "${REPO}/scripts/ci/"
  printf 'analyzer:\n  plugins:\n    - custom_lint\n  errors:\n    x: ignore\ncustom_lint:\n  rules:\n    - rule_a\n' >"${REPO}/analysis_options.yaml"
  printf 'one\nBAD old\ntwo\n' >"${REPO}/lib/a.dart"
  (cd "$REPO" && python3 scripts/ci/custom_lint_check.py --update >/dev/null)
}

check() {
  OUTPUT="$(cd "$REPO" && env "$@" python3 scripts/ci/custom_lint_check.py 2>&1)"
  EXIT_CODE=$?
}

analyze() {
  OUTPUT="$(cd "$REPO" && env "${FAKE[@]}" bash scripts/ci/flutter_analyze.sh "$@" 2>&1)"
  EXIT_CODE=$?
}

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description}"
    echo "   exit ${EXIT_CODE}, output: ${OUTPUT}"
    FAILURES=$((FAILURES + 1))
  fi
}
passes() { [ "$EXIT_CODE" -eq 0 ]; }
fails_with() { [ "$EXIT_CODE" -eq 1 ] && grep -qF -- "$1" <<<"$OUTPUT"; }
passes_with() { passes && grep -qF -- "$1" <<<"$OUTPUT"; }

new_repo
check A=1
assert_true "a known problem passes" passes_with "Known problems from before: 1"

printf 'new first line\none\n\nBAD    old\ntwo\n' >"${REPO}/lib/a.dart"
check A=1
assert_true "a known problem that moved to another line passes" passes

printf 'BAD old\nBAD old\n' >"${REPO}/lib/a.dart"
check A=1
assert_true "a second copy of a known problem is new" fails_with "1 new problems"

new_repo
echo 'BAD new' >"${REPO}/lib/b.dart"
check A=1
assert_true "a new problem fails, with its place" fails_with "lib/b.dart:1 • rule_a"
rm "${REPO}/lib/b.dart"
check A=1
assert_true "it passes again without the new problem" passes

echo 'BAD other' >"${REPO}/lib/b.dart"
(cd "$REPO" && python3 scripts/ci/custom_lint_check.py --update >/dev/null)
printf 'good\n' >"${REPO}/lib/a.dart"
check A=1
assert_true "a corrected problem fails until its line is removed" fails_with "1 lines of the baseline are not needed"
(cd "$REPO" && python3 scripts/ci/custom_lint_check.py --update >/dev/null)
check A=1
assert_true "it passes when its line is removed" passes
printf 'BAD old\n' >"${REPO}/lib/a.dart"
check A=1
assert_true "a corrected problem that comes back is new" fails_with "1 new problems"

new_repo
git init -q "$REPO"
echo 'lib/ignored.dart' >"${REPO}/.gitignore"
echo 'BAD new' >"${REPO}/lib/ignored.dart"
check A=1
assert_true "a file that git ignores does not count" passes_with "Known problems from before: 1"
echo 'BAD new' >"${REPO}/lib/new.dart"
check A=1
assert_true "a new file that git does not know yet counts" fails_with "lib/new.dart:1"

new_repo
check FAKE_MODE=crash
assert_true "a crash fails" fails_with "no readable result"
check FAKE_MODE=empty
assert_true "an empty answer fails" fails_with "no readable result"
check FAKE_MODE=cut
assert_true "a cut answer fails" fails_with "no readable result"
check FAKE_MODE=half
assert_true "an error in a rule fails, also when there are results" fails_with "did not end normally"
check FAKE_MODE=nothing
assert_true "no results although problems are known fails" fails_with "probably did not run"
check FAKE_MODE=slow CUSTOM_LINT_TIMEOUT_SECONDS=1
assert_true "a timeout fails" fails_with "did not finish"
child_is_gone() {
  local child
  child="$(cat "${REPO}/child.pid")" || return 1
  for _ in $(seq 20); do kill -0 "$child" 2>/dev/null || return 0; sleep 0.1; done
  return 1
}
assert_true "no program of custom_lint stays after a timeout" child_is_gone
for name in TERM HUP; do
  rm -f "${REPO}/child.pid"
  (cd "$REPO" && FAKE_MODE=slow exec python3 scripts/ci/custom_lint_check.py >/dev/null 2>&1) &
  CHECK=$!
  for _ in $(seq 50); do [ -s "${REPO}/child.pid" ] && break; sleep 0.1; done
  kill -"$name" "$CHECK"
  wait "$CHECK" 2>/dev/null
  assert_true "no program of custom_lint stays after $name" child_is_gone
done

rm -f "${REPO}/child.pid"
(cd "$REPO" && FAKE_MODE=slow CUSTOM_LINT_TIMEOUT_SECONDS=2 exec nohup python3 scripts/ci/custom_lint_check.py >"${WORK_DIR}/nohup.txt" 2>&1) &
CHECK=$!
for _ in $(seq 50); do [ -s "${REPO}/child.pid" ] && break; sleep 0.1; done
kill -HUP "$CHECK"
wait "$CHECK"
EXIT_CODE=$?
OUTPUT="$(cat "${WORK_DIR}/nohup.txt")"
assert_true "with nohup, HUP does not stop the check" fails_with "did not finish"

sed -i.bak '/^    - custom_lint$/d' "${REPO}/analysis_options.yaml"
check A=1
assert_true "a missing plugin entry fails" fails_with "no custom_lint entry"

new_repo
rm "${REPO}/${BASELINE}"
check A=1
assert_true "a missing baseline fails" fails_with "is missing"

new_repo
printf 'good\n' >"${REPO}/lib/a.dart"
OUTPUT="$(cd "$REPO" && python3 scripts/ci/custom_lint_check.py --update 2>&1)"
EXIT_CODE=$?
assert_true "--update does not empty the baseline" fails_with "probably did not run"
echo '# no known problems' >"${REPO}/${BASELINE}"
check A=1
assert_true "an app without problems and an empty baseline passes" passes_with "Known problems from before: 0"
check FAKE_MODE=touched
assert_true "settings that change during the check fail it" fails_with "changed while custom_lint ran"

# flutter_analyze.sh
new_repo
cp "${REPO}/analysis_options.yaml" "${WORK_DIR}/before.yaml"
same_options() { cmp -s "${WORK_DIR}/before.yaml" "${REPO}/analysis_options.yaml"; }
no_plugin_seen() { ! grep -q '^    - custom_lint$' "${REPO}/seen_options.yaml" && grep -q 'x: ignore' "${REPO}/seen_options.yaml"; }

FAKE=(A=1)
analyze
assert_true "the analysis checks the whole app by default" passes_with "analyze --fatal-infos --fatal-warnings ."
assert_true "the analysis runs without the plugin" no_plugin_seen
assert_true "the settings are back after the analysis" same_options
analyze lib/a.dart lib/b.dart
assert_true "the analysis checks only the given files" passes_with "--fatal-warnings lib/a.dart lib/b.dart"

FAKE=(FAKE_EXIT=1)
analyze
assert_true "a failed analysis fails" fails_with "args:"
assert_true "the settings are back after a failed analysis" same_options

# Prints the process number of the fake analysis. It can need a moment to start.
slow_child() {
  local child
  for _ in $(seq 50); do
    child="$(pgrep -P "$ANALYSIS" sleep)" && break
    sleep 0.1
  done
  echo "$child"
}

(cd "$REPO" && FAKE_MODE=slow exec bash scripts/ci/flutter_analyze.sh >/dev/null 2>&1) &
ANALYSIS=$!
for _ in $(seq 50); do [ "${REPO}/seen_options.yaml" -nt "${WORK_DIR}/before.yaml" ] && ! same_options && break; sleep 0.1; done
CHILD="$(slow_child)"
# TERM goes first. After the child, it could arrive while the cleanup starts.
kill -TERM "$ANALYSIS"
kill "$CHILD"
wait "$ANALYSIS" 2>/dev/null
assert_true "the settings are back after the analysis was stopped" same_options

start_slow() {
  rm -f "${REPO}/seen_options.yaml"
  (cd "$REPO" && FAKE_MODE=slow exec bash scripts/ci/flutter_analyze.sh >/dev/null 2>&1) &
  ANALYSIS=$!
  for _ in $(seq 50); do [ -s "${REPO}/seen_options.yaml" ] && break; sleep 0.1; done
}
FAKE=(A=1)
start_slow
analyze
assert_true "a second analysis in the same folder stops" fails_with "Another analysis runs"
echo '# my edit' >>"${REPO}/analysis_options.yaml"
pkill -P "$ANALYSIS" sleep
wait "$ANALYSIS"
(cat "${WORK_DIR}/before.yaml"; echo '# my edit') >"${WORK_DIR}/edited.yaml"
assert_true "a change made during the analysis stays" cmp -s "${WORK_DIR}/edited.yaml" "${REPO}/analysis_options.yaml"

start_and_kill() {
  local child
  cp "${WORK_DIR}/before.yaml" "${REPO}/analysis_options.yaml"
  start_slow
  child="$(slow_child)"
  kill -KILL "$ANALYSIS"
  wait "$ANALYSIS" 2>/dev/null
  kill "$child"
}
start_and_kill
analyze
assert_true "the next analysis works after a killed one" passes
assert_true "the settings are back after a killed analysis" same_options

start_and_kill
echo '# my edit' >>"${REPO}/analysis_options.yaml"
analyze
assert_true "a change made after a killed analysis stays" cmp -s "${WORK_DIR}/edited.yaml" "${REPO}/analysis_options.yaml"

start_and_kill
echo $$ >"${REPO}/.dart_tool/flutter_analyze/pid" # This number belongs to another program now.
analyze
assert_true "the message names the process of the other analysis" fails_with "process $$"
rm "${REPO}/.dart_tool/flutter_analyze/pid"
analyze
assert_true "it works when the file pid is removed, as the message says" passes
assert_true "the settings are back then too" same_options

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} test(s) failed"
  exit 1
fi
echo "✅ All tests passed"
