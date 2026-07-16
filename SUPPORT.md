# Support

## Start with the documentation

- [README.md](README.md) covers installation and the normal workflow.
- [UA_AND_HANDOFF_GUIDE.md](UA_AND_HANDOFF_GUIDE.md) covers detailed behavior,
  ownership, worktrees, graph freshness, and edge cases.
- `./setup-agent-workflow.sh --help` documents installer flags.

## Ask for project help

Open a GitHub issue when the problem concerns this repository's installer,
handoff skill, helper, tests, or documentation. Include:

- operating system and Bash version;
- detected agent CLI and its version;
- command used and expected behavior;
- concise error output with secrets and personal paths removed;
- whether `--dry-run` or `--skip-ua` changes the result.

Use the bug-report template for reproducible defects and the feature-request
template for proposed behavior changes.

## Ask upstream

Use the [Understand Anything repository](https://github.com/Egonex-AI/Understand-Anything)
for UA analysis, graph, dashboard, or upstream installer problems. Use the
relevant agent provider's support channel for agent installation, billing,
authentication, model, or plugin-runtime problems.

## Security and private data

Follow [SECURITY.md](SECURITY.md) for vulnerabilities. Do not post API keys,
tokens, credentials, private graph content, private handoffs, or personal data
in a public issue.
