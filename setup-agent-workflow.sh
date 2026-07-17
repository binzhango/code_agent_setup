#!/usr/bin/env bash

# Install Understand Anything and the supplemental session-handoff skill for
# supported coding-agent CLIs. This script only configures global tooling; it
# never launches an agent or analyzes a project.

set -u
set -o pipefail

PROGRAM=${0##*/}
FORCE=0
YES=0
DRY_RUN=0
SKIP_UA=0
UA_LOCAL_DIR=""
FAILURES=0
SUCCESSES=0
TEMP_ROOT=""
MATERIALIZED_SKILL=""
UA_INSTALLER=""

UA_INSTALL_URL=${UA_INSTALL_URL:-https://raw.githubusercontent.com/Egonex-AI/Understand-Anything/main/install.sh}

usage() {
  cat <<EOF
Usage: $PROGRAM [options]

Auto-detect Codex, Claude Code, Copilot CLI, and Gemini, then install:
  1. Understand Anything using its documented or local platform method
  2. The supplemental global handoff skill bundled with this script

Options:
  --yes       Do not ask for confirmation
  --dry-run   Print planned actions without downloading or writing files
  --skip-ua   Install only the handoff skill
  --ua-local PATH
              Install UA from an unzipped local repository instead of GitHub
  --force     Back up and replace conflicting global handoff or UA paths
  -h, --help  Show this help

Environment:
  UA_INSTALL_URL  Override the official UA installer URL (useful for mirrors/tests)
  UA_REPO_URL     Passed through to the official UA installer when set
EOF
}

info() {
  printf '%s\n' "$*"
}

warn() {
  printf 'Warning: %s\n' "$*" >&2
}

record_success() {
  SUCCESSES=$((SUCCESSES + 1))
  printf '  OK: %s\n' "$*"
}

record_failure() {
  FAILURES=$((FAILURES + 1))
  printf '  FAILED: %s\n' "$*" >&2
}

print_command() {
  printf '  +'
  printf ' %q' "$@"
  printf '\n'
}

cleanup() {
  if [ "$DRY_RUN" -eq 0 ] && [ -n "$TEMP_ROOT" ] && [ -d "$TEMP_ROOT" ]; then
    rm -rf "$TEMP_ROOT"
  fi
}

trap cleanup EXIT
trap 'cleanup; exit 129' HUP
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

while [ "$#" -gt 0 ]; do
  case "$1" in
    --yes)
      YES=1
      ;;
    --dry-run)
      DRY_RUN=1
      ;;
    --skip-ua)
      SKIP_UA=1
      ;;
    --ua-local)
      if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        printf '%s requires a directory path.\n' "$1" >&2
        exit 2
      fi
      UA_LOCAL_DIR=$2
      shift
      ;;
    --force)
      FORCE=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [ "$SKIP_UA" -eq 1 ] && [ -n "$UA_LOCAL_DIR" ]; then
  printf '%s cannot be combined with --ua-local.\n' '--skip-ua' >&2
  exit 2
fi

if [ -z "${BASH_VERSION:-}" ] || [ "${BASH_VERSINFO[0]:-0}" -lt 3 ]; then
  printf '%s requires Bash 3.2 or newer.\n' "$PROGRAM" >&2
  exit 1
fi

if [ -z "${HOME:-}" ]; then
  printf 'HOME must be set.\n' >&2
  exit 1
fi

case "$(uname -s 2>/dev/null || printf unknown)" in
  Darwin|Linux)
    ;;
  *)
    printf '%s supports macOS and Linux only.\n' "$PROGRAM" >&2
    exit 1
    ;;
esac

