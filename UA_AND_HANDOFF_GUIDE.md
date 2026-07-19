# Feature Workflow with Understand Anything and Session Handoff

[Back to README](README.md)

This guide starts after the workflow has been installed. It shows how to open a
repository, build its Understand Anything (UA) graph, plan and approve a
feature, implement and test it, and transfer the work to another session.

Three tools have separate responsibilities:

| Tool | Responsibility |
| --- | --- |
| UA graph-backed skills | Find relevant architecture, dependencies, and code paths |
| Coding agent | Verify source, plan, implement, and test the feature |
| Handoff skill | Preserve session progress and report UA freshness |

UA does not implement the feature, and neither the coding agent nor the
handoff skill automatically loads or updates the graph.

## Command style

Codex normally invokes skills with `$`; most other supported agents use `/`.
For example, use `$understand` in Codex or `/understand` in a slash-command
agent. If the prefix is not recognized, ask in plain language, such as
“Use the understand skill to analyze this repository.”

The examples below use the Codex form. Replace `$` with `/` when needed.

## Workflow at a glance

1. Open the agent at the repository root and inspect the starting state.
2. Create the UA graph if it is missing, or confirm that the existing graph is
   suitable for the task.
3. Use a focused graph-backed query to narrow the feature scope.
4. Ask for a plan without permitting code changes.
5. Review and revise the plan until its scope and acceptance criteria are clear.
6. Explicitly approve the final plan.
7. Ask the agent to implement only the approved plan.
8. Run focused and broader verification.
9. Review the resulting diff and update UA when appropriate.
10. Save a `$handoff` before moving to another session.

## 1. Initialize the repository session

Open a terminal at the project root:

```bash
cd /path/to/project
git status --short --branch
```

If this is a new local project that is not already a Git repository, initialize
it before starting feature work:

```bash
git init
```

Then configure the project's ignore rules, review the files to be tracked, and
create the initial commit through the project's normal process. Do not include
credentials or generated artifacts. For an existing project, do not
reinitialize Git.

Launch the coding agent from the repository root. Before asking it to change
anything, establish these facts:

- the current branch and commit;
- whether the working tree already contains changes;
- the project's documented build and test commands;
- any repository instructions such as `AGENTS.md` or contribution guidelines.

Existing changes belong to the current user or another task. Tell the agent to
preserve them unless they are explicitly part of the feature.

## 2. Prepare and use the UA graph

UA stores the graph in `.ua/knowledge-graph.json`, or in
`.understand-anything/knowledge-graph.json` for a project already using the
legacy directory. The graph describes repository architecture and
relationships; it does not contain the current conversation's intent or
decisions.

### Decide whether to build or update

| Graph state | Action |
| --- | --- |
| Missing | Run `$understand` |
| Current for the relevant commit | Reuse it; do not rebuild |
| Behind committed changes needed for the task | Run `$understand` for an incremental update |
| Current for `HEAD`, but the working tree is dirty | Use the graph as a baseline and verify changed source; use `$understand-diff` for impact analysis |
| Suspected to be incomplete or incorrect | Consider `$understand --review`; use `$understand --full` only when a deliberate rebuild is justified |

If a graph exists but its freshness is unclear, invoke `$understand`. UA checks
the graph's recorded commit before deciding whether to update it. When it
reports that the graph is already current, choose “do nothing” unless a full
rebuild or review has a specific purpose.

On the first run, UA creates `.ua/.understandignore` or uses the corresponding
file in the legacy directory. Review its exclusions and confirm that analysis
may continue. Keep relevant source, configuration, and tests; exclude vendored
dependencies, generated output, caches, large fixtures, and unrelated
artifacts.

For a large monorepo, scope the initial graph when cross-package relationships
are not needed:

```text
$understand packages/payments
```

The first graph build consumes time and model tokens. It is usually worthwhile
for an unfamiliar or non-trivial codebase that will support several tasks. For
a known one-file change, reading that file directly may be cheaper.

### Use the graph to narrow feature discovery

The coding agent does not automatically consume the graph just because the
file exists. Explicitly invoke a graph-backed skill:

| Need | Skill |
| --- | --- |
| Find a cross-component flow or dependency path | `$understand-chat` |
| Explain one known file, function, or module | `$understand-explain` |
| Explore a business domain or workflow | `$understand-domain` |
| Analyze a working-tree or branch change | `$understand-diff` |
| Browse the graph visually | `$understand-dashboard` |

For feature discovery, ask one narrow question that returns a small file set:

```text
Use $understand-chat with the existing graph. For <feature> only, identify the
entry point, main data flow, dependencies, configuration, and existing tests.
Return at most 10 relevant files with one-line roles and their relationships.
State uncertainties. Do not summarize the rest of the repository, scan the
whole repository, or edit files.
```

