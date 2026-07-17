#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -P "$TEST_DIR/.." && pwd)
SETUP_SCRIPT=$ROOT_DIR/setup-agent-workflow.sh
SKILL_FILE=$ROOT_DIR/skills/handoff/SKILL.md
TEMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/agent-workflow-test.XXXXXX")

cleanup() {
  rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT HUP INT TERM

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_file() {
  [ -f "$1" ] || fail "expected file: $1"
}

assert_executable() {
  [ -x "$1" ] || fail "expected executable file: $1"
}

assert_dir() {
  [ -d "$1" ] || fail "expected directory: $1"
}

assert_contains() {
  local file=$1
  local text=$2
  grep -Fq -- "$text" "$file" || fail "expected '$text' in $file"
}

assert_not_exists() {
  [ ! -e "$1" ] && [ ! -L "$1" ] || fail "expected path not to exist: $1"
}

assert_frontmatter_contains() {
  local file=$1
  local text=$2
  awk '
    $0 == "---" { delimiters++; next }
    delimiters == 1 { print }
    delimiters == 2 { exit }
  ' "$file" | grep -Fq -- "$text" || fail "expected frontmatter '$text' in $file"
}

FIXTURE=$TEMP_ROOT/fixture
FAKE_BIN=$FIXTURE/bin
FAKE_HOME=$FIXTURE/home
TEST_LOG=$FIXTURE/commands.log
FAKE_UA_INSTALLER=$FIXTURE/fake-ua-installer.sh
mkdir -p "$FAKE_BIN" "$FAKE_HOME"
: > "$TEST_LOG"

cat > "$FAKE_BIN/codex" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

cat > "$FAKE_BIN/gemini" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

cat > "$FAKE_BIN/claude" <<'EOF'
#!/usr/bin/env bash
printf 'claude %s\n' "$*" >> "$TEST_LOG"
case "$*" in
  "plugin marketplace list")
    printf 'understand-anything\n'
    ;;
  "plugin install understand-anything@understand-anything")
    : > "$HOME/.claude-ua-installed"
    printf 'installed\n'
    ;;
esac
exit 0
EOF

cat > "$FAKE_BIN/copilot" <<'EOF'
#!/usr/bin/env bash
printf 'copilot %s\n' "$*" >> "$TEST_LOG"
case "$*" in
  "plugin list")
    [ -f "$HOME/.copilot-ua-installed" ] && printf 'understand-anything\n'
    ;;
  "plugin install Egonex-AI/Understand-Anything:understand-anything-plugin")
    : > "$HOME/.copilot-ua-installed"
    ;;
esac
exit 0
EOF

cat > "$FAKE_BIN/curl" <<'EOF'
#!/usr/bin/env bash
output=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o)
      shift
      output=$1
      ;;
  esac
  shift
done
[ -n "$output" ] || exit 2
cp "$FAKE_UA_INSTALLER" "$output"
EOF

cat > "$FAKE_UA_INSTALLER" <<'EOF'
#!/usr/bin/env bash
set -eu
platform=${1:?platform required}
printf 'ua-install %s\n' "$platform" >> "$TEST_LOG"
mkdir -p "$HOME/.agents/skills/understand"
printf '%s\n' '---' 'name: understand' 'description: test fixture' '---' > "$HOME/.agents/skills/understand/SKILL.md"
EOF

chmod +x "$FAKE_BIN/codex" "$FAKE_BIN/gemini" "$FAKE_BIN/claude" \
  "$FAKE_BIN/copilot" "$FAKE_BIN/curl" "$FAKE_UA_INSTALLER"

export TEST_LOG FAKE_UA_INSTALLER
TEST_PATH=$FAKE_BIN:/usr/bin:/bin

