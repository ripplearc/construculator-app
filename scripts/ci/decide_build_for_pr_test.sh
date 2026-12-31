#!/bin/bash
#
# Manual test harness for scripts/ci/decide_build_for_pr.sh.
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. curl is replaced by
# a fake on PATH that answers each page of the changed-files list from a file,
# and fails when a page has no file.
#
# Usage:
#   scripts/ci/decide_build_for_pr_test.sh

set -uo pipefail

unset COMMENT_BODY

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/decide_build_for_pr.sh"
PLATFORM=ios

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "${WORK_DIR}/bin" "${WORK_DIR}/pages"

cat >"${WORK_DIR}/bin/curl" <<'EOF2'
#!/bin/bash
url="${*: -1}"
page="${url##*page=}"
echo "$url" >>"$FAKE_DIR/urls"
case "$url" in
  */pulls/7)
    page=pr
    echo x >>"$FAKE_DIR/pr_reads"
    if [ -f "$FAKE_DIR/second_read_fails" ] && [ "$(wc -l <"$FAKE_DIR/pr_reads")" -ge 2 ]; then
      echo '{"message":"Server Error"}'
      exit 22
    fi
    if [ -f "$FAKE_DIR/pages/pr_again" ] && [ "$(wc -l <"$FAKE_DIR/pr_reads")" -ge 2 ]; then page=pr_again; fi
    ;;
  */compare/*) page=compare ;;
esac
if [ ! -f "$FAKE_DIR/pages/$page" ]; then
  echo '{"message":"Server Error"}'
  exit 22
fi
cat "$FAKE_DIR/pages/$page"
EOF2
chmod +x "${WORK_DIR}/bin/curl"

# set_page <number> <name>...   the page lists these files, one entry each
set_page() {
  local page="$1" name
  shift
  for name in "$@"; do jq -nc --arg n "$name" '{filename: $n}'; done | jq -sc . >"${WORK_DIR}/pages/$page"
}

# set_numbered_page <number> <count>   the page lists <count> files under docs/
set_numbered_page() {
  seq 1 "$2" | jq -Rc '{filename: "docs/file_\(.).md"}' | jq -sc . >"${WORK_DIR}/pages/$1"
}

# set_compare_page <name>...   the compare answer lists these files
set_compare_page() {
  local name
  for name in "$@"; do jq -nc --arg n "$name" '{filename: $n}'; done | jq -sc '{files: .}' >"${WORK_DIR}/pages/compare"
}

# set_pull_request_again <head sha>   the second read of the pull request answers this head
set_pull_request_again() {
  printf '{"base":{"ref":"main"},"head":{"sha":"%s"}}' "$1" >"${WORK_DIR}/pages/pr_again"
}

# set_pull_request <base> <head sha>
set_pull_request() {
  printf '{"base":{"ref":"%s"},"head":{"sha":"%s"}}' "$1" "$2" >"${WORK_DIR}/pages/pr"
}

reset_pages() {
  rm -f "${WORK_DIR}"/pages/* "${WORK_DIR}/urls" "${WORK_DIR}/pr_reads" "${WORK_DIR}/second_read_fails"
  set_pull_request main headsha
}

run_target() {
  OUTPUT="$(
    cd "$WORK_DIR" &&
      PATH="${WORK_DIR}/bin:${PATH}" FAKE_DIR="$WORK_DIR" \
      GH_REPO="owner/repo" GITHUB_TOKEN="token" PR_NUMBER=7 HEAD_SHA=headsha \
      "$TARGET" "$PLATFORM" 2>&1
  )"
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

exit_code_is() { [ "$EXIT_CODE" -eq "$1" ]; }
answer_starts_with() { case "$OUTPUT" in "$1"*) return 0 ;; esac; return 1; }
output_contains() { echo "$OUTPUT" | grep -Fq -- "$1"; }
asked_for_page() { grep -Fq -- "/repos/owner/repo/pulls/7/files?per_page=100&page=$1" "${WORK_DIR}/urls"; }

reset_pages
set_page 1 lib/a.dart docs/b.md
run_target
assert_true "skips when only non-iOS files changed" answer_starts_with "skip: no iOS-related files changed (2 files checked)"
assert_true "exits 0" exit_code_is 0
assert_true "reads the files of the pull request" asked_for_page 1

reset_pages
set_page 1 lib/a.dart ios/Runner/AppDelegate.swift
run_target
assert_true "runs when an iOS file changed" answer_starts_with "run: ios/Runner/AppDelegate.swift matches ios/"

reset_pages
set_page 1 lib/a.dart brand_new_top_level.txt
run_target
assert_true "runs when a file is not listed" answer_starts_with "run: brand_new_top_level.txt is not listed"

reset_pages
printf '[{"filename":"lib/moved.dart","previous_filename":"ios/Runner/moved.dart"}]' >"${WORK_DIR}/pages/1"
run_target
assert_true "counts the old name of a renamed file" answer_starts_with "run: ios/Runner/moved.dart matches ios/"

reset_pages
printf '[]' >"${WORK_DIR}/pages/1"
run_target
assert_true "runs when the pull request lists no file" answer_starts_with "run: no file differs"

reset_pages
set_numbered_page 1 100
set_page 2 docs/last.md
run_target
assert_true "reads a second page and skips when nothing is iOS" answer_starts_with "skip: no iOS-related files changed (101 files checked)"

reset_pages
set_numbered_page 1 100
set_page 2 ios/Podfile
run_target
assert_true "finds an iOS file on a later page" answer_starts_with "run: ios/Podfile matches ios/"

reset_pages
set_numbered_page 1 100
run_target
assert_true "runs when the next page cannot be read" answer_starts_with "run: could not read page 2"

reset_pages
for page in $(seq 1 30); do set_numbered_page "$page" 100; done
run_target
assert_true "runs when GitHub cuts the list off at 3000 files" answer_starts_with "run: the pull request has 3000 or more changed files"

reset_pages
printf '{"message":"Not Found"}' >"${WORK_DIR}/pages/1"
run_target
assert_true "runs when the answer is not a list" answer_starts_with "run: the changed files on page 1 are not a list"

reset_pages
run_target
assert_true "runs when GitHub fails" answer_starts_with "run: could not read page 1"
assert_true "still exits 0 when GitHub fails" exit_code_is 0

reset_pages
set_page 1 docs/b.md
COMMENT_BODY="please #RunCheck ios" run_target
assert_true "#RunCheck ios always runs" answer_starts_with "run: the comment says #RunCheck ios"
assert_true "#RunCheck ios does not read the files" test ! -e "${WORK_DIR}/urls"

for words in "#RunCheck --avis ios" "#RunCheck ios --avis" "#runcheck   --AVIS  IOS"; do
  COMMENT_BODY="$words" run_target
  assert_true "\"$words\" forces the build too" answer_starts_with "run: the comment says"
done
COMMENT_BODY="#RunCheck --avis" run_target
assert_true "--avis alone forces nothing" answer_starts_with "skip: "

COMMENT_BODY="#RunCheck force" run_target
assert_true "other words do not force a run" answer_starts_with "skip:"

OUTPUT="$(cd "$WORK_DIR" && PATH="${WORK_DIR}/bin:${PATH}" GH_REPO='' GITHUB_TOKEN='' PR_NUMBER='' HEAD_SHA='' "$TARGET" ios 2>&1)"
assert_true "runs when the token is missing" answer_starts_with "run: GH_REPO, GITHUB_TOKEN, PR_NUMBER or HEAD_SHA is not set"

reset_pages
set_page 1 lib/a.dart ios/Runner/AppDelegate.swift
set_compare_page docs/b.md
set_pull_request feature/parent headsha
run_target
assert_true "skips a stacked pull request when its stack has no iOS file" answer_starts_with "skip: no iOS-related files changed (1 files checked)"
assert_true "does not read the files of a stacked pull request" test "$(grep -c '/files?' "${WORK_DIR}/urls")" -eq 0
assert_true "compares the stack with main at the head commit" grep -Fq -- "/repos/owner/repo/compare/main...headsha" "${WORK_DIR}/urls"

reset_pages
set_compare_page docs/b.md ios/Runner/AppDelegate.swift
set_pull_request feature/parent headsha
run_target
assert_true "runs for a stacked pull request when a branch below it changes an iOS file" answer_starts_with "run: ios/Runner/AppDelegate.swift matches ios/"

reset_pages
seq 1 300 | jq -Rc '{filename: "docs/file_\(.).md"}' | jq -sc '{files: .}' >"${WORK_DIR}/pages/compare"
set_pull_request feature/parent headsha
run_target
assert_true "runs when the stack has 300 changed files" answer_starts_with "run: the stack has 300 or more changed files"

reset_pages
set_pull_request feature/parent headsha
run_target
assert_true "runs when the stack cannot be compared with main" answer_starts_with "run: could not compare the stack with main"

reset_pages
set_compare_page docs/b.md
set_pull_request feature/parent headsha
set_pull_request_again newersha
run_target
assert_true "runs for a stacked pull request whose head moved before the answer" answer_starts_with "run: the pull request head moved from headsha to newersha"

reset_pages
set_page 1 docs/b.md
set_pull_request_again newersha
run_target
assert_true "runs when the head moved after the files were read" answer_starts_with "run: the pull request head moved from headsha to newersha"

reset_pages
set_page 1 docs/b.md
touch "${WORK_DIR}/second_read_fails"
run_target
assert_true "runs when the pull request cannot be read again" answer_starts_with "run: could not read the pull request again"

reset_pages
set_page 1 docs/b.md
run_target
assert_true "skips when the head is the same on the second read" answer_starts_with "skip:"
assert_true "reads the pull request twice" test "$(wc -l <"${WORK_DIR}/pr_reads")" -eq 2

reset_pages
set_pull_request main newersha
run_target
assert_true "runs when the head moved after the workflow read it" answer_starts_with "run: the pull request head moved from headsha to newersha"

rm "${WORK_DIR}/pages/pr"
run_target
assert_true "runs when the pull request cannot be read" answer_starts_with "run: could not read the pull request"

for missing in GH_REPO GITHUB_TOKEN PR_NUMBER HEAD_SHA; do
  OUTPUT="$(cd "$WORK_DIR" && env "$missing=" PATH="${WORK_DIR}/bin:${PATH}" FAKE_DIR="$WORK_DIR" \
    GH_REPO=owner/repo GITHUB_TOKEN=token PR_NUMBER=7 HEAD_SHA=headsha "$missing=" "$TARGET" ios 2>&1)"
  assert_true "runs when only $missing is missing" answer_starts_with "run: GH_REPO, GITHUB_TOKEN, PR_NUMBER or HEAD_SHA is not set"
done

reset_pages
set_page 1 docs/b.md
mkdir -p "${WORK_DIR}/stubbed"
cp "$TARGET" "${SCRIPT_DIR}/runcheck_words.sh" "${WORK_DIR}/stubbed/"
printf '#!/bin/bash\necho "maybe"\n' >"${WORK_DIR}/stubbed/build_needed.sh"
TARGET="${WORK_DIR}/stubbed/decide_build_for_pr.sh" run_target
assert_true "runs when the decision script gives no answer" answer_starts_with "run: the decision script gave no answer (maybe)"

# Android uses the same script with its own list
PLATFORM=android

reset_pages
set_page 1 lib/a.dart ios/Runner/AppDelegate.swift docs/b.md
run_target
assert_true "android: skips when only non-Android files changed" answer_starts_with "skip: no Android-related files changed (3 files checked)"

reset_pages
set_page 1 lib/a.dart android/app/build.gradle
run_target
assert_true "android: builds when an Android file changed" answer_starts_with "run: android/app/build.gradle matches android/"

reset_pages
set_page 1 lib/libraries/config/build_features.dart
run_target
assert_true "android: builds when a file of the flavor manifest changed" answer_starts_with "run: lib/libraries/config/build_features.dart matches"

reset_pages
set_page 1 docs/b.md
COMMENT_BODY="#RunCheck android" run_target
assert_true "#RunCheck android always builds Android" answer_starts_with "run: the comment says #RunCheck android"

COMMENT_BODY="#RunCheck ios" run_target
assert_true "#RunCheck ios does not force Android" answer_starts_with "skip:"

reset_pages
run_target
assert_true "android: builds when GitHub fails" answer_starts_with "run: could not read page 1"

PLATFORM=""
reset_pages
set_page 1 docs/b.md
run_target
assert_true "runs when no platform is given" answer_starts_with "run: \"\" is not a known platform"

PLATFORM=windows
run_target
assert_true "runs for an unknown platform" answer_starts_with "run: \"windows\" is not a known platform"

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
