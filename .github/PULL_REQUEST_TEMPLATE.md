# Pull request

## Summary

Describe the user-visible outcome and why the change is needed.

## Validation

List the checks run and their high-level results. Do not paste long logs.

## Compatibility

Note any effect on Codex, Claude Code, Copilot CLI, Gemini CLI, Bash 3.2, Git
worktrees, legacy UA data, or non-Git directories.

## Checklist

- [ ] The change keeps UA and handoff responsibilities supplemental.
- [ ] The handoff skill never invokes UA automatically.
- [ ] `./tests/run.sh` passes.
- [ ] Documentation and changelog entries are updated where needed.
- [ ] Tests do not install global tooling, run UA, or expose sensitive data.
