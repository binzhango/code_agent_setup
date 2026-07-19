# Agent Context Workflow

[![CI](https://github.com/binzhango/code_agent_setup/actions/workflows/ci.yml/badge.svg)](https://github.com/binzhango/code_agent_setup/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A portable setup for combining repository knowledge from
[Understand Anything](https://github.com/Egonex-AI/Understand-Anything) with
concise, conversation-derived session handoffs.

The workflow supports Codex, Claude Code, GitHub Copilot CLI, and Gemini CLI.
It installs a shared `handoff` skill while keeping repository analysis and
session continuity as separate, supplemental concerns.

> [!IMPORTANT]
> Understand Anything is an independent upstream project. This repository
> installs it through its documented methods but does not bundle or maintain it.

## Why two context layers?

| Understand Anything | Session handoff |
| --- | --- |
| Derived from repository contents | Derived from the current conversation |
| Explains architecture, components, dependencies, and business flows | Captures intent, progress, blockers, choices, and next-session focus |
| Stored in `.ua/` or legacy `.understand-anything/` | Stored as local snapshots in `.handoffs/` |
| Updated when repository knowledge changes | Written when a session is paused or transferred |

UA answers, “How does this project work?” A handoff answers, “Where did this
session stop, and what should happen next?”

## Quick start

### Prerequisites

- macOS or Linux
- Bash 3.2 or newer
- Git for the standard installation; not required when installing UA from an
  unzipped local folder
- At least one supported agent CLI on `PATH`: `codex`, `claude`, `copilot`, or
  `gemini`
- `curl` for the standard UA installation; not required with `--ua-local`

### Install

```bash
git clone https://github.com/binzhango/code_agent_setup.git
cd code_agent_setup
./setup-agent-workflow.sh --dry-run
./setup-agent-workflow.sh --yes
```

Restart the installed agent before invoking the new skills.

### Install Understand Anything from a downloaded ZIP

If Git access is unavailable, download Understand Anything as a ZIP, unzip it,
and pass the extracted repository directory to the setup script:

```bash
./setup-agent-workflow.sh --dry-run --ua-local /path/to/Understand-Anything-main
./setup-agent-workflow.sh --yes --ua-local /path/to/Understand-Anything-main
```

The path must be the directory that contains `understand-anything-plugin`.
Keep that directory in place after installation because Codex, Gemini, and
Copilot CLI load the UA skills through symlinks to it. This avoids Copilot's
plugin marketplace and does not clone or download UA.

The setup script:

- detects supported agent CLIs;
- installs UA using each provider's documented method;
- installs the portable handoff skill in the appropriate global directory;
- preserves an existing, different handoff skill unless `--force` is used;
- never launches an agent or runs UA analysis.

Use `--skip-ua` to install only the handoff skill. Use `--force` if an existing
handoff skill or UA path should be backed up and replaced. Run
`./setup-agent-workflow.sh --help` for every option.

## Daily workflow

### Add a feature in the first project session

1. Open the agent at the repository root and inspect the branch, working tree,
   project instructions, and documented test commands.
2. Invoke `understand` to create the repository graph. Review the generated
   `.understandignore` before allowing analysis to continue.
3. Explicitly invoke `understand-chat` or `understand-explain`; the graph is not
   automatically loaded into normal agent context. Use the result to narrow the
   feature's initial files, integration points, and tests, then verify those
   findings against current source. Do not edit files yet.
4. Ask the agent for a plan that maps the acceptance criteria to code,
   verification, risks, and open decisions.
5. Review and revise the plan against the graph and source, then explicitly
   approve the final version.
6. Ask the agent to implement only the approved plan and to stop before any
   material deviation.
7. Run focused tests, the relevant wider suite, static checks, and build checks.
   Review the final diff against the approved plan.
8. Use `understand-diff` for change-impact analysis. After committing, rerun
   `understand` when the saved graph should reflect the new commit.
9. End with `handoff "next-session focus"`. Handoff reports graph freshness but
   never runs `understand` or updates the graph automatically.

### Later session

1. Invoke `handoff load`.
2. Review branch, commit, worktree, reference, and UA-freshness warnings.
3. Invoke only the suggested UA skill needed for the next task.
4. Save a new handoff before switching sessions again.

See the [UA and handoff guide](UA_AND_HANDOFF_GUIDE.md) for detailed prompts,
token-efficient graph usage, the plan-approval boundary, testing guidance, and
a copy-and-paste workflow.

Codex uses `$handoff` and `$understand`. Most slash-command agents use
`/handoff` and `/understand`. Plain-language invocation remains a fallback.

## Installation locations

| Agent | Handoff location | UA installation method |
| --- | --- | --- |
| Codex | `~/.agents/skills/handoff` | Upstream installer with `codex` |
| Gemini CLI | `~/.agents/skills/handoff` | Upstream installer with `gemini` |
| Claude Code | `~/.claude/skills/handoff` | Native plugin marketplace |
| Copilot CLI | `~/.copilot/skills/handoff` | Native plugin installation |

Codex and Gemini share the portable Agent Skills directory. Claude receives
provider-specific frontmatter that disables model invocation. Codex receives
`agents/openai.yaml` with implicit invocation disabled.

## Safety properties

- Handoffs never run UA automatically.
- Same-second and concurrent saves reserve unique filenames.
- Existing handoffs are never overwritten.
- The first Git-backed save adds `/.handoffs/` to the repository-local exclude
  file, not tracked `.gitignore`.
- Handoffs reference durable artifacts instead of copying architecture,
  implementation details, diffs, logs, or UA graph content.
- The skill instructs agents to redact credentials, tokens, passwords, and
  personal information.

## Documentation

| Document | Purpose |
| --- | --- |
| [UA and handoff guide](UA_AND_HANDOFF_GUIDE.md) | Graph-assisted feature planning, approval, implementation, testing, and handoff |
| [Contributing guide](CONTRIBUTING.md) | Development workflow, tests, and pull-request expectations |
| [Security policy](SECURITY.md) | Private vulnerability reporting and sensitive-data guidance |
| [Support guide](SUPPORT.md) | Where to ask for project or upstream help |
| [Changelog](CHANGELOG.md) | User-visible changes |

## Repository layout

```text
.
├── setup-agent-workflow.sh        Cross-agent installer
├── skills/handoff/                Portable handoff skill
│   ├── SKILL.md                   Agent instructions
│   ├── agents/openai.yaml         Codex invocation policy
│   └── scripts/handoff-context.sh State and path helper
├── tests/                          Isolated shell and Git fixtures
└── UA_AND_HANDOFF_GUIDE.md        Detailed operating guide
```

## Development

Run the complete local suite:

```bash
./tests/run.sh
```

The tests use disposable homes and repositories; they do not install global
skills or run UA analysis. ShellCheck and markdownlint are also run in CI.

See [CONTRIBUTING.md](CONTRIBUTING.md) before submitting a change.

## License

Released under the [MIT License](LICENSE).

## Acknowledgements

- [Understand Anything](https://github.com/Egonex-AI/Understand-Anything) for
  repository analysis and graph-backed skills.
- [Matt Pocock's original handoff skill](https://github.com/mattpocock/skills/blob/main/skills/productivity/handoff/SKILL.md)
  for the compact session-handoff contract that inspired this adaptation.