Use that result as the starting scope for planning:

```text
Use the UA findings above as the initial scope. Inspect the identified files
and their direct dependencies, then create the implementation plan. Avoid a
repository-wide search. Use targeted source searches only to verify symbols,
callers, tests, configuration, and UA uncertainties.
```

The development flow is:

```text
UA graph -> focused graph query -> relevant file set
         -> targeted source verification -> plan -> implementation
```

UA narrows discovery; current source remains authoritative. The graph can be
stale, omit a dynamic relationship, or summarize away an implementation
detail. Expand the search only when targeted verification shows that the UA
scope is incomplete, and explain why the wider search is needed.

The dashboard is a human-facing visualizer. Opening it does not load graph
context into the coding agent.

### Token-saving rules

- Build once and reuse the graph across tasks and sessions.
- Prefer one compact, feature-specific query over repeated architecture
  summaries.
- Use the smallest suitable skill: `understand-explain` for one component and
  `understand-chat` for relationships across components.
- Request file names, relationships, and uncertainties instead of long
  background explanations.
- Verify only the returned scope and its direct dependencies at first.
- Use `$understand-diff` for active changes instead of rebuilding the graph.
- Run incremental `$understand` after meaningful commits when future work needs
  the new structure.
- Reserve `--full` and `--review` for a specific graph-quality reason.
- Store session progress in a handoff rather than repeating graph or
  architecture content in every conversation.

### Optional repository policy

To make graph-first discovery consistent across sessions, add a policy like
this to the target project's `AGENTS.md`:

```markdown
## Repository discovery

- If `.ua/knowledge-graph.json` or
  `.understand-anything/knowledge-graph.json` exists, invoke
  `understand-chat` to identify feature-relevant components before broad
  repository discovery.
- Use the graph result as the initial file scope and verify it against current
  source before editing.
- Prefer targeted searches for symbols, callers, tests, and configuration.
- Expand to a repository-wide search only when the graph is missing, stale for
  the task, or insufficient; explain why before expanding scope.
```

This policy does not invoke UA by itself. The relevant UA skill must still be
installed and explicitly used.

## 3. Define the feature

Give the agent a small feature brief containing:

- the user-visible outcome;
- acceptance criteria;
- explicit non-goals;
- compatibility, security, performance, or migration constraints;
- examples of expected behavior and important error cases.

Example:

```text
I need account deactivation. An authenticated user can deactivate their own
account after confirming the action. Active sessions must be revoked. Do not
add permanent deletion or administrator controls. Existing login behavior for
active users must remain unchanged.
```

If a requirement is still ambiguous, resolve it before approval. A technically
sound plan cannot compensate for an unclear product decision.

## 4. Ask for a plan only

Separate planning from implementation with an explicit no-edit instruction:

```text
Plan this feature only; do not edit files or run destructive commands. Use the
UA findings as the initial scope and verify them against current source.
Produce an ordered implementation plan that names the components likely to
change, data or API contract changes, tests to add or update, documentation
changes, risks, assumptions, and open decisions. Map every acceptance criterion
to a plan step.
```

A useful plan should be specific enough that another agent could implement it,
but should not prescribe details that conflict with the actual code. Prefer
component responsibilities and observable behavior over speculative line-level
edits.

For longer work, save the accepted plan in an issue, specification, or
repository document. This gives later sessions a durable reference. Do not put
the entire plan into a handoff.

## 5. Review and revise the plan

Do not approve the first plan automatically. Check that it:

- satisfies every acceptance criterion;
- identifies the correct integration points using repository evidence;
- includes failure, authorization, validation, and rollback behavior;
- preserves backward compatibility or explains intentional breakage;
- includes focused tests and the relevant wider test suite;
- avoids unrelated refactors and duplicate abstractions;
- names unresolved decisions instead of silently guessing.

Ask the agent to critique its plan against the graph and current code:

```text
Review this plan before implementation. Verify its assumptions against the UA
graph and source. Look for missing callers, tests, configuration, migrations,
security concerns, and simpler alternatives. Return a revised plan and a short
list of decisions that still require my approval. Do not edit files.
```

Repeat the review until the plan has no material unanswered question. If the
scope changes, revise the acceptance criteria and plan together.

## 6. Accept the plan explicitly

Approval is the boundary between analysis and code changes. Use unambiguous
language:

```text
I approve the latest plan as written. Treat it as the implementation scope.
You may now edit the repository and run the non-destructive build and test
commands required by that plan. Stop and ask before any material deviation,
new dependency, migration strategy change, or destructive action.
```

Approval applies to the latest plan only. Comments such as “looks reasonable”
or “continue investigating” should not be treated as authorization to edit.

## 7. Implement the approved feature

Start implementation with a prompt that carries the approval and verification
requirements forward:

