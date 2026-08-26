# Worked example — a 3-issue run

A concrete pass through the skill. Issue numbers are illustrative; the shapes are what you'll actually hit.

## The batch
You're handed: **"work #40, #41, #42."**
- **#40** — restyle the shared `Button` component (`src/components/ui.tsx`). Approved mock linked. Touches `ui.tsx`.
- **#41** — reorder confirm buttons in two views (`Settings.tsx`, `Form.tsx`). Touches `Settings.tsx`.
- **#42** — de-dupe a matcher in a service (`match.ts` + its test). Touches one service file.

## Step 1 — read all three first
Each names its files-to-read + acceptance. #40 links an approved mock — good, the UI gate is satisfied. If it hadn't, you'd stop and flag it, not build.

## Step 2 — plan: parallel vs serial
Cross-reference touched files against the repo's hot-file list (from its `CLAUDE.md`):

| Issue | Touches | Hot-file collision? |
|---|---|---|
| #40 | `ui.tsx` | — |
| #41 | `Settings.tsx`, `Form.tsx` | `Settings.tsx` is hot |
| #42 | `match.ts` (+test) | — |

No two touch the *same* file, so all three are **parallel-safe** — dispatch together. (A fourth issue also editing `Settings.tsx` would serialize behind #41.) Also read the repo's **auto-merge trigger events** from its `CLAUDE.md` before dispatching. This example's repo fires on `pull_request: [opened, synchronize, ready_for_review]` — `ready_for_review` re-runs the merge job after a draft is flipped ready, so draft-first is safe and the subagents may open draft PRs. Had the list been `opened` alone, the subagents would push their branches and open nothing, and you'd open each PR ready yourself in Step 4.

One semantic note even without a file collision: #40 restyles every button and #41 reorders buttons — different files, so git won't conflict, but **verify combined main** after both land (green + green can be a red main).

## Step 3 — dispatch three worktree subagents
One per issue, `isolation: "worktree"`, background, each with the Step-3 brief. Worktree isolation lets them mutate files in parallel without stepping on each other.

## Step 4 — verify each, against reality
When #40's subagent reports: read its PR, not its prose. Confirm `Closes #40`, the mock is matched, the gates actually passed (pasted in the PR). Then the part it *can't* self-check: it can't run Playwright, and #40 changes button classes — so if a spec asserts a button's class/height, e2e only fails in CI. Confirm it preserved the accessible names or updated the specs.

## Step 5 — release to merge-on-green
Each subagent opened a **draft** PR (held for you) — correct here because this repo's auto-merge re-fires on `ready_for_review`. For each verified PR, flip it **ready**, no `hold` — the auto-merge workflow squash-merges it on green and closes the issue. You do **not** call `enable_pr_auto_merge`. If #41's CI comes back red on a strict-mode break (two buttons now share an accessible name), that's yours: pull the log, push the fix, let CI re-run.

## Step 6 — verify closure + combined main
After all three merge: confirm each flipped to Closed. Then, because #40 and #41 both changed buttons: check out the default branch, pull, run build + test. Green → done; red → fix forward.

## Step 7 — report
"#40, #41, #42 merged and closed; combined main green. One CI fix on #41 (duplicate accessible name after the reorder). No blockers." If something *had* blocked — a missing mock, an ambiguous spec, a CI failure you couldn't crack — that's the headline, not a footnote.

## The one-line lesson
Three issues, zero file collisions → fully parallel — but the two button-touching PRs still needed a combined-main check, and the one UI issue needed its mock confirmed before any of it started. Sequencing is about *files and gates*, not issue count.