# Resolve the real script directory without relying on GNU readlink -f.
SOURCE=${BASH_SOURCE[0]}
while [ -h "$SOURCE" ]; do
  SOURCE_DIR=$(cd -P "$(dirname "$SOURCE")" >/dev/null 2>&1 && pwd)
  LINK_TARGET=$(readlink "$SOURCE")
  case "$LINK_TARGET" in
    /*) SOURCE=$LINK_TARGET ;;
    *) SOURCE=$SOURCE_DIR/$LINK_TARGET ;;
  esac
done
SCRIPT_DIR=$(cd -P "$(dirname "$SOURCE")" >/dev/null 2>&1 && pwd)
HANDOFF_SOURCE=$SCRIPT_DIR/skills/handoff

if [ -n "$UA_LOCAL_DIR" ]; then
  if [ ! -d "$UA_LOCAL_DIR" ]; then
    printf 'Local UA directory not found: %s\n' "$UA_LOCAL_DIR" >&2
    exit 1
  fi
  UA_LOCAL_DIR=$(cd -P "$UA_LOCAL_DIR" >/dev/null 2>&1 && pwd)
  if [ ! -d "$UA_LOCAL_DIR/understand-anything-plugin/skills" ]; then
    printf 'Local UA skills not found under %s/understand-anything-plugin/skills\n' \
      "$UA_LOCAL_DIR" >&2
    exit 1
  fi
fi

if [ ! -f "$HANDOFF_SOURCE/SKILL.md" ]; then
  printf 'Bundled handoff skill not found at %s\n' "$HANDOFF_SOURCE" >&2
  exit 1
fi

CODEX_FOUND=0
CLAUDE_FOUND=0
COPILOT_FOUND=0
GEMINI_FOUND=0

command -v codex >/dev/null 2>&1 && CODEX_FOUND=1
command -v claude >/dev/null 2>&1 && CLAUDE_FOUND=1
command -v copilot >/dev/null 2>&1 && COPILOT_FOUND=1
command -v gemini >/dev/null 2>&1 && GEMINI_FOUND=1

if [ "$CODEX_FOUND" -eq 0 ] && [ "$CLAUDE_FOUND" -eq 0 ] && \
   [ "$COPILOT_FOUND" -eq 0 ] && [ "$GEMINI_FOUND" -eq 0 ]; then
  printf 'No supported agent CLI detected (codex, claude, copilot, gemini).\n' >&2
  exit 1
fi

DETECTED=""
[ "$CODEX_FOUND" -eq 1 ] && DETECTED="$DETECTED codex"
[ "$CLAUDE_FOUND" -eq 1 ] && DETECTED="$DETECTED claude"
[ "$COPILOT_FOUND" -eq 1 ] && DETECTED="$DETECTED copilot"
[ "$GEMINI_FOUND" -eq 1 ] && DETECTED="$DETECTED gemini"

info "Detected agents:${DETECTED}"
info "Handoff source: $HANDOFF_SOURCE"
if [ "$SKIP_UA" -eq 1 ]; then
  info "UA installation: skipped"
elif [ -n "$UA_LOCAL_DIR" ]; then
  info "UA local source: $UA_LOCAL_DIR"
else
  info "UA installer: $UA_INSTALL_URL"
fi

if [ "$DRY_RUN" -eq 0 ] && [ "$YES" -eq 0 ]; then
  if [ ! -t 0 ]; then
    printf 'Confirmation requires a terminal; rerun with --yes.\n' >&2
    exit 1
  fi
  printf 'Continue with global installation under %s? [y/N] ' "$HOME"
  read -r REPLY
  case "$REPLY" in
    y|Y|yes|YES)
      ;;
    *)
      info "Cancelled."
      exit 0
      ;;
  esac
fi

ensure_temp_root() {
  if [ -n "$TEMP_ROOT" ]; then
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    TEMP_ROOT=${TMPDIR:-/tmp}/setup-agent-workflow.dry-run
    return 0
  fi
  TEMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/setup-agent-workflow.XXXXXX") || return 1
}

next_backup_path() {
  local destination=$1
  local stamp base candidate index suffix
  stamp=$(date '+%Y%m%d_%H%M%S')
  base=${destination}.backup.${stamp}
  candidate=$base
  index=1
  while [ -e "$candidate" ] || [ -L "$candidate" ]; do
    suffix=$(printf '%02d' "$index")
    candidate=${base}_${suffix}
    index=$((index + 1))
  done
  printf '%s\n' "$candidate"
}

install_skill_copy() {
  local source_dir=$1
  local destination=$2
  local label=$3
  local parent backup stage
  backup=""

  if [ "$DRY_RUN" -eq 1 ]; then
    info "  PLAN: install handoff for $label at $destination"
    return 0
  fi

  parent=$(dirname "$destination")
  if ! mkdir -p "$parent"; then
    record_failure "cannot create $parent for $label"
    return 1
  fi

  if [ -e "$destination" ] || [ -L "$destination" ]; then
    if [ -d "$destination" ] && diff -qr "$source_dir" "$destination" >/dev/null 2>&1; then
      record_success "handoff already current for $label"
      return 0
    fi

    if [ "$FORCE" -ne 1 ]; then
      record_failure "conflicting handoff skill at $destination (use --force to back it up)"
      return 1
    fi

    backup=$(next_backup_path "$destination")
    if ! mv "$destination" "$backup"; then
      record_failure "cannot back up $destination for $label"
      return 1
    fi
    info "  Backup: $backup"
  fi

  stage=$(mktemp -d "$parent/.handoff-install.XXXXXX") || {
    if [ -n "$backup" ] && [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
      mv "$backup" "$destination" || true
    fi
    record_failure "cannot create staging directory in $parent"
    return 1
  }
  if ! cp -R "$source_dir/." "$stage/"; then
    rm -rf "$stage"
    if [ -n "$backup" ] && [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
      mv "$backup" "$destination" || true
    fi
    record_failure "cannot stage handoff for $label"
    return 1
  fi
  if ! mv "$stage" "$destination"; then
    rm -rf "$stage"
    if [ -n "$backup" ] && [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
      mv "$backup" "$destination" || true
    fi
    record_failure "cannot install handoff at $destination"
    return 1
  fi

  record_success "installed handoff for $label at $destination"
}

materialize_claude_skill() {
  local destination skill_file rendered
  ensure_temp_root || return 1
  destination=$TEMP_ROOT/claude-handoff
  skill_file=$destination/SKILL.md
  rendered=$destination/SKILL.md.rendered

  if [ "$DRY_RUN" -eq 1 ]; then
    MATERIALIZED_SKILL=$HANDOFF_SOURCE
    return 0
  fi

  mkdir -p "$destination" || return 1
  cp -R "$HANDOFF_SOURCE/." "$destination/" || return 1
  awk '
    BEGIN { delimiters = 0 }
    $0 == "---" {
      delimiters++
      if (delimiters == 2) {
        print "argument-hint: \"What will the next session be used for?\""
        print "disable-model-invocation: true"
      }
    }
    { print }
  ' "$skill_file" > "$rendered" || return 1
  mv "$rendered" "$skill_file" || return 1
  MATERIALIZED_SKILL=$destination
}

download_ua_installer() {
  local installer
  ensure_temp_root || return 1
  installer=$TEMP_ROOT/ua-install.sh

  if ! command -v curl >/dev/null 2>&1; then
    record_failure "curl is required to download the UA installer"
    return 1
  fi
  if ! curl -fsSL "$UA_INSTALL_URL" -o "$installer"; then
    record_failure "could not download the UA installer"
    return 1
  fi
  if [ ! -s "$installer" ]; then
    record_failure "downloaded UA installer is empty"
    return 1
  fi
  UA_INSTALLER=$installer
}

install_ua_standard() {
  local platform=$1
  local label=$2
  local installer

  if [ "$DRY_RUN" -eq 1 ]; then
    ensure_temp_root || return 1
    installer=$TEMP_ROOT/ua-install.sh
    print_command curl -fsSL "$UA_INSTALL_URL" -o "$installer"
    print_command bash "$installer" "$platform"
    return 0
  fi

  download_ua_installer || return 1
  installer=$UA_INSTALLER
  if bash "$installer" "$platform"; then
    record_success "installed UA for $label"
    return 0
  fi
  record_failure "UA installer failed for $label"
  return 1
}

install_ua_symlink() {
  local source=$1
  local destination=$2
  local label=$3
  local current backup

  if [ "$DRY_RUN" -eq 1 ]; then
    print_command ln -s "$source" "$destination"
    return 0
  fi

  if [ -L "$destination" ]; then
    current=$(readlink "$destination" 2>/dev/null || true)
    if [ "$current" = "$source" ]; then
      info "  Current: $label"
      return 0
    fi
  fi

  if [ -e "$destination" ] || [ -L "$destination" ]; then
    if [ "$FORCE" -ne 1 ]; then
      record_failure "conflicting UA path at $destination (use --force to back it up)"
      return 1
    fi
    backup=$(next_backup_path "$destination")
    if ! mv "$destination" "$backup"; then
      record_failure "cannot back up conflicting UA path at $destination"
      return 1
    fi
    info "  Backup: $backup"
  fi

  if ! ln -s "$source" "$destination"; then
    record_failure "cannot link $label at $destination"
    return 1
  fi
  info "  Linked: $destination -> $source"
}

install_ua_local_standard() {
  local label=$1
  local plugin_root skills_root target skill source destination failed
  plugin_root=$UA_LOCAL_DIR/understand-anything-plugin
  skills_root=$plugin_root/skills
  target=$HOME/.agents/skills
  failed=0

  if [ "$DRY_RUN" -eq 1 ]; then
    print_command mkdir -p "$target"
  elif ! mkdir -p "$target"; then
    record_failure "cannot create UA skill directory at $target"
    return 1
  fi

  for source in "$skills_root"/*; do
    [ -d "$source" ] || continue
    skill=${source##*/}
    destination=$target/$skill
    install_ua_symlink "$source" "$destination" "$skill skill" || failed=1
  done
  install_ua_symlink "$plugin_root" "$HOME/.understand-anything-plugin" \
    'UA plugin root' || failed=1

  if [ "$failed" -eq 0 ]; then
    if [ "$DRY_RUN" -eq 0 ]; then
      record_success "installed local UA for $label"
    fi
    return 0
  fi
  return 1
}