```text
Implement the approved plan. First recheck the branch and working tree, then
make the smallest coherent changes that satisfy the acceptance criteria.
Preserve unrelated user changes, follow repository instructions and existing
patterns, add or update tests and documentation, and report any required
deviation before taking it. Run focused checks as you work.
```

The agent should keep the work reviewable. A good implementation sequence is:

1. Reconfirm repository state and applicable instructions.
2. Add or adjust tests that express the expected behavior.
3. Implement the smallest complete behavior slice.
4. Run the closest relevant checks and fix failures.
5. Repeat for the remaining approved steps.
6. Inspect the final diff for unintended or generated changes.

If the discovered code contradicts the approved plan, pause and amend the plan
instead of quietly expanding the implementation.

## 8. Test and review the result

Ask the agent to verify in layers, using commands documented by the project:

1. Tests closest to the changed component.
2. The relevant package or service test suite.
3. Type checking, linting, formatting, or static analysis.
4. Build or packaging checks.
5. Broader integration or end-to-end tests when the change affects boundaries.

Then request a completion review:

```text
Review the implementation against every acceptance criterion and the approved
plan. Inspect the diff for regressions, security issues, missing tests,
unintended scope, and documentation drift. Run the relevant verification and
report: changed behavior, files or components affected, checks run with
results, remaining risks, and anything not completed.
```

Do not accept “tests pass” without the command names and high-level results.
Record tests that could not run and why. Manual validation should identify the
scenario exercised and its observed result.

Use `$understand-diff` to examine the impact of uncommitted or branch changes.
The saved graph describes its recorded commit, so a graph matching `HEAD` does
not cover dirty working-tree changes. After the feature is committed, invoke
`$understand` again when the graph should be incrementally updated to the new
commit.

## 9. Handoff the session

The handoff skill never invokes `$understand` and never updates the UA graph.
It only checks whether a graph exists, compares its recorded commit with the
current repository state, records the freshness result, and recommends a UA
skill when appropriate. This separation keeps handoffs lightweight and avoids
unexpected analysis cost or changes to `.ua/` artifacts.

The recommended end-of-feature order is:

1. Run and review the relevant tests and other verification.
2. Commit the completed feature when it is ready.
3. Invoke `$understand` to incrementally update the graph to the new commit.
4. If the project tracks UA artifacts, follow its documented review and commit
   policy.
5. Invoke `$handoff "<next-session focus>"`.

> [!NOTE]
> An artifact-only commit made after UA analysis can cause a commit-based
> freshness check to appear behind `HEAD` even when source code has not changed.

It is also safe to create the handoff before updating UA. In that case, the
handoff should report that the graph is stale and recommend an incremental
`$understand` run for the next session. It will not perform that update itself.

Before switching agents, machines, or conversations, save a handoff:

```text
$handoff "review and merge the account deactivation feature"
```

The handoff records the session outcome, current Git state, pending items,
verification status, UA freshness, references, and ordered resume steps. It
does not duplicate the architecture graph, plan, diff, or test logs; it points
to durable artifacts instead.

In the next session, open the same repository and run:

```text
$handoff load
```

Review warnings about the worktree, branch, commit, references, or graph
freshness before continuing. The current repository state always overrides an
older handoff snapshot.

## Copy-and-paste workflow

The following compact sequence is suitable for a basic feature:

```text
If the UA graph is missing or behind relevant committed changes, run:
$understand

Use $understand-chat with the existing graph. For <feature> only, return at
most 10 relevant files, their roles and relationships, existing tests, and
uncertainties. Do not scan the whole repository or edit files.

Plan <feature> only. Include acceptance-criterion mapping, affected components,
tests, risks, assumptions, and open decisions. Use the UA result as the initial
scope and verify it with targeted source inspection. Do not edit files.

Review and revise the plan against the UA graph and source. Do not edit files.

I approve the latest plan as written. Implement it, preserve unrelated changes,
run the relevant checks, and stop before any material deviation.

Review the diff against the approved plan and acceptance criteria. Run focused
and broader verification and report exact commands, results, and remaining
risks.

# After the feature is tested and committed, update the graph when needed:
$understand

$handoff "<next-session focus>"
```

## Common mistakes

- Building the graph and assuming the agent automatically consults it later.
- Asking for implementation before the feature and acceptance criteria are
  clear.
- Combining “plan and implement” when an approval gate is required.
- Approving a plan with unresolved migrations, permissions, or API contracts.
- Letting implementation expand beyond the approved scope without reapproval.
- Updating UA before committing and assuming it covers working-tree changes.
- Assuming `$handoff` automatically invokes `$understand` or refreshes the UA
  graph.
- Treating the dashboard as agent context rather than a human-facing explorer.
- Copying architecture, diffs, or long plans into a handoff instead of linking
  durable sources.
