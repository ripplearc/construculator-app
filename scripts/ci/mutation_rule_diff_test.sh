#!/bin/bash
#
# Manual test harness for scripts/ci/mutation_rule_diff.py and
# scripts/ci/run_mutation_tests.sh.
#
# Follows the repo's bash test convention (see check_mutation_timeouts_test.sh):
# no shell-test framework, non-zero exit if any case fails. Each case builds a
# small git repo in a temp directory. mutation_test itself never runs
# (MUTATION_DRY_RUN=true).
#
# Usage:
#   scripts/ci/mutation_rule_diff_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULE_DIFF="${SCRIPT_DIR}/mutation_rule_diff.py"
RUNNER="${SCRIPT_DIR}/run_mutation_tests.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

REPO="${WORK_DIR}/repo"
XML="test/features/calc/mutations/calc.xml"

rule() {
  printf '        <regex pattern="%s" id="%s">\n            <mutation text="%s"/>\n        </regex>\n' "$1" "$2" "$3"
}

# write_xml <path> <files block> <rules block> [command]
write_xml() {
  local path="${REPO}/$1"
  local command="${4:-flutter test --timeout 2s test/calc_test.dart}"
  mkdir -p "$(dirname "$path")"
  cat >"$path" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<mutations version="1.0">
    <!-- a comment -->
    <files>
$2
    </files>
    <rules>
$3
    </rules>
    <commands>
        <command group="calc" expected-return="0">$command</command>
    </commands>
</mutations>
EOF
}

FILE_A='        <file>lib/calc/a.dart</file>'
FILE_B='        <file>lib/calc/b.dart</file>'
RULE_1="$(rule 'a \+ b' calc.add_to_sub 'a - b')"
RULE_2="$(rule 'a \* b' calc.mul_to_div 'a / b')"
RULE_3="$(rule 'x &gt; 0' calc.boundary 'x &gt;= 0')"

new_repo() {
  rm -rf "$REPO"
  mkdir -p "$REPO/lib/calc" "$REPO/lib/other"
  (
    cd "$REPO" || exit 1
    git init -q
    git config user.email test@example.com
    git config user.name test
    echo "int add(a, b) => a + b; int mul(a, b) => a * b; bool pos(x) => x > 0;" >lib/calc/a.dart
    echo "int sub(a, b) => a + b;" >lib/calc/b.dart
    echo "void other() {}" >lib/other/c.dart
  )
  write_xml "$XML" "$FILE_A" "$RULE_1
$RULE_2"
  commit "base"
  BASE=$(git -C "$REPO" rev-parse HEAD)
}

commit() {
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm "$1"
}

run_plan() {
  OUTPUT="$(cd "$REPO" && python3 "$RULE_DIFF" plan "$BASE" "${WORK_DIR}/plan" "$@" 2>&1)"
  PLANNED="$(cd "$REPO" && python3 "$RULE_DIFF" plan "$BASE" "${WORK_DIR}/plan" "$@" 2>/dev/null)"
}

run_runner() {
  OUTPUT="$(cd "$REPO" && MUTATION_DRY_RUN=true MUTATION_PLAN_DIR="${WORK_DIR}/plan" bash "$RUNNER" "$@" 2>&1)"
  EXIT_CODE=$?
}

assert_true() {
  local description="$1"
  shift
  if "$@"; then
    echo "✅ PASS: ${description}"
  else
    echo "❌ FAIL: ${description}"
    echo "   output: ${OUTPUT}"
    FAILURES=$((FAILURES + 1))
  fi
}

output_contains() { echo "$OUTPUT" | grep -Fq -- "$1"; }
planned_is() { [ "$PLANNED" = "$1" ]; }
planned_is_empty() { [ -z "$PLANNED" ]; }
file_contains() { grep -Fq -- "$2" "$1"; }
file_lacks() { ! grep -Fq -- "$2" "$1"; }
exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }

REDUCED="${WORK_DIR}/plan/test/features/calc/mutations/calc.changed-rules.xml"
NEW_FILES="${WORK_DIR}/plan/test/features/calc/mutations/calc.new-files.xml"

# --- plan: rule by rule ---

new_repo
sed -i.bak 's/a comment/another comment/' "$REPO/$XML" && rm "$REPO/$XML.bak"
run_plan "$XML"
assert_true "skips an XML where only a comment changed" planned_is_empty
assert_true "says how many rules run and are skipped" output_contains "0 of 2 rules run, 2 unchanged rules skipped"

new_repo
sed -i.bak 's/a comment/a comment -- with two dashes/' "$REPO/$XML" && rm "$REPO/$XML.bak"
run_plan "$XML"
assert_true "reads a comment with -- in it, as mutation_test does" output_contains "0 of 2 rules run"

new_repo
write_xml "$XML" "$FILE_A" "$RULE_1
$RULE_2
$RULE_3"
run_plan "$XML"
assert_true "runs a reduced XML when a rule is added" planned_is "$REDUCED"
assert_true "counts the added rule" output_contains "1 of 3 rules run, 2 unchanged rules skipped"
assert_true "keeps the added rule" file_contains "$REDUCED" 'id="calc.boundary"'
assert_true "drops the unchanged rules" file_lacks "$REDUCED" 'id="calc.add_to_sub"'
assert_true "keeps the source files" file_contains "$REDUCED" "lib/calc/a.dart"
assert_true "keeps the test command" file_contains "$REDUCED" "flutter test --timeout 2s test/calc_test.dart"
assert_true "keeps the escaped pattern text" file_contains "$REDUCED" 'pattern="x &gt; 0"'