install_ua_claude() {
  local marketplace_output install_output

  if [ "$DRY_RUN" -eq 1 ]; then
    print_command claude plugin marketplace add Egonex-AI/Understand-Anything
    print_command claude plugin install understand-anything@understand-anything
    return 0
  fi

  marketplace_output=$(claude plugin marketplace list 2>&1 || true)
  if ! printf '%s\n' "$marketplace_output" | grep -qi 'understand-anything'; then
    if ! claude plugin marketplace add Egonex-AI/Understand-Anything; then
      record_failure "could not add the UA Claude marketplace"
      return 1
    fi
  fi

  if install_output=$(claude plugin install understand-anything@understand-anything 2>&1); then
    [ -n "$install_output" ] && printf '%s\n' "$install_output"
    record_success "installed UA for Claude Code"
    return 0
  fi
  if printf '%s\n' "$install_output" | grep -qi 'already installed'; then
    record_success "UA already installed for Claude Code"
    return 0
  fi
  [ -n "$install_output" ] && printf '%s\n' "$install_output" >&2
  record_failure "UA plugin installation failed for Claude Code"
  return 1
}

install_ua_local_claude() {
  local install_output

  if [ ! -f "$UA_LOCAL_DIR/.claude-plugin/marketplace.json" ]; then
    record_failure "local UA repository has no .claude-plugin/marketplace.json for Claude Code"
    return 1
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    print_command claude plugin marketplace add "$UA_LOCAL_DIR"
    print_command claude plugin install understand-anything@understand-anything
    return 0
  fi
  if ! claude plugin marketplace add "$UA_LOCAL_DIR"; then
    record_failure "could not add the local UA Claude marketplace"
    return 1
  fi
  if install_output=$(claude plugin install understand-anything@understand-anything 2>&1); then
    [ -n "$install_output" ] && printf '%s\n' "$install_output"
    record_success "installed local UA for Claude Code"
    return 0
  fi
  if printf '%s\n' "$install_output" | grep -qi 'already installed'; then
    record_success "local UA already installed for Claude Code"
    return 0
  fi
  [ -n "$install_output" ] && printf '%s\n' "$install_output" >&2
  record_failure "local UA plugin installation failed for Claude Code"
  return 1
}

