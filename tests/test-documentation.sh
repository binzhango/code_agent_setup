#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -P "$TEST_DIR/.." && pwd)
FAILED=0

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  FAILED=1
}

required_files=(
  README.md
  UA_AND_HANDOFF_GUIDE.md
  CONTRIBUTING.md
  CODE_OF_CONDUCT.md
  SECURITY.md
  SUPPORT.md
  CHANGELOG.md
  LICENSE
  .github/PULL_REQUEST_TEMPLATE.md
  .github/ISSUE_TEMPLATE/bug_report.md
  .github/ISSUE_TEMPLATE/feature_request.md
)

cd "$ROOT_DIR"

for required_file in "${required_files[@]}"; do
  [ -f "$required_file" ] || fail "missing publishing file: $required_file"
done

while IFS= read -r -d '' markdown_file; do
  if [ ! -s "$markdown_file" ]; then
    fail "empty Markdown file: $markdown_file"
    continue
  fi

  if ! grep -Eq '^#{1,6} ' "$markdown_file"; then
    fail "missing Markdown heading: $markdown_file"
  fi

  if ! awk '/[ \t]+$/ { print FILENAME ":" FNR ": trailing whitespace"; bad=1 } END { exit bad }' "$markdown_file"; then
    FAILED=1
  fi

  final_byte=$(tail -c 1 "$markdown_file" | od -An -t u1 | tr -d '[:space:]')
  [ "$final_byte" = 10 ] || fail "missing final newline: $markdown_file"

  if LC_ALL=C grep -q "$(printf '\r')" "$markdown_file"; then
    fail "CRLF line ending found: $markdown_file"
  fi

  if grep -Eq '/Users/|/home/[^/[:space:]]+/' "$markdown_file"; then
    fail "private absolute path found: $markdown_file"
  fi
done < <(
  find . -type f -name '*.md' \
    -not -path './.git/*' \
    -not -path './.handoffs/*' \
    -not -path './.ua/*' \
    -not -path './.understand-anything/*' \
    -print0
)

if [ "$FAILED" -ne 0 ]; then
  exit 1
fi

printf 'PASS: documentation tests\n'
