#!/usr/bin/env bash

# Deterministically resolve session-handoff paths and lightweight repository/UA
# status. It never invokes an agent or an Understand Anything skill.

set -u
set -o pipefail

usage() {
  cat <<EOF
Usage: ${0##*/} prepare [directory]
       ${0##*/} status  [directory]
       ${0##*/} latest  [directory]

prepare  Create .handoffs, configure local Git exclusion, reserve a unique file,
         and print tab-separated context fields.
status   Print the same context fields without writing anything.
latest   Print the newest non-empty handoff path for the project.
EOF
}

emit() {
  printf '%s\t%s\n' "$1" "$2"
}

physical_dir() {
  (cd -P "$1" >/dev/null 2>&1 && pwd)
}

absolute_git_path() {
  local project_root=$1
  local raw_path=$2
  case "$raw_path" in
    /*) physical_dir "$raw_path" ;;
    *) physical_dir "$project_root/$raw_path" ;;
  esac
}

resolve_project() {
  local requested=$1
  local start git_root git_dir_raw common_dir_raw

  start=$(physical_dir "$requested") || {
    printf 'Directory not found: %s\n' "$requested" >&2
    return 1
  }
  START_DIR=$start
  IS_GIT=false
  PROJECT_ROOT=$start
  MAIN_ROOT=$start
  GIT_DIR_ABS=""
  COMMON_DIR_ABS=""

  if git_root=$(git -C "$start" rev-parse --show-toplevel 2>/dev/null); then
    IS_GIT=true
    PROJECT_ROOT=$(physical_dir "$git_root") || return 1
    MAIN_ROOT=$PROJECT_ROOT
    git_dir_raw=$(git -C "$PROJECT_ROOT" rev-parse --git-dir 2>/dev/null || true)
    common_dir_raw=$(git -C "$PROJECT_ROOT" rev-parse --git-common-dir 2>/dev/null || true)
    [ -n "$git_dir_raw" ] && GIT_DIR_ABS=$(absolute_git_path "$PROJECT_ROOT" "$git_dir_raw" || true)
    [ -n "$common_dir_raw" ] && COMMON_DIR_ABS=$(absolute_git_path "$PROJECT_ROOT" "$common_dir_raw" || true)
    if [ -n "$GIT_DIR_ABS" ] && [ -n "$COMMON_DIR_ABS" ] && [ "$GIT_DIR_ABS" != "$COMMON_DIR_ABS" ]; then
      MAIN_ROOT=$(physical_dir "$(dirname "$COMMON_DIR_ABS")" || printf '%s' "$PROJECT_ROOT")
    fi
  fi

  HANDOFF_DIR=$PROJECT_ROOT/.handoffs
}

resolve_ua() {
  local candidate root
  UA_DATA_DIR=""
  UA_GRAPH=""

  # UA keeps using the legacy directory whenever it exists. Check the active
  # worktree first, then the main checkout used by UA's worktree redirection.
  for root in "$PROJECT_ROOT" "$MAIN_ROOT"; do
    for candidate in "$root/.understand-anything" "$root/.ua"; do
      if [ -d "$candidate" ]; then
        UA_DATA_DIR=$candidate
        break 2
      fi
    done
  done

  [ -n "$UA_DATA_DIR" ] || UA_DATA_DIR=$PROJECT_ROOT/.ua
  UA_GRAPH=$UA_DATA_DIR/knowledge-graph.json
}

detect_ua_installation() {
  local home_dir=${HOME:-}
  UA_INSTALLED=false
  if [ -n "$home_dir" ] && { \
     [ -f "$home_dir/.agents/skills/understand/SKILL.md" ] || \
     [ -f "$home_dir/.copilot/skills/understand/SKILL.md" ] || \
     [ -f "$home_dir/.claude/skills/understand/SKILL.md" ] || \
     [ -e "$home_dir/.understand-anything-plugin" ]; \
  }; then
    UA_INSTALLED=true
  elif [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -f "$CLAUDE_PLUGIN_ROOT/skills/understand/SKILL.md" ]; then
    UA_INSTALLED=true
  fi
}

extract_graph_commit() {
  local file=$1
  [ -f "$file" ] || return 0
  grep -m 1 '"gitCommitHash"[[:space:]]*:' "$file" 2>/dev/null |
    sed -E 's/.*"gitCommitHash"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/'
}

gather_status() {
  local status_output meta_file
  BRANCH="unavailable"
  HEAD_COMMIT=""
  WORKTREE_STATE="unknown"
  CHANGED_ENTRIES="unknown"
  UA_RECORDED_COMMIT=""
  UA_FRESHNESS="unknown"

  if [ "$IS_GIT" = true ]; then
    HEAD_COMMIT=$(git -C "$PROJECT_ROOT" rev-parse --verify HEAD 2>/dev/null || true)
    BRANCH=$(git -C "$PROJECT_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null || true)
    if [ -z "$BRANCH" ]; then
      [ -n "$HEAD_COMMIT" ] && BRANCH="detached" || BRANCH="unborn"
    fi
    status_output=$(git -C "$PROJECT_ROOT" status --porcelain=v1 2>/dev/null || true)
    if [ -n "$status_output" ]; then
      WORKTREE_STATE=dirty
      CHANGED_ENTRIES=$(printf '%s\n' "$status_output" | wc -l | tr -d '[:space:]')
    else
      WORKTREE_STATE=clean
      CHANGED_ENTRIES=0
    fi
  fi

  resolve_ua
  detect_ua_installation
  if [ -f "$UA_GRAPH" ]; then
    meta_file=$UA_DATA_DIR/meta.json
    UA_RECORDED_COMMIT=$(extract_graph_commit "$meta_file")
    [ -n "$UA_RECORDED_COMMIT" ] || UA_RECORDED_COMMIT=$(extract_graph_commit "$UA_GRAPH")

    if [ "$IS_GIT" != true ] || [ -z "$HEAD_COMMIT" ] || [ -z "$UA_RECORDED_COMMIT" ]; then
      UA_FRESHNESS="unknown"
    elif [ "$HEAD_COMMIT" != "$UA_RECORDED_COMMIT" ]; then
      UA_FRESHNESS="stale"
    elif [ "$WORKTREE_STATE" = dirty ]; then
      UA_FRESHNESS="current-at-head-working-tree-dirty"
    else
      UA_FRESHNESS="current"
    fi
  else
    UA_FRESHNESS="missing"
  fi
}

emit_status() {
  emit project_root "$PROJECT_ROOT"
  emit active_worktree "$PROJECT_ROOT"
  emit main_checkout "$MAIN_ROOT"
  emit git_repository "$IS_GIT"
  emit branch "$BRANCH"
  emit head "$HEAD_COMMIT"
  emit working_tree "$WORKTREE_STATE"
  emit changed_entries "$CHANGED_ENTRIES"
  emit handoff_dir "$HANDOFF_DIR"
  emit ua_installed "$UA_INSTALLED"
  emit ua_data_dir "$UA_DATA_DIR"
  if [ -f "$UA_GRAPH" ]; then
    emit ua_graph "$UA_GRAPH"
  else
    emit ua_graph "missing"
  fi
  emit ua_recorded_commit "$UA_RECORDED_COMMIT"
  emit ua_freshness "$UA_FRESHNESS"
}

configure_local_exclude() {
  local exclude_raw exclude_file
  [ "$IS_GIT" = true ] || return 0
  exclude_raw=$(git -C "$PROJECT_ROOT" rev-parse --git-path info/exclude 2>/dev/null) || return 1
  case "$exclude_raw" in
    /*) exclude_file=$exclude_raw ;;
    *) exclude_file=$PROJECT_ROOT/$exclude_raw ;;
  esac
  mkdir -p "$(dirname "$exclude_file")" || return 1
  if [ -f "$exclude_file" ] && grep -Fxq '/.handoffs/' "$exclude_file"; then
    return 0
  fi
  if [ -s "$exclude_file" ]; then
    printf '\n' >> "$exclude_file" || return 1
  fi
  printf '/.handoffs/\n' >> "$exclude_file"
}

reserve_handoff() {
  local stamp base candidate index suffix
  mkdir -p "$HANDOFF_DIR" || return 1
  stamp=${HANDOFF_TIMESTAMP:-$(date '+%Y%m%d_%H%M%S')}
  base=$HANDOFF_DIR/handoff_$stamp
  candidate=$base.md
  index=1
  while ! (set -C; : > "$candidate") 2>/dev/null; do
    suffix=$(printf '%02d' "$index")
    candidate=${base}_${suffix}.md
    index=$((index + 1))
  done
  HANDOFF_FILE=$candidate
}

latest_handoff() {
  local candidate latest
  latest=""
  if [ -d "$HANDOFF_DIR" ]; then
    for candidate in "$HANDOFF_DIR"/handoff_*.md; do
      [ -s "$candidate" ] || continue
      if [ -z "$latest" ] || [[ "$candidate" > "$latest" ]]; then
        latest=$candidate
      fi
    done
  fi
  [ -n "$latest" ] || return 1
  printf '%s\n' "$latest"
}

COMMAND=${1:-}
START=${2:-.}

case "$COMMAND" in
  prepare)
    resolve_project "$START" || exit 1
    mkdir -p "$HANDOFF_DIR" || exit 1
    configure_local_exclude || {
      printf 'Could not configure local Git exclusion for %s\n' "$HANDOFF_DIR" >&2
      exit 1
    }
    reserve_handoff || exit 1
    gather_status
    emit_status
    emit handoff_file "$HANDOFF_FILE"
    ;;
  status)
    resolve_project "$START" || exit 1
    gather_status
    emit_status
    ;;
  latest)
    resolve_project "$START" || exit 1
    latest_handoff || {
      printf 'No non-empty handoff found in %s\n' "$HANDOFF_DIR" >&2
      exit 1
    }
    ;;
  -h|--help|help)
    usage
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