printf 'Test: shell syntax and skill contract\n'
/bin/bash -n "$SETUP_SCRIPT"
assert_contains "$SKILL_FILE" 'Never run an Understand Anything (UA) skill automatically.'
assert_contains "$SKILL_FILE" '## Non-duplication boundary'
assert_contains "$SKILL_FILE" '## Suggested skills'
assert_contains "$SKILL_FILE" 'architecture or dependency summaries;'
assert_contains "$SKILL_FILE" 'raw conversation text, diffs, command output, test logs, or status logs;'
for heading in \
  '## Next-session focus' \
  '## Session outcome' \
  '## Current working state' \
  '## Pending items' \
  '## UA readiness' \
  '## Resume steps' \
  '## References' \
  '## Suggested skills'; do
  assert_contains "$SKILL_FILE" "$heading"
done

printf 'Test: dry run has no side effects\n'
DRY_HOME=$FIXTURE/dry-home
DRY_TMP=$FIXTURE/dry-tmp
mkdir -p "$DRY_HOME" "$DRY_TMP/setup-agent-workflow.dry-run"
printf 'keep\n' > "$DRY_TMP/setup-agent-workflow.dry-run/sentinel"
PATH=$TEST_PATH HOME=$DRY_HOME TMPDIR=$DRY_TMP UA_INSTALL_URL=https://example.invalid/install.sh \
  /bin/bash "$SETUP_SCRIPT" --dry-run > "$FIXTURE/dry-run.out"
assert_contains "$FIXTURE/dry-run.out" 'PLAN: install handoff for Codex and Gemini'
assert_contains "$FIXTURE/dry-run.out" 'Dry run complete'
assert_not_exists "$DRY_HOME/.agents"
assert_not_exists "$DRY_HOME/.claude"
assert_not_exists "$DRY_HOME/.copilot"
assert_file "$DRY_TMP/setup-agent-workflow.dry-run/sentinel"

printf 'Test: all detected agents install into isolated HOME\n'
INSTALL_TMP=$FIXTURE/install-tmp
mkdir -p "$INSTALL_TMP"
PATH=$TEST_PATH HOME=$FAKE_HOME TMPDIR=$INSTALL_TMP UA_INSTALL_URL=https://fixture.invalid/install.sh \
  /bin/bash "$SETUP_SCRIPT" --yes > "$FIXTURE/install.out"
assert_file "$FAKE_HOME/.agents/skills/handoff/SKILL.md"
assert_file "$FAKE_HOME/.agents/skills/handoff/agents/openai.yaml"
assert_file "$FAKE_HOME/.agents/skills/handoff/scripts/handoff-context.sh"
assert_executable "$FAKE_HOME/.agents/skills/handoff/scripts/handoff-context.sh"
assert_file "$FAKE_HOME/.claude/skills/handoff/SKILL.md"
assert_file "$FAKE_HOME/.claude/skills/handoff/scripts/handoff-context.sh"
assert_executable "$FAKE_HOME/.claude/skills/handoff/scripts/handoff-context.sh"
assert_file "$FAKE_HOME/.copilot/skills/handoff/SKILL.md"
assert_file "$FAKE_HOME/.agents/skills/understand/SKILL.md"
assert_contains "$FAKE_HOME/.agents/skills/handoff/agents/openai.yaml" 'allow_implicit_invocation: false'
assert_frontmatter_contains "$FAKE_HOME/.claude/skills/handoff/SKILL.md" 'argument-hint: "What will the next session be used for?"'
assert_frontmatter_contains "$FAKE_HOME/.claude/skills/handoff/SKILL.md" 'disable-model-invocation: true'
if grep -Fq 'disable-model-invocation:' "$FAKE_HOME/.agents/skills/handoff/SKILL.md"; then
  fail 'portable frontmatter unexpectedly contains Claude-only metadata'
fi
assert_contains "$TEST_LOG" 'claude plugin install understand-anything@understand-anything'
assert_contains "$TEST_LOG" 'copilot plugin install Egonex-AI/Understand-Anything:understand-anything-plugin'
[ "$(grep -c '^ua-install codex$' "$TEST_LOG")" -eq 1 ] || fail 'expected one shared Codex/Gemini UA install'
set -- "$INSTALL_TMP"/setup-agent-workflow.*
[ ! -e "$1" ] || fail 'installer temporary directory was not cleaned up'

