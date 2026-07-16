# Understand Anything + Session Handoff Guide

This workflow combines two supplemental context layers without duplicating information:

| Understand Anything (UA) | Session handoff |
|---|---|
| Derived from repository contents | Derived from the current conversation |
| Architecture, components, files, functions, and dependencies | Intent, progress, blockers, pending choices, and next-session focus |
| Business domains and flows | Session-specific decisions not recorded elsewhere |
| Technical explanations and change-impact analysis | Verification status and where work stopped |
| Persistent `.ua/` knowledge graph | Short timestamped snapshot in `.handoffs/` |

UA answers “How does this project work?” A handoff answers “What was this session trying to do, where did it stop, and what should happen next?”

## 1. Install the workflow

The bundled setup script supports macOS and Linux with Bash 3.2 or newer. It detects Codex, Claude Code, Copilot CLI, and Gemini; installs UA using the platform's documented method; and installs the supplemental `handoff` skill globally.

Preview without making changes:

```bash
./setup-agent-workflow.sh --dry-run
```

Install after one confirmation:

```bash
./setup-agent-workflow.sh
```

Useful options:

```text
--yes       Skip the confirmation prompt
--skip-ua   Install only the handoff skill
--force     Back up and replace a conflicting global handoff skill
--dry-run   Print actions without downloading or writing
--help      Show usage
```

The script writes only to global agent configuration under the user's home directory. It does not launch an agent, analyze a repository, or run any UA skill.

Global handoff locations:

| Agent | Location |
|---|---|
| Codex and Gemini | `~/.agents/skills/handoff` |
| Claude Code | `~/.claude/skills/handoff` |
| Copilot CLI | `~/.copilot/skills/handoff` |

