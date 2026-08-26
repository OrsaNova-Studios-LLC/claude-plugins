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
- **Read the repo's auto-merge trigger events now** — a required line in the repo's `CLAUDE.md` ("Auto-merge trigger event"), which decides whether subagents may open PRs at all (Step 3). If the `CLAUDE.md` doesn't carry it, read the auto-merge workflow's own `on:` block; if there's no workflow, treat it as `none`. Do not guess — guessing wrong is how a PR ends up green and unmerged forever.
  - A `pull_request:` trigger normally declares a **list** of types, e.g. `types: [opened, synchronize, reopened, ready_for_review, labeled, unlabeled]`. Read the whole list; a single type in isolation tells you nothing.
  - The only question that matters: **after a draft PR is flipped ready, does anything re-run the merge job?** `ready_for_review` re-runs it (so does `synchronize` on a later push, or a CI-completion trigger like `check_suite`/`workflow_run`/`status`). If any of those is present, draft-first is safe.
  - Draft-first is unsafe in exactly one case: `opened` is the **only** trigger that can fire the merge, so the one evaluation happens while the PR is still a draft and nothing ever looks again.

> A full concrete pass is in `references/worked-example.md`.

## Step 3 — Dispatch (one worktree-isolated subagent per issue)
Use the Agent/Task tool with `isolation: "worktree"`, in background, one per issue. Worktree isolation is what lets parallel agents mutate files without colliding. Never dispatch two agents from the same serial chain at once. Give each the brief in the template below.

**Pick the PR mode from the trigger events you read in Step 2.** The brief template has two variants — use the matching one:

| What the auto-merge workflow fires on | Mode | Subagent does | Who opens the PR |
| --- | --- | --- | --- |
| Anything that re-evaluates a flipped-ready PR — `ready_for_review`, `synchronize`, or CI completion (`check_suite`/`workflow_run`/`status`) | **draft-first** | pushes the branch, opens a **DRAFT** PR | subagent opens it; you flip it ready in Step 5 |
| `opened` **only** — no other trigger can fire the merge | **push-only** | pushes the branch and **stops — opens no PR at all** | **you** open it, ready (non-draft), in Step 4 |
| `none` (no auto-merge workflow) | **draft-first** | pushes the branch, opens a **DRAFT** PR | subagent opens it; you flip ready and merge manually in Step 5 |

Most auto-merge workflows land in the first row: a `types:` list that includes `ready_for_review` alongside `opened` re-runs the merge job on the draft→ready flip, so draft-first works. **Check the list rather than assuming either way** — seeing `opened` in it does not mean push-only mode, and the absence of a `CLAUDE.md` line does not mean draft-first is safe.

Why push-only exists: an `opened`-only workflow evaluates a PR exactly once, at open. A PR opened as a draft is skipped at that moment and **never re-evaluated** — flipping it ready later fires nothing, so it sits green and unmerged forever. Under that config the PR must be *born* ready, and it must not be born ready before you've verified the work — which is why the subagent stops at the push and you open it yourself after Step 4.

## Step 4 — Verify each subagent's work (don't trust the summary)
When a subagent reports back, verify against reality:
- **If you're in the `pull_request: opened` mode**, there is no PR yet — verify the pushed branch (`git fetch && git log/diff origin/<branch>`), then open the PR **yourself, ready (non-draft), with `Closes #<N>`**, once everything below checks out. Opening it *is* the merge trigger, so open it only after verification, not before.
- Read the PR (or the branch). Confirm it `Closes #<issue>` and matches the spec + acceptance.
- Run the repo's **real gates** (from its `CLAUDE.md` — typically a build/type gate, a test run, a lint, and any gate a naive `tsc --noEmit` would miss). A subagent's "gates green locally" is a hint, not proof.
- **CI is the real gate**, and it runs things subagents cannot — notably **Playwright/e2e**, which needs a browser the sandbox blocks. So subagents must **preserve accessible names** the specs assert or update the specs; if they didn't, e2e fails in CI and you fix it.
- Confirm the acceptance boxes are actually satisfied and no hot-file collision slipped in.