new_repo
write_xml "$XML" "$FILE_A" "$RULE_1
$(rule 'a \* b' calc.mul_to_div 'a + b')"
run_plan "$XML"
assert_true "runs a rule whose mutation changed under the same id" file_contains "$REDUCED" 'text="a + b"'
assert_true "still skips the other rule" file_lacks "$REDUCED" 'id="calc.add_to_sub"'

new_repo
write_xml "$XML" "$FILE_A" "$RULE_2"
run_plan "$XML"
assert_true "runs nothing when a rule is only removed" planned_is_empty

new_repo
write_xml "test/features/calc/mutations/new.xml" "$FILE_A" "$RULE_1"
run_plan "test/features/calc/mutations/new.xml"
assert_true "runs a new XML in full" planned_is "test/features/calc/mutations/new.xml"
assert_true "says the XML is new" output_contains "new file, all rules run"

new_repo
write_xml "$XML" "$FILE_A" "$RULE_1
$RULE_2" "flutter test --timeout 2s test/calc_test.dart test/more_test.dart"
run_plan "$XML"
assert_true "runs the full XML when the test command changed" planned_is "$XML"

new_repo
echo "<mutations version=\"1.0\"><files>" >"$REPO/$XML"
run_plan "$XML"
assert_true "runs the full XML when it cannot be parsed" planned_is "$XML"
assert_true "says why it runs in full" output_contains "cannot compare"

new_repo
write_xml "$XML" "$FILE_A
$FILE_B" "$RULE_1
$RULE_2"
run_plan "$XML"
assert_true "runs every rule on a newly listed source file" planned_is "$NEW_FILES"
assert_true "the new-file XML lists only the new file" file_lacks "$NEW_FILES" "lib/calc/a.dart"
assert_true "the new-file XML keeps every rule" file_contains "$NEW_FILES" 'id="calc.add_to_sub"'

# --- targets and shards: the nightly run ---

new_repo
echo "// changed" >>"$REPO/lib/calc/a.dart"
commit "source change"
TARGETS="$(cd "$REPO" && python3 "$RULE_DIFF" targets "$BASE" 2>/dev/null)"
OUTPUT="$TARGETS"
targets_is_xml() { [ "$TARGETS" = "$XML" ]; }
assert_true "a source change selects the XML that lists it" targets_is_xml

new_repo
echo "// changed" >>"$REPO/lib/other/c.dart"
commit "unrelated change"
TARGETS="$(cd "$REPO" && python3 "$RULE_DIFF" targets "$BASE" 2>/dev/null)"
OUTPUT="$TARGETS"
targets_empty() { [ -z "$TARGETS" ]; }
assert_true "an unrelated change selects nothing" targets_empty

new_repo
write_xml "test/features/calc/mutations/glob.xml" '        <file>lib/other/**.dart</file>' "$RULE_1"
commit "glob xml"
BASE=$(git -C "$REPO" rev-parse HEAD)
echo "// changed" >>"$REPO/lib/other/c.dart"
commit "glob source change"
TARGETS="$(cd "$REPO" && python3 "$RULE_DIFF" targets "$BASE" 2>/dev/null)"
OUTPUT="$TARGETS"
targets_is_glob() { [ "$TARGETS" = "test/features/calc/mutations/glob.xml" ]; }
assert_true "a wildcard <file> pattern matches a changed file" targets_is_glob

new_repo
write_xml "test/features/calc/mutations/second.xml" "$FILE_A" "$RULE_1
$RULE_2"
echo "// changed" >>"$REPO/lib/calc/a.dart"
commit "two xml files"
SHARDS="$(cd "$REPO" && python3 "$RULE_DIFF" shards "$BASE" 2 2>/dev/null)"
OUTPUT="$SHARDS"
two_shards() { [ "$(echo "$SHARDS" | grep -c .)" -eq 2 ]; }
assert_true "splits into shards that stay under the limit" two_shards
SHARDS="$(cd "$REPO" && python3 "$RULE_DIFF" shards "$BASE" 100 2>/dev/null)"
OUTPUT="$SHARDS"
one_shard() { [ "$SHARDS" = "test/features/calc/mutations/calc.xml test/features/calc/mutations/second.xml" ]; }
assert_true "keeps files together when they fit in one shard" one_shard

# --- run_mutation_tests.sh ---

new_repo
echo "// changed" >>"$REPO/lib/calc/a.dart"
commit "source only"
run_runner "$BASE"
assert_true "runner passes when no XML changed" exit_code_is 0
assert_true "runner names the XML the nightly run will cover" output_contains "$XML"
assert_true "runner skips when no XML changed" output_contains "No changed mutation config files detected"

new_repo
write_xml "$XML" "$FILE_A" "$RULE_1
$RULE_2
$RULE_3"
commit "add rule"
run_runner "$BASE"
assert_true "runner runs the reduced XML" output_contains "calc.changed-rules.xml"
assert_true "runner reports the rule counts" output_contains "1 of 3 rules run"

run_runner --files "$XML" test/features/gone/mutations/gone.xml
assert_true "--files runs the given XML" output_contains "  $XML"
assert_true "--files skips a file that is gone" output_contains "gone.xml no longer exists"

run_runner --nightly "$BASE"
assert_true "--nightly runs the XML that changed" output_contains "  $XML"

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ $FAILURES case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