printf 'Test: identical rerun is idempotent\n'
PATH=$TEST_PATH HOME=$FAKE_HOME UA_INSTALL_URL=https://fixture.invalid/install.sh \
  /bin/bash "$SETUP_SCRIPT" --yes --skip-ua > "$FIXTURE/rerun.out"
if find "$FAKE_HOME" -name 'handoff.backup.*' -print | grep -q .; then
  fail 'identical rerun unexpectedly created a backup'
fi

printf 'Test: local UA source installs without curl or Git\n'
LOCAL_UA=$FIXTURE/'Understand Anything local'
LOCAL_HOME=$FIXTURE/local-home
mkdir -p "$LOCAL_UA/understand-anything-plugin/skills/understand" \
  "$LOCAL_UA/understand-anything-plugin/skills/understand-chat" \
  "$LOCAL_UA/.claude-plugin" "$LOCAL_HOME"
LOCAL_UA=$(cd -P "$LOCAL_UA" && pwd)
printf '%s\n' '---' 'name: understand' '---' > \
  "$LOCAL_UA/understand-anything-plugin/skills/understand/SKILL.md"
printf '%s\n' '---' 'name: understand-chat' '---' > \
  "$LOCAL_UA/understand-anything-plugin/skills/understand-chat/SKILL.md"
printf '%s\n' '{"name":"understand-anything","plugins":[]}' > \
  "$LOCAL_UA/.claude-plugin/marketplace.json"
PATH=$TEST_PATH HOME=$LOCAL_HOME /bin/bash "$SETUP_SCRIPT" --yes \
  --ua-local "$LOCAL_UA" > "$FIXTURE/local-install.out"
[ -L "$LOCAL_HOME/.agents/skills/understand" ] || fail 'local understand skill should be a symlink'
[ -L "$LOCAL_HOME/.agents/skills/understand-chat" ] || fail 'local understand-chat skill should be a symlink'
[ -L "$LOCAL_HOME/.copilot/skills/understand" ] || fail 'local Copilot understand skill should be a symlink'
[ -L "$LOCAL_HOME/.copilot/skills/understand-chat" ] || fail 'local Copilot understand-chat skill should be a symlink'
[ -L "$LOCAL_HOME/.understand-anything-plugin" ] || fail 'local UA plugin root should be a symlink'
assert_contains "$FIXTURE/local-install.out" "UA local source: $LOCAL_UA"
assert_contains "$TEST_LOG" "claude plugin marketplace add $LOCAL_UA"
if grep -Fq "copilot plugin install $LOCAL_UA/understand-anything-plugin" "$TEST_LOG"; then
  fail 'local UA installation should not use the Copilot plugin marketplace'
fi
PATH=$TEST_PATH HOME=$LOCAL_HOME /bin/bash "$SETUP_SCRIPT" --yes \
  --ua-local "$LOCAL_UA" > "$FIXTURE/local-rerun.out"
if find "$LOCAL_HOME" -name 'understand.backup.*' -print | grep -q .; then
  fail 'local UA rerun unexpectedly created a backup'
fi

printf 'Test: invalid local UA source fails before installation\n'
INVALID_LOCAL_HOME=$FIXTURE/invalid-local-home
INVALID_LOCAL_UA=$FIXTURE/invalid-local-ua
mkdir -p "$INVALID_LOCAL_HOME" "$INVALID_LOCAL_UA"
if PATH=$TEST_PATH HOME=$INVALID_LOCAL_HOME /bin/bash "$SETUP_SCRIPT" --yes \
  --ua-local "$INVALID_LOCAL_UA" > "$FIXTURE/invalid-local.out" 2>&1; then
  fail 'invalid local UA source should fail'