install_ua_copilot() {
  local list_output

  if [ "$DRY_RUN" -eq 1 ]; then
    print_command copilot plugin install Egonex-AI/Understand-Anything:understand-anything-plugin
    return 0
  fi

  list_output=$(copilot plugin list 2>&1 || true)
  if printf '%s\n' "$list_output" | grep -qi 'understand-anything'; then
    record_success "UA already installed for Copilot CLI"
    return 0
  fi
  if copilot plugin install Egonex-AI/Understand-Anything:understand-anything-plugin; then
    record_success "installed UA for Copilot CLI"
    return 0
  fi
  record_failure "UA plugin installation failed for Copilot CLI"
  return 1
}

install_ua_local_copilot() {
  local plugin_root
  plugin_root=$UA_LOCAL_DIR/understand-anything-plugin

  if [ "$DRY_RUN" -eq 1 ]; then
    print_command copilot plugin install "$plugin_root"
    return 0
  fi
  if copilot plugin install "$plugin_root"; then
    record_success "installed local UA for Copilot CLI"
    return 0
  fi
  record_failure "local UA plugin installation failed for Copilot CLI"
  return 1
}

info "Installing handoff skill..."

if [ "$CODEX_FOUND" -eq 1 ] || [ "$GEMINI_FOUND" -eq 1 ]; then
  SHARED_LABEL=""
  [ "$CODEX_FOUND" -eq 1 ] && SHARED_LABEL="Codex"
  if [ "$GEMINI_FOUND" -eq 1 ]; then
    [ -n "$SHARED_LABEL" ] && SHARED_LABEL="$SHARED_LABEL and Gemini" || SHARED_LABEL="Gemini"
  fi
  install_skill_copy "$HANDOFF_SOURCE" "$HOME/.agents/skills/handoff" "$SHARED_LABEL" || true
