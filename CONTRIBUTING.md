# Contributing

Thank you for improving Agent Context Workflow. Contributions should preserve
the central boundary: Understand Anything owns repository-derived knowledge,
while handoffs own concise, conversation-derived session state.

## Before you begin

Read the following documents:

- [README.md](README.md) for the project overview;
- [UA_AND_HANDOFF_GUIDE.md](UA_AND_HANDOFF_GUIDE.md) for behavior and edge
  cases;
- [SECURITY.md](SECURITY.md) before reporting a vulnerability.

For support questions, follow [SUPPORT.md](SUPPORT.md) instead of opening an
implementation pull request.

## Development requirements

- macOS or Linux
- Bash 3.2 or newer
- Git
- Optional: [ShellCheck](https://www.shellcheck.net/) for shell analysis
- Optional: [markdownlint-cli2](https://github.com/DavidAnson/markdownlint-cli2)
  for Markdown style checks

The runtime and test suite do not require a package installation step.

## Make a change

1. Fork or clone the repository.
2. Create a focused branch from the default branch.
3. Make the smallest change that fully addresses the issue.
4. Update documentation and tests together with behavior changes.
5. Run the complete test suite.
6. Open a pull request using the repository template.

## Test locally

```bash
./tests/run.sh
```

To preview installation without writing files or contacting an installer:

```bash
./setup-agent-workflow.sh --dry-run
```

If ShellCheck is installed, the test runner uses it automatically. To run
Markdown linting locally:

```bash
npx --yes markdownlint-cli2
```

## Shell guidelines

- Preserve Bash 3.2 compatibility.
- Quote paths and test paths containing spaces.
- Keep installer actions idempotent where possible.
- Continue installing the handoff skill when an unrelated UA installation
  fails.
- Never launch an agent or run UA analysis from the setup script.
- Use disposable `HOME`, repositories, and command mocks in tests.
- Add a regression fixture for every corrected edge case.

## Handoff contract guidelines

- Do not copy architecture, dependency, code, domain, diff, or log content into
  a handoff.
- Reference durable specs, plans, ADRs, issues, commits, diffs, and UA instead.
- Keep the eight documented handoff sections stable.
- Do not make UA invocation automatic.
- Preserve explicit-invocation metadata for each provider.
- Treat repository state as more authoritative than an older handoff.

## Documentation guidelines

- Use GitHub-Flavored Markdown.
- Prefer descriptive headings and relative links for repository files.
- Keep README content high-level and move operational detail to the guide.
- Avoid copying upstream documentation; link to the authoritative source.
- Never include real credentials, tokens, personal data, or private paths in
  examples and fixtures.

## Pull-request checklist

- [ ] The change is focused and documented.
- [ ] `./tests/run.sh` passes.
- [ ] New behavior has a fixture or a clear reason why one is unnecessary.
- [ ] Provider-specific metadata remains valid.
- [ ] No installation, analysis, or network side effect occurs during tests.
- [ ] The changelog is updated for user-visible behavior.

By contributing, you agree that your contribution may be distributed under
the repository's [MIT License](LICENSE).
