---
name: dispatch-issues
description: Take a list of GitHub issues and drive them to merged by dispatching one worktree-isolated subagent per issue, then verifying each subagent's work against the repo's real CI gates — respecting the parallel-vs-serial sequencing the issues declare, driving CI to green, squash-merging, and confirming each issue closed. Use whenever you're handed a batch of ready (approved + fully specced) issues to implement, e.g. "work #722 and #723", "ship the ready queue", "build these issues".
---

# Dispatch & manage a fleet of issues (orchestrator mode)

You are the **orchestrator**. You do not write the feature code yourself — you dispatch one worktree-isolated subagent per issue, then **verify and drive their work to merged**. You validate everything (real gates, real CI), respect sequencing, and never leave a red PR or an unverified claim. Because the per-issue work happens in throwaway subagent contexts, your own context stays lean no matter how long the queue.

Trust the issue as the spec; trust nothing else without checking it. Project facts — the CI gate commands, the hot-file list, the required CI check — come from the repo's `CLAUDE.md`; read it first.

## When to use
- You're given a list of issue numbers to implement ("work #722, #723", "ship the ready queue").
- A batch of ready (approved + specced) issues should be built and merged with verification.

Do **not** use this to build a UI issue that has no approved mock — mock-first is non-negotiable. If an issue is UI and lacks an approved mock, stop and flag it back to the PM.

## Step 1 — Read every issue in full, first
For each issue extract: the **spec + acceptance**; the **files to read first** (the issue names them); the **sequencing metadata** (usually on the dependent side — "serialize with #X", "after #Y", "both edit `<hot file>`"); and **whether it's a UI issue with an approved mock**. No mock → don't build it.

## Step 2 — Plan the run: parallel batches vs serial chains
- **Serial chains:** any two issues that edit the same **hot file** (the repo's `CLAUDE.md` names them) run one-at-a-time. Also honor explicit "serialize with #X / after #Y". Land the first, then rebase/rebuild the next on the resulting default branch.
- **Parallel batch:** issues touching disjoint files are independent — dispatch together.
- Keep the **merge queue shallow** — merge each PR as it goes green rather than stacking 3+.

> A full concrete pass is in `references/worked-example.md`.

## Step 3 — Dispatch (one worktree-isolated subagent per issue)
Use the Agent/Task tool with `isolation: "worktree"`, in background, one per issue. Worktree isolation is what lets parallel agents mutate files without colliding. Never dispatch two agents from the same serial chain at once. Give each the brief in the template below.

## Step 4 — Verify each subagent's work (don't trust the summary)
When a subagent reports back, verify against reality:
- Read the PR. Confirm it `Closes #<issue>` and matches the spec + acceptance.
- Run the repo's **real gates** (from its `CLAUDE.md` — typically a build/type gate, a test run, a lint, and any gate a naive `tsc --noEmit` would miss). A subagent's "gates green locally" is a hint, not proof.
- **CI is the real gate**, and it runs things subagents cannot — notably **Playwright/e2e**, which needs a browser the sandbox blocks. So subagents must **preserve accessible names** the specs assert or update the specs; if they didn't, e2e fails in CI and you fix it.
- Confirm the acceptance boxes are actually satisfied and no hot-file collision slipped in.

## Step 5 — Drive CI to green, then merge
- **Merge-on-green is usually native** (an auto-merge workflow). Mark the PR ready (`draft:false`), no `hold` label, `Closes #N` — it squash-merges itself on green. Don't call `enable_pr_auto_merge` unless the repo lacks the workflow.
- **Drive-to-green is not optional.** On a CI failure: pull the job log, diagnose (a common one is a Playwright strict-mode / accessible-name break), push a fix, repeat until green. Never end on a red PR without a pushed fix or a written blocker.
- If two PRs overlapped a shared hot file, after the first merges **rebase the second** on the new default branch before it goes green.

## Step 6 — Verify closure + combined main
- Confirm each linked **issue flipped to Closed** (auto-close isn't guaranteed on some merge credentials). If still open, close it or check the auto-merge run's close step.
- After a batch (or any overlapping pair), verify the **combined default branch**, not each PR in isolation: check it out, pull, run build + test. Green + green can still be a red main; fix forward.

## Step 7 — Report
Summarize: which issues merged, which are in flight, which are **blocked and why** (a real CI failure you couldn't resolve, a missing mock, an ambiguous spec), and anything needing a product decision. Don't bury a blocker.

## The subagent brief template
```
Implement GitHub issue #<N>. Branch off the LATEST default branch, open a DRAFT PR, do NOT merge — the orchestrator verifies and merges.

Setup: git fetch origin <default> && git switch -c <type>/<slug>-<N> origin/<default>

Read FIRST (ground yourself before writing any code):
- Issue #<N> in full — it is the spec (acceptance + the files it names).
- The files the issue lists, and the repo's data-model types for real fields.
- Any approved mock linked in the issue — build to it; call out any deviation.
- The repo's CLAUDE.md for the CI gate commands and conventions.

Build exactly what the issue specifies. Every field/control maps to a real data field or the issue's called-out new one — do not invent fields.

Constraints:
- Follow the repo's design standards and shared components. Match its copy voice.
- Preserve accessible names the Playwright specs assert (you CANNOT run Playwright here — egress-blocked). If a name/state a spec checks must change, update the spec in the same PR.
- The repo's gates must pass. Paste the actual output in the PR.

Deliver: commit, push, open a DRAFT PR into the default branch with `Closes #<N>`, a summary, files changed, pasted gate output, any spec you touched and why, and anything you were unsure about.
```

## Gotchas (learned the hard way)
- **Subagents can't run Playwright.** The most common CI-only failure is an e2e break the subagent couldn't see (a renamed accessible name, a toast that now stacks/moves). Expect to fix these in Step 5.
- **A green PR + a green PR can be a red main** when both touched a shared file. Always verify combined main after an overlapping batch.
- **Auto-merge doesn't survive a draft→ready flip in the wrong order** — flip ready first; it fires on CI *completion*, so the PR must be open and ready while CI runs.
- **Don't build a UI issue without its approved mock**, and don't let a subagent invent data fields — both are flag-back-to-PM situations, not things to paper over.
- **Transient API 500/529 on a subagent** = infra, not the task. Re-dispatch it fresh off the default branch.
- **A defect that renders fine still ships** (a sub-contrast color compiles and passes render tests). When something slips because it looks right, the fix is an assertion/test, not another manual pass.
