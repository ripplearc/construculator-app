#!/bin/bash
#
# Manual test harness for scripts/ci/has_write_access.sh.
#
# Follows the repo's bash test convention (see assert_flavor_environment_test.sh):
# no shell-test framework, non-zero exit if any case fails. curl is replaced by
# a fake on PATH, so no request ever leaves the machine.
#
# Usage:
#   scripts/ci/has_write_access_test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/has_write_access.sh"

FAILURES=0

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "${WORK_DIR}/bin"

# The fake writes the address it was called with to $WORK_DIR/url and answers
# with FAKE_BODY and the exit code FAKE_EXIT.
cat >"${WORK_DIR}/bin/curl" <<'EOF'
#!/bin/bash
for arg in "$@"; do url="$arg"; done
echo "$url" >"$FAKE_DIR/url"
echo "$FAKE_BODY"
exit "$FAKE_EXIT"
EOF
chmod +x "${WORK_DIR}/bin/curl"

# expect <description> <true|false|error> <login> <answer of GitHub> [exit code of curl]
#
# "error" is the answer "false" together with the exit code 1.
expect() {
  local answer code want="$2 0"
  [ "$2" = "error" ] && want="false 1"
  rm -f "${WORK_DIR}/url"
  answer="$(
    cd "$WORK_DIR" &&
      PATH="${WORK_DIR}/bin:${PATH}" FAKE_DIR="$WORK_DIR" FAKE_BODY="$4" FAKE_EXIT="${5:-0}" \
      GH_REPO="owner/repo" GITHUB_TOKEN="token" \
      "$TARGET" "$3" 2>/dev/null
  )"
  code=$?
  if [ "$answer $code" = "$want" ]; then
    echo "✅ PASS: $1"
  else
    echo "❌ FAIL: $1 (answer: $answer, exit code $code)"
    FAILURES=$((FAILURES + 1))
  fi
}

expect "an admin has access" true ana '{"permission":"admin","role_name":"admin"}'
if ! grep -Fxq "https://api.github.com/repos/owner/repo/collaborators/ana/permission" "${WORK_DIR}/url"; then
  echo "❌ FAIL: asks GitHub about this person"
  FAILURES=$((FAILURES + 1))
fi
expect "a maintainer has access" true ana '{"permission":"write","role_name":"maintain"}'
expect "a writer has access" true ana '{"permission":"write","role_name":"write"}'
expect "a person with triage access has none" false ana '{"permission":"read","role_name":"triage"}'
expect "a stranger has none" false ana '{"permission":"read","role_name":"read"}'
expect "a person without any access has none" false ana '{"permission":"none"}'
expect "an error of GitHub gives none" error ana '{"message":"Not Found"}' 22
expect "an error with the word admin gives none" error ana '{"permission":"admin"}' 22
expect "an empty answer gives none" error ana ''
expect "an answer that is not JSON gives none" error ana 'write'
expect "a list gives none" error ana '["write"]'

# shellcheck disable=SC2016 # the shell metacharacters must stay literal
for login in '' '../../other' 'ana/permission?x=' 'dependabot[bot]' '$(touch pwned)' 'a b' $'ana\nbob'; do
  expect "\"$login\" is no login" false "$login" '{"permission":"admin"}'
  if [ -e "${WORK_DIR}/url" ]; then
    echo "❌ FAIL: \"$login\" was sent to GitHub"
    FAILURES=$((FAILURES + 1))
  fi
done

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ ${FAILURES} case(s) failed"
  exit 1
fi
echo "✅ All cases passed"