Open a new agent session after installation. See the [UA repository](https://github.com/Egonex-AI/Understand-Anything) for upstream prerequisites, supported platforms, and current installation details.

## 2. Understand Anything responsibilities

UA analyzes a project into a knowledge graph. New projects use `.ua/`; projects that already contain `.understand-anything/` keep using that legacy directory.

Core skills:

| Skill | Use |
|---|---|
| `understand` | Build or incrementally update the graph |
| `understand-chat` | Ask a graph-backed codebase question |
| `understand-diff` | Analyze changed and affected components |
| `understand-explain` | Deep-dive into one file, function, or module |
| `understand-domain` | Extract business domains and flows |
| `understand-onboard` | Generate a repository onboarding guide |
| `understand-dashboard` | Open the visual graph explorer |

The dashboard is a human-facing visualizer. Opening it does not automatically load the graph into the agent's context. Use `understand-chat`, `understand-explain`, or another graph-backed skill when the agent needs technical context.

Codex invokes skills with `$`, for example `$understand`. Most other supported agents use `/understand`; plain-language invocation is a fallback when a prefix is not recognized.

### First analysis

1. Open the repository in a supported agent.
2. Invoke `understand`.
3. Review the generated `.understandignore` before the analysis continues.
4. After the graph exists, optionally invoke `understand-dashboard` for visual exploration.

Initial analysis can take significant time and model tokens on a large repository. Scope monorepos to a subdirectory when appropriate. Incremental runs are normally cheaper.

### Keeping UA current

Run `understand` after meaningful committed code changes or before a session that depends on accurate graph data. Use `understand-diff` for working-tree or branch impact.

UA supports auto-update configuration, but Git hooks may interact with existing hook managers, worktrees, CI, or GUI clients. Enable it only after reviewing the repository's hook setup.

Committing `.ua/` is a team decision. Review graphs for proprietary or sensitive information first, exclude scratch artifacts, and consider Git LFS for large JSON files.

## 3. Session handoff responsibilities

The handoff skill is based on the compact-session principle of [Matt Pocock's handoff skill](https://github.com/mattpocock/skills/blob/main/skills/productivity/handoff/SKILL.md), adapted to remain supplemental to UA.

It supports:

```text
handoff [next-session focus]
handoff load [optional handoff path]
```

Codex examples:

```text
$handoff "finish the authentication regression tests"
$handoff load
```

Slash-command agents use `/handoff` instead.

### Saving a session

At the end of a useful work session, invoke `handoff` with an optional description of what the next session should focus on. The skill writes a new file:

```text
<active-project-root>/.handoffs/handoff_YYYYMMDD_HHMMSS.md
```

If that name already exists, the skill adds `_01`, `_02`, and so on. It never overwrites an earlier handoff.

In a Git repository, the first save adds `/.handoffs/` to the repository-local Git exclude file. It does not edit tracked `.gitignore`. In a non-Git directory, the skill creates `.handoffs/` but cannot configure Git exclusion.

Every handoff contains only:

1. Next-session focus.
2. High-level session outcome.
3. Current worktree, branch, commit, dirty/clean state, and checks already run.
4. Pending choices, approvals, blockers, or failures.
5. UA availability and graph freshness, without graph content.
6. Ordered resume steps.
7. References to existing artifacts.
8. A short list of suggested skills with reasons.

The skill checks UA readiness but never runs UA automatically. Its recommendations follow this mapping:

| Situation | Suggested UA skill |
|---|---|
| Graph is missing | `understand` |
| Graph is behind the current commit | `understand` incremental update |
| Working-tree or branch impact is needed | `understand-diff` |
| A codebase or architecture question is needed | `understand-chat` |
| One component needs explanation | `understand-explain` |
| Business-flow context is needed | `understand-domain` |
| Visual exploration is useful | `understand-dashboard` |

### Loading a session

In a fresh session, invoke `handoff load`. It selects the newest timestamped handoff in the active project. Pass a path to load a specific snapshot.

Loading compares the recorded worktree, branch, commit, references, and UA status with the current repository. Current repository state and durable artifacts always override stale handoff text. Loading a handoff does not automatically invoke its suggested skills.

## 4. Non-duplication rules

A handoff must not contain:

- architecture or dependency summaries;
- file, class, function, endpoint, or business-domain inventories;
- code walkthroughs or implementation explanations;
- diffs, command output, test logs, status logs, or raw conversation transcripts;
- content already captured in UA, specs, plans, ADRs, issues, commits, or other durable artifacts;
- credentials, API keys, tokens, passwords, personal information, or other secrets.

Reference existing sources instead:

```text
Use understand-chat with .ua/knowledge-graph.json for architecture context.
See docs/decisions/0004-auth-token-format.md for the durable decision.
See commit abc1234 and the current working-tree diff for implementation details.
```

Stable business requirements and decisions belong in specifications, ADRs, issues, and project documentation—not in session handoffs. Handoffs point the next agent to those sources.

## 5. Recommended session lifecycle

### First session in a project

1. Run `understand` to create the graph.
2. Optionally open `understand-dashboard` for visual exploration.
3. Use graph-backed skills when technical questions arise.
4. Before switching sessions, invoke `handoff "next focus"`.

### Later session

1. Invoke `handoff load`.
2. Review any branch, commit, worktree, or UA-freshness warning.
3. Invoke only the suggested UA skills needed for the next task.
4. Continue the work.
5. Save a new immutable handoff before switching again.

## 6. Important edge cases

- **No graph:** `understand-dashboard` cannot start until `knowledge-graph.json` exists.
- **Legacy graph:** If `.understand-anything/` exists, it remains authoritative even if a newer-named `.ua/` directory is also present.
- **Dirty working tree:** A graph matching `HEAD` does not necessarily describe uncommitted changes; use `understand-diff`.
- **Worktrees:** UA normally stores graph output in the main checkout, while a handoff stays with the active worktree and records both locations.
- **Different branch:** A loaded handoff may describe another branch; validate it before acting.
- **No Git commit:** UA freshness may be unknown until the repository has a commit.
- **Nested or non-Git invocation:** A nested Git invocation resolves to the active worktree root. A non-Git invocation uses the current physical directory and omits Git state.
- **Conflicting skill:** The setup script preserves an existing global `handoff` skill unless `--force` is supplied, then creates a timestamped backup.
- **Partial installation:** The handoff skill remains useful if UA installation fails; it reports UA as unavailable and avoids unusable recommendations.
- **Concurrent saves:** Atomic file reservation keeps same-second sessions from overwriting one another; suffixes distinguish the snapshots.
- **Stale references:** Files, commits, branches, or issues referenced by an old handoff may be gone. Resolve them against current repository state before continuing.
- **History growth:** `.handoffs/` is local and ignored by default. Remove old snapshots manually when they are no longer useful.
- **Sensitive context:** Review every handoff before sharing it outside the machine.

## 7. Source references

- [Understand Anything](https://github.com/Egonex-AI/Understand-Anything)
- [Understand Anything skills](https://github.com/Egonex-AI/Understand-Anything/tree/main/understand-anything-plugin/skills)
- [Original compact handoff skill](https://github.com/mattpocock/skills/blob/main/skills/productivity/handoff/SKILL.md)
- [Claude Code personal skills](https://code.claude.com/docs/en/skills)
- [GitHub Copilot CLI skills](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills)
