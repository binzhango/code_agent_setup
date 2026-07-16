#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -P "$TEST_DIR/.." && pwd)
HELPER=$ROOT_DIR/skills/handoff/scripts/handoff-context.sh
TEMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/handoff-context-test.XXXXXX")
TEMP_ROOT=$(cd -P "$TEMP_ROOT" && pwd)

cleanup() {
  rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT HUP INT TERM

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

field() {
  local file=$1
  local key=$2
  awk -F '\t' -v wanted="$key" '$1 == wanted { print substr($0, length($1) + 2); exit }' "$file"
}

assert_eq() {
  [ "$1" = "$2" ] || fail "expected '$2', got '$1'"
}

assert_file() {
  [ -f "$1" ] || fail "expected file: $1"
}

assert_contains() {
  grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

printf 'Test: helper shell syntax\n'
/bin/bash -n "$HELPER"

FAKE_HOME=$TEMP_ROOT/home
REPO=$TEMP_ROOT/'repo with spaces'
mkdir -p "$FAKE_HOME/.agents/skills/understand" "$REPO"
printf '%s\n' '---' 'name: understand' 'description: fixture' '---' > "$FAKE_HOME/.agents/skills/understand/SKILL.md"

git -C "$REPO" init -q
printf 'initial\n' > "$REPO/tracked.txt"
printf '/.handoffs/\n' > "$REPO/.gitignore"
git -C "$REPO" add tracked.txt .gitignore
git -C "$REPO" -c user.name=Test -c user.email=test@example.com commit -qm initial
HEAD_COMMIT=$(git -C "$REPO" rev-parse HEAD)
mkdir -p "$REPO/.ua"
printf '{"gitCommitHash":"%s"}\n' "$HEAD_COMMIT" > "$REPO/.ua/meta.json"
printf '{"project":{"gitCommitHash":"%s"}}\n' "$HEAD_COMMIT" > "$REPO/.ua/knowledge-graph.json"
printf '/.ua/\n' >> "$REPO/.git/info/exclude"

printf 'Test: prepare reserves collision-safe paths and configures local exclusion\n'
FIRST_OUT=$TEMP_ROOT/first.out
SECOND_OUT=$TEMP_ROOT/second.out
HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_120000 /bin/bash "$HELPER" prepare "$REPO" > "$FIRST_OUT"
FIRST_FILE=$(field "$FIRST_OUT" handoff_file)
assert_eq "$FIRST_FILE" "$REPO/.handoffs/handoff_20260716_120000.md"
assert_file "$FIRST_FILE"
assert_eq "$(field "$FIRST_OUT" ua_installed)" true
assert_eq "$(field "$FIRST_OUT" ua_freshness)" current
assert_eq "$(field "$FIRST_OUT" working_tree)" clean
printf '# first handoff\n' > "$FIRST_FILE"

HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_120000 /bin/bash "$HELPER" prepare "$REPO" > "$SECOND_OUT"
SECOND_FILE=$(field "$SECOND_OUT" handoff_file)
assert_eq "$SECOND_FILE" "$REPO/.handoffs/handoff_20260716_120000_01.md"
assert_file "$SECOND_FILE"
printf '# second handoff\n' > "$SECOND_FILE"

[ "$(grep -Fxc '/.handoffs/' "$REPO/.git/info/exclude")" -eq 1 ] || fail 'local exclude should contain one handoff rule'
git -C "$REPO" check-ignore -q .handoffs/probe.md || fail '.handoffs should be ignored locally'

printf 'Test: latest selects the newest non-empty handoff from a nested directory\n'
mkdir -p "$REPO/nested/path"
LATEST=$(HOME=$FAKE_HOME /bin/bash "$HELPER" latest "$REPO/nested/path")
assert_eq "$LATEST" "$SECOND_FILE"

printf 'Test: UA freshness distinguishes dirty and stale states\n'
printf 'changed\n' >> "$REPO/tracked.txt"
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$REPO" > "$TEMP_ROOT/dirty.out"
assert_eq "$(field "$TEMP_ROOT/dirty.out" working_tree)" dirty
assert_eq "$(field "$TEMP_ROOT/dirty.out" ua_freshness)" current-at-head-working-tree-dirty

printf '{"gitCommitHash":"0000000000000000000000000000000000000000"}\n' > "$REPO/.ua/meta.json"
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$REPO" > "$TEMP_ROOT/stale.out"
assert_eq "$(field "$TEMP_ROOT/stale.out" ua_freshness)" stale

printf 'Test: worktree handoff stays local while UA resolves to the main checkout\n'
git -C "$REPO" add tracked.txt
git -C "$REPO" -c user.name=Test -c user.email=test@example.com commit -qm update
HEAD_COMMIT=$(git -C "$REPO" rev-parse HEAD)
printf '{"gitCommitHash":"%s"}\n' "$HEAD_COMMIT" > "$REPO/.ua/meta.json"
WORKTREE=$TEMP_ROOT/'feature worktree'
git -C "$REPO" worktree add -q -b feature/test "$WORKTREE"
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$WORKTREE" > "$TEMP_ROOT/worktree.out"
assert_eq "$(field "$TEMP_ROOT/worktree.out" active_worktree)" "$WORKTREE"
assert_eq "$(field "$TEMP_ROOT/worktree.out" main_checkout)" "$REPO"
assert_eq "$(field "$TEMP_ROOT/worktree.out" ua_data_dir)" "$REPO/.ua"

HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_130000 /bin/bash "$HELPER" prepare "$WORKTREE" > "$TEMP_ROOT/worktree-prepare.out"
case "$(field "$TEMP_ROOT/worktree-prepare.out" handoff_file)" in
  "$WORKTREE"/.handoffs/*) ;;
  *) fail 'worktree handoff was not stored in the active worktree' ;;
esac
git -C "$WORKTREE" check-ignore -q .handoffs/probe.md || fail 'worktree handoff path should be ignored'
printf 'feature\n' > "$WORKTREE/feature.txt"
git -C "$WORKTREE" add feature.txt
git -C "$WORKTREE" -c user.name=Test -c user.email=test@example.com commit -qm feature
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$WORKTREE" > "$TEMP_ROOT/worktree-stale.out"
assert_eq "$(field "$TEMP_ROOT/worktree-stale.out" ua_freshness)" stale

printf 'Test: legacy UA directory remains supported\n'
LEGACY_REPO=$TEMP_ROOT/legacy
mkdir -p "$LEGACY_REPO"
git -C "$LEGACY_REPO" init -q
printf 'legacy\n' > "$LEGACY_REPO/file.txt"
git -C "$LEGACY_REPO" add file.txt
git -C "$LEGACY_REPO" -c user.name=Test -c user.email=test@example.com commit -qm initial
LEGACY_HEAD=$(git -C "$LEGACY_REPO" rev-parse HEAD)
mkdir -p "$LEGACY_REPO/.understand-anything"
printf '{"gitCommitHash":"%s"}\n' "$LEGACY_HEAD" > "$LEGACY_REPO/.understand-anything/meta.json"
printf '{}\n' > "$LEGACY_REPO/.understand-anything/knowledge-graph.json"
printf '/.understand-anything/\n' >> "$LEGACY_REPO/.git/info/exclude"
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$LEGACY_REPO" > "$TEMP_ROOT/legacy.out"
assert_eq "$(field "$TEMP_ROOT/legacy.out" ua_data_dir)" "$LEGACY_REPO/.understand-anything"
assert_eq "$(field "$TEMP_ROOT/legacy.out" ua_freshness)" current

printf 'Test: non-Git and unborn repositories degrade gracefully\n'
NON_GIT=$TEMP_ROOT/'non git'
mkdir -p "$NON_GIT"
HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_140000 /bin/bash "$HELPER" prepare "$NON_GIT" > "$TEMP_ROOT/non-git.out"
assert_eq "$(field "$TEMP_ROOT/non-git.out" git_repository)" false
assert_eq "$(field "$TEMP_ROOT/non-git.out" ua_freshness)" missing
assert_file "$(field "$TEMP_ROOT/non-git.out" handoff_file)"

UNBORN=$TEMP_ROOT/unborn
mkdir -p "$UNBORN"
git -C "$UNBORN" init -q
HOME=$FAKE_HOME /bin/bash "$HELPER" status "$UNBORN" > "$TEMP_ROOT/unborn.out"
assert_eq "$(field "$TEMP_ROOT/unborn.out" git_repository)" true
assert_eq "$(field "$TEMP_ROOT/unborn.out" head)" ""
assert_eq "$(field "$TEMP_ROOT/unborn.out" ua_freshness)" missing

printf 'Test: partial UA installation is reported without invoking analysis\n'
PARTIAL_HOME=$TEMP_ROOT/partial-home
PARTIAL_PROJECT=$TEMP_ROOT/partial-project
mkdir -p "$PARTIAL_HOME" "$PARTIAL_PROJECT/.ua"
HOME=$PARTIAL_HOME /bin/bash "$HELPER" status "$PARTIAL_PROJECT" > "$TEMP_ROOT/partial.out"
assert_eq "$(field "$TEMP_ROOT/partial.out" ua_installed)" false
assert_eq "$(field "$TEMP_ROOT/partial.out" ua_data_dir)" "$PARTIAL_PROJECT/.ua"
assert_eq "$(field "$TEMP_ROOT/partial.out" ua_freshness)" missing

printf 'Test: legacy UA directory remains authoritative when both names exist\n'
DUAL_PROJECT=$TEMP_ROOT/dual-project
mkdir -p "$DUAL_PROJECT/.understand-anything" "$DUAL_PROJECT/.ua"
printf '{}\n' > "$DUAL_PROJECT/.ua/knowledge-graph.json"
HOME=$PARTIAL_HOME /bin/bash "$HELPER" status "$DUAL_PROJECT" > "$TEMP_ROOT/dual.out"
assert_eq "$(field "$TEMP_ROOT/dual.out" ua_data_dir)" "$DUAL_PROJECT/.understand-anything"
assert_eq "$(field "$TEMP_ROOT/dual.out" ua_freshness)" missing

printf 'Test: concurrent same-second saves reserve distinct files\n'
CONCURRENT=$TEMP_ROOT/concurrent
mkdir -p "$CONCURRENT"
HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_145000 /bin/bash "$HELPER" prepare "$CONCURRENT" > "$TEMP_ROOT/concurrent-1.out" &
PID_ONE=$!
HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_145000 /bin/bash "$HELPER" prepare "$CONCURRENT" > "$TEMP_ROOT/concurrent-2.out" &
PID_TWO=$!
wait "$PID_ONE"
wait "$PID_TWO"
CONCURRENT_ONE=$(field "$TEMP_ROOT/concurrent-1.out" handoff_file)
CONCURRENT_TWO=$(field "$TEMP_ROOT/concurrent-2.out" handoff_file)
[ "$CONCURRENT_ONE" != "$CONCURRENT_TWO" ] || fail 'concurrent saves reserved the same path'
assert_file "$CONCURRENT_ONE"
assert_file "$CONCURRENT_TWO"

printf 'Test: latest ignores abandoned empty reservations\n'
EMPTY_ONLY=$TEMP_ROOT/empty-only
mkdir -p "$EMPTY_ONLY"
HOME=$FAKE_HOME HANDOFF_TIMESTAMP=20260716_150000 /bin/bash "$HELPER" prepare "$EMPTY_ONLY" > "$TEMP_ROOT/empty-only.out"
if HOME=$FAKE_HOME /bin/bash "$HELPER" latest "$EMPTY_ONLY" > "$TEMP_ROOT/empty-latest.out" 2>&1; then
  fail 'latest should ignore empty reserved files'
fi
assert_contains "$TEMP_ROOT/empty-latest.out" 'No non-empty handoff found'

printf 'PASS: handoff-context tests\n'