fi
assert_contains "$FIXTURE/invalid-local.out" 'Local UA skills not found under'
assert_not_exists "$INVALID_LOCAL_HOME/.agents"

printf 'Test: conflicts are preserved unless forced\n'
printf '\nlocal customization\n' >> "$FAKE_HOME/.copilot/skills/handoff/SKILL.md"
if PATH=$TEST_PATH HOME=$FAKE_HOME /bin/bash "$SETUP_SCRIPT" --yes --skip-ua > "$FIXTURE/conflict.out" 2>&1; then
  fail 'conflicting skill should produce a non-zero exit status'
fi
assert_contains "$FAKE_HOME/.copilot/skills/handoff/SKILL.md" 'local customization'

PATH=$TEST_PATH HOME=$FAKE_HOME /bin/bash "$SETUP_SCRIPT" --yes --skip-ua --force > "$FIXTURE/force.out"
if ! find "$FAKE_HOME/.copilot/skills" -maxdepth 1 -name 'handoff.backup.*' -print | grep -q .; then
  fail 'forced replacement did not create a backup'
fi
if grep -Fq 'local customization' "$FAKE_HOME/.copilot/skills/handoff/SKILL.md"; then
  fail 'forced replacement did not install the bundled skill'
fi

printf 'Test: UA network failure does not prevent handoff installation\n'
FAIL_BIN=$FIXTURE/fail-bin
FAIL_HOME=$FIXTURE/fail-home
FAIL_TMP=$FIXTURE/fail-tmp
mkdir -p "$FAIL_BIN" "$FAIL_HOME" "$FAIL_TMP"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$FAIL_BIN/codex"
printf '%s\n' '#!/usr/bin/env bash' 'exit 7' > "$FAIL_BIN/curl"
chmod +x "$FAIL_BIN/codex" "$FAIL_BIN/curl"
if PATH=$FAIL_BIN:/usr/bin:/bin HOME=$FAIL_HOME TMPDIR=$FAIL_TMP UA_INSTALL_URL=https://fixture.invalid/fail.sh \
  /bin/bash "$SETUP_SCRIPT" --yes > "$FIXTURE/network-failure.out" 2>&1; then
  fail 'UA download failure should produce a non-zero exit status'
fi
assert_file "$FAIL_HOME/.agents/skills/handoff/SKILL.md"
assert_contains "$FIXTURE/network-failure.out" 'could not download the UA installer'
set -- "$FAIL_TMP"/setup-agent-workflow.*
[ ! -e "$1" ] || fail 'failed installer temporary directory was not cleaned up'

printf 'Test: no supported agents is a clean failure\n'
EMPTY_HOME=$FIXTURE/empty-home
mkdir -p "$EMPTY_HOME"
if PATH=/usr/bin:/bin HOME=$EMPTY_HOME /bin/bash "$SETUP_SCRIPT" --yes --skip-ua > "$FIXTURE/no-agent.out" 2>&1; then
  fail 'no-agent run should fail'
fi
assert_contains "$FIXTURE/no-agent.out" 'No supported agent CLI detected'

printf 'Test: script and bundled skill work from a path containing spaces\n'
SPACE_DIR=$TEMP_ROOT/'workflow with spaces'
mkdir -p "$SPACE_DIR/skills"
SPACE_DIR=$(cd -P "$SPACE_DIR" && pwd)
cp "$SETUP_SCRIPT" "$SPACE_DIR/setup-agent-workflow.sh"
cp -R "$ROOT_DIR/skills/handoff" "$SPACE_DIR/skills/handoff"
PATH=$TEST_PATH HOME=$DRY_HOME /bin/bash "$SPACE_DIR/setup-agent-workflow.sh" --dry-run --skip-ua > "$FIXTURE/spaces.out"
assert_contains "$FIXTURE/spaces.out" "Handoff source: $SPACE_DIR/skills/handoff"

printf 'PASS: setup-agent-workflow tests\n'