fi

if [ "$CLAUDE_FOUND" -eq 1 ]; then
  if materialize_claude_skill; then
    CLAUDE_SOURCE=$MATERIALIZED_SKILL
  else
    record_failure "could not materialize Claude-specific handoff metadata"
    CLAUDE_SOURCE=""
  fi
  if [ -n "$CLAUDE_SOURCE" ]; then
    install_skill_copy "$CLAUDE_SOURCE" "$HOME/.claude/skills/handoff" "Claude Code" || true
  fi
fi

if [ "$COPILOT_FOUND" -eq 1 ]; then
  install_skill_copy "$HANDOFF_SOURCE" "$HOME/.copilot/skills/handoff" "Copilot CLI" || true
fi

if [ "$SKIP_UA" -eq 0 ]; then
  info "Installing Understand Anything..."

  # Codex and Gemini currently share ~/.agents/skills in the upstream installer,
  # so one installation configures both without a duplicate clone/update.
  if [ "$CODEX_FOUND" -eq 1 ]; then
    STANDARD_LABEL="Codex"
    [ "$GEMINI_FOUND" -eq 1 ] && STANDARD_LABEL="Codex and Gemini"
    if [ -n "$UA_LOCAL_DIR" ]; then
      install_ua_local_standard "$STANDARD_LABEL" || true
    else
      install_ua_standard codex "$STANDARD_LABEL" || true
    fi
  elif [ "$GEMINI_FOUND" -eq 1 ]; then
    if [ -n "$UA_LOCAL_DIR" ]; then
      install_ua_local_standard "Gemini" || true
    else
      install_ua_standard gemini "Gemini" || true
    fi
  fi

  if [ "$CLAUDE_FOUND" -eq 1 ]; then
    if [ -n "$UA_LOCAL_DIR" ]; then
      install_ua_local_claude || true
    else
      install_ua_claude || true
    fi
  fi
  if [ "$COPILOT_FOUND" -eq 1 ]; then
    if [ -n "$UA_LOCAL_DIR" ]; then
      install_ua_local_copilot || true
    else
      install_ua_copilot || true
    fi
  fi
fi

if [ "$DRY_RUN" -eq 1 ]; then
  info "Dry run complete; no files were written and no installers were executed."
  exit 0
fi

info "Installation summary: $SUCCESSES successful step(s), $FAILURES failed step(s)."
if [ "$FAILURES" -gt 0 ]; then
  exit 1
fi

info "Open a new agent session before using the installed skills."
info "Save: handoff \"next-session focus\" (Codex: \$handoff)"
info "Load: handoff load (Codex: \$handoff load)"
