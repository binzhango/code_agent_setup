#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -P "$TEST_DIR/.." && pwd)

SCRIPTS=(
  "$ROOT_DIR/setup-agent-workflow.sh"
  "$ROOT_DIR/skills/handoff/scripts/handoff-context.sh"
  "$TEST_DIR/run.sh"
  "$TEST_DIR/test-documentation.sh"
  "$TEST_DIR/test-handoff-context.sh"
  "$TEST_DIR/test-setup-agent-workflow.sh"
)

printf 'Checking Bash syntax\n'
for script in "${SCRIPTS[@]}"; do
  /bin/bash -n "$script"
done

if command -v shellcheck >/dev/null 2>&1; then
  printf 'Running ShellCheck\n'
  shellcheck --severity=error "${SCRIPTS[@]}"
else
  printf 'ShellCheck unavailable; skipping local shell analysis\n'
fi

printf 'Running documentation tests\n'
/bin/bash "$TEST_DIR/test-documentation.sh"

printf 'Running installer tests\n'
/bin/bash "$TEST_DIR/test-setup-agent-workflow.sh"

printf 'Running handoff-context tests\n'
/bin/bash "$TEST_DIR/test-handoff-context.sh"

printf 'PASS: all tests\n'
