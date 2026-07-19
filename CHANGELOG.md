# Changelog

All notable user-visible changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- A detailed graph-assisted feature workflow covering repository setup,
  planning, plan review and approval, implementation, testing, and session
  handoff, including explicit graph invocation, targeted source verification,
  guidance for minimizing UA token usage, and the recommended graph-update and
  handoff sequence.
- Publish-ready README, contribution, conduct, security, and support guidance.
- GitHub issue and pull-request templates.
- Cross-platform continuous integration for shell tests, ShellCheck, and
  Markdown linting.
- A single local test entry point.
- Offline UA installation from a downloaded and unzipped repository through
  `--ua-local PATH`.

### Changed

- Simplified repository ignore rules for a shell-first project.
- Expanded the detailed UA and handoff operating guide.
- Local UA installation uses Copilot's global skills directory instead of its
  plugin marketplace, avoiding local-path policy validation failures.

## Initial implementation

### Added

- Portable `handoff` skill with explicit save and load operations.
- Deterministic helper for project state, UA freshness, collision-safe files,
  and repository-local Git exclusion.
- Cross-agent installer for Codex, Claude Code, Copilot CLI, and Gemini CLI.
- Isolated installer, Git, worktree, legacy-UA, and concurrency fixtures.
