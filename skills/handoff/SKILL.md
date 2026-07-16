---
name: handoff
description: Save or load a compact, high-level session handoff for another coding-agent session. Use only when the user explicitly asks to create a handoff, switch sessions, preserve current progress, or load a prior handoff. Keep repository knowledge in Understand Anything and durable artifacts; capture only session intent, progress, working state, blockers, next steps, references, and suggested skills.
---

# Session handoff

Support two operations:

- `handoff [next-session focus]` saves a new handoff. Treat all arguments other than a leading `load` as the next session's focus.
- `handoff load [optional path]` loads the named handoff, or the newest handoff for the current project when no path is supplied.

Never run an Understand Anything (UA) skill automatically. UA analysis can be expensive and can update project artifacts.

Use the bundled `scripts/handoff-context.sh` helper for project resolution, local exclusion, collision-safe file reservation, Git state, UA readiness, and newest-file selection. Resolve it relative to this `SKILL.md`. If the environment cannot execute bundled scripts, follow the equivalent rules below manually.

## Resolve the project

Use the active Git worktree root from `git rev-parse --show-toplevel`. If the current directory is not in a Git repository, use its physical path and state that Git metadata and local Git exclusion are unavailable.

Keep the handoff in the active worktree even when UA redirects its graph to the main checkout. Resolve a worktree's main checkout only when looking for UA data: compare `git rev-parse --git-dir` and `git rev-parse --git-common-dir`; when their resolved paths differ, the parent of the common directory is the main checkout.

## Save

1. Run `scripts/handoff-context.sh prepare <current-directory>`. It creates `<project-root>/.handoffs/`, configures local Git exclusion, reserves a collision-safe timestamped file, and returns tab-separated state. Write only to its `handoff_file` value. If writing fails, remove the still-empty reservation.
2. The helper adds the exact line `/.handoffs/` to the local Git exclude only when needed. Do not modify tracked `.gitignore`.
3. The reserved name is `handoff_YYYYMMDD_HHMMSS.md`, with `_01`, `_02`, and so on for collisions. Never overwrite or edit an earlier non-empty handoff.
4. Gather only lightweight state:
   - active worktree path, branch, and `HEAD` when available;
   - whether the working tree is clean or dirty and a count of changed entries, without copying a diff or status log;
   - checks already run and their high-level results from the conversation; do not rerun them merely for the handoff;
   - unresolved user choices, approvals, failures, and blockers from the conversation.
5. Determine UA readiness without invoking UA:
   - Prefer an existing `.understand-anything/` directory, otherwise `.ua/`.
   - Check the active project first; for a worktree, also check the main checkout where UA normally stores its graph.
   - Report whether UA appears installed, whether `knowledge-graph.json` exists, its location, and the graph's recorded commit from `meta.json` or `project.gitCommitHash` when available.
   - Compare that commit with `HEAD`: report `current`, `stale`, or `freshness unknown`. If the graph matches `HEAD` but the working tree is dirty, say it does not cover all working-tree changes.
6. Write a compact document, normally under 800 words, using exactly these sections:

```markdown
# Session Handoff

## Next-session focus

## Session outcome

## Current working state

## Pending items

## UA readiness

## Resume steps

## References

## Suggested skills
```

Use three to seven high-level outcome bullets. Keep resume steps ordered and immediately actionable. In References, point to existing files, URLs, issues, specs, plans, ADRs, commits, and diffs instead of summarizing them.

Recommend only skills that the next session is likely to need, with a one-line reason:

- Missing graph: `understand`.
- Graph behind the current commit: `understand` for an incremental update.
- Working-tree or branch impact: `understand-diff`.
- Architectural or codebase question: `understand-chat`.
- One component needs a deep explanation: `understand-explain`.
- Business-flow context: `understand-domain`.
- Human visual exploration: `understand-dashboard`; never describe it as loading agent context.

If UA is unavailable, say so and omit unusable UA recommendations. Suggest setup only when it would materially help the next session.

Before writing, redact API keys, credentials, tokens, passwords, personal information, and other secrets. After writing, report the absolute handoff path and provide a starter sentence for the next session: `Read <path>, validate it against the current repository state, and continue with its next-session focus.`

## Load

If a path is supplied, resolve and read that file. Otherwise, run `scripts/handoff-context.sh latest <current-directory>` to select the newest non-empty handoff. If none exists, report that and stop without creating one. Run `scripts/handoff-context.sh status <current-directory>` to obtain current comparison state without writing anything.

Treat the handoff as a staleable snapshot, not as authority. Compare its worktree, branch, commit, referenced paths, and UA readiness with current state. Report material mismatches, then give a concise resume briefing containing the focus, pending items, next step, and relevant suggested skills. Do not invoke the suggested skills unless the user also requested that work.

## Non-duplication boundary

Do not put any of the following into a handoff:

- architecture or dependency summaries;
- inventories of files, classes, functions, endpoints, or business domains;
- code walkthroughs or implementation explanations;
- raw conversation text, diffs, command output, test logs, or status logs;
- content already recorded in UA, specs, plans, ADRs, issues, commits, or other durable artifacts.

Reference those sources instead. Repository state and durable artifacts override conflicting handoff text.