## Step 5 — Drive CI to green, then merge
- **Merge-on-green is usually native** (an auto-merge workflow), and how you arm it depends on the trigger from Step 2:
  - **Fires on `ready_for_review`:** the flip itself re-runs the merge job. Mark the PR ready (`draft:false`), no `hold` label, `Closes #N`, once CI is green (or will complete after the flip).
  - **Fires on CI completion** (`check_suite`/`workflow_run`/`status`) **and not on the flip:** flip it ready *before* CI finishes if you can — a run that completes while the PR is still a draft is a wasted trigger, so if you flip late, push or re-run CI to produce a completion the workflow can act on.
  - **`opened`-only (push-only mode):** you already opened it ready in Step 4 and that was the trigger — nothing to flip. If it went green and did not merge, the workflow's one shot was missed; don't wait it out — merge it yourself (or `enable_pr_auto_merge`) and say so in the report.
  - Don't call `enable_pr_auto_merge` unless the repo lacks the workflow or its one shot was missed.
- **Drive-to-green is not optional.** On a CI failure: pull the job log, diagnose (a common one is a Playwright strict-mode / accessible-name break), push a fix, repeat until green. Never end on a red PR without a pushed fix or a written blocker.
- If two PRs overlapped a shared hot file, after the first merges **rebase the second** on the new default branch before it goes green.

## Step 6 — Verify closure + combined main
- Confirm each linked **issue flipped to Closed** (auto-close isn't guaranteed on some merge credentials). If still open, close it or check the auto-merge run's close step.
- After a batch (or any overlapping pair), verify the **combined default branch**, not each PR in isolation: check it out, pull, run build + test. Green + green can still be a red main; fix forward.

## Step 7 — Report
Summarize: which issues merged, which are in flight, which are **blocked and why** (a real CI failure you couldn't resolve, a missing mock, an ambiguous spec), and anything needing a product decision. Don't bury a blocker.

## The subagent brief template

Use the first line that matches the PR mode you picked in Step 3; the rest of the brief is identical either way.

**Draft-first** (auto-merge fires on CI completion / `ready_for_review` / no workflow):
```
Implement GitHub issue #<N>. Branch off the LATEST default branch, open a DRAFT PR, do NOT merge — the orchestrator verifies, flips it ready, and merges.
```

**Push-only** (auto-merge fires on `opened` only — a draft PR would never merge):
```
Implement GitHub issue #<N>. Branch off the LATEST default branch, push the branch, and do NOT open a PR at all — the orchestrator verifies the branch and opens the ready PR itself. Report the branch name and everything the Deliver section below asks for, as your reply instead of as a PR body.
```

Then, in both cases:
```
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
- The repo's gates must pass. Paste the actual output (in the PR body, or in your report if you're opening no PR).

Deliver: commit and push. Then — draft-first mode: open a DRAFT PR into the default branch with `Closes #<N>`; push-only mode: open nothing and report instead. Either way include a summary, files changed, pasted gate output, any spec you touched and why, and anything you were unsure about.
```

## Gotchas (learned the hard way)
- **Subagents can't run Playwright.** The most common CI-only failure is an e2e break the subagent couldn't see (a renamed accessible name, a toast that now stacks/moves). Expect to fix these in Step 5.
- **A green PR + a green PR can be a red main** when both touched a shared file. Always verify combined main after an overlapping batch.
- **Draft-first is only safe when something re-evaluates the PR after the ready-flip.** `ready_for_review`, `synchronize`, or a CI-completion trigger all do, and most auto-merge workflows include one — but a workflow that fires on `opened` *alone* evaluates the PR once, at open, skips it because it's a draft, and never looks again: it goes green and sits there forever, and flipping it ready fires nothing. Read the workflow's whole `types:` list before assuming either way. That's what Step 2 reads and Step 3 turns into a mode: re-evaluating trigger → draft-first; `opened`-only → the subagent opens no PR and you open it ready yourself after verifying.
- **Don't build a UI issue without its approved mock**, and don't let a subagent invent data fields — both are flag-back-to-PM situations, not things to paper over.
- **Transient API 500/529 on a subagent** = infra, not the task. Re-dispatch it fresh off the default branch.
- **A defect that renders fine still ships** (a sub-contrast color compiles and passes render tests). When something slips because it looks right, the fix is an assertion/test, not another manual pass.
