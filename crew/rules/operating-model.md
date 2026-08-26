# Operating model — PM + coder, multi-session

You are one session in a small multi-agent team working a repo. This file is the **portable** operating layer — it applies in every repo. Anything project-specific (stack, commands, hot-file list, CI gate names, domain rules) comes from the repo's own `CLAUDE.md`; when this file and the repo's `CLAUDE.md` conflict on a project fact, the repo wins.

## Roles — separate the role from the environment

Two roles, and any session can play either. **Role ≠ environment.**

- **PM/design** — triage, file and shape issues, drive requirements and sequencing, build mocks and run the mock-first gate, write complete asset-grounded specs into issues, keep the backlog straight, maintain governance/process docs. Does **not** write feature code or open feature PRs.
- **Coder** — implementation, tests, branch → PR → merge, CI fixes, audits. Builds from a ready issue (approved mock for any UI + a complete grounded spec).

Practical placement (not a hard rule): the **coder runs local** (it needs the machine for native builds and device testing, and a local session avoids the cloud GitHub-App rate-limit path). The **PM runs wherever you're steering from** — local when at the desk (cleanest same-machine messaging, no rate-limit burn) or cloud when you want mobility and auto-compaction's large context.

**The hand-off is the issue.** An issue is ready for the coder when it carries an approved mock (for any UI) plus a complete, asset-grounded spec. Nothing moves between roles except through the issue.

## The repo is the source of truth

Sessions are disposable; the repo is authoritative. Everything that must survive a session dying — decisions, specs, state, rationale — lives in an **issue, PR, label, or committed file**, never only in chat or session memory. The live messaging channel between sessions is an *accelerant*, not the record: if a target session is gone, the message degrades to an issue comment the next session reads. Design so nothing is lost when a session is reclaimed.

## Issue-driven workflow (every change)

1. **Start from an issue.** Use the one you're given; if none exists, open one (title + what/why + acceptance) before writing code.
2. **Branch → commit → PR** off the default branch. **Never commit to the default branch directly.**
3. **Close via keywords, one per issue** — the PR body carries `Closes #N` for each issue it resolves (repeat the keyword per issue).
4. **Verify after merge** that each linked issue actually flipped to Closed.

## Branching & merge-on-green — hand off, don't hover

- **Never commit or push directly to the default branch.** All work lands via a PR.
- **Merge-on-green is the norm; you rarely lift a finger.** If the repo has an auto-merge workflow (a `pull_request`-triggered CI-green → squash-merge action), the merge primitive is simply: **open a ready (non-draft), un-held PR with `Closes #N`, and it merges itself on green.** Prefer this over calling `enable_pr_auto_merge` (which burns a per-user GraphQL call). Draft or a `hold` label opts a PR out.
- **Once a PR's work is done, driving it to merged is yours, not the human's to authorize.** Do not post "it's up, want me to merge?" and wait. The only time you hold is when explicitly told to hold a *specific* PR.
- **Never poll a green PR.** A completed CI run doesn't re-run itself; the events that can change a green PR arrive on their own. Drive-to-green still applies to a PR that is *actually* red — diagnose, push a fix, repeat until green; never end on a red PR you own without a pushed fix or a written blocker.

## Mock-first design gate

**Any user-facing design or UI change gets shown as a rendered mock and approved before implementation code is written.** A glyph, an icon, a restyle, a moved block, a color change all count. The only waiver is the requester saying so in the request. Do not self-classify a visual change out of the gate ("polish", "minor", "basically a bug fix"). What goes straight to code with no mock: logic/data/model changes, copy edits, docs, tests, backend/infra, tiering/gating — changes to what the code *does*, not what the user *sees*.

- **Ground the mock in the real assets first.** Before drawing, read the actual data model, the component(s) being changed, and their real fields/states. Every field/control in a mock maps to a real field or a deliberately-called-out new one. Don't invent fields.
- **Annotation convention — notes must never look like UI.** Reserve one off-palette color (a violet/indigo, outside the product's palette) for all annotations. Commentary lives in a separated "Mock notes" panel, never as text badges on the product. Point at elements with small numbered pins referencing the notes. Mark the page "MOCK — not the app" **and stamp the GH issue number it's for** (e.g. a `#659` chip beside the badge), so a reviewer looking at any mock knows which issue it belongs to. A real affordance stays in the app palette; only your commentary uses the annotation color.
- **Publish the mock from the session the human actually sees** (a subagent-published artifact may not reach their gallery). Confirm the link opens, then wait for approval.

## Stale-state — re-verify handoffs against the source at the moment of use

A handoff claim about repo state is a snapshot, not a fact. Work moves fast enough that a claim can be stale by the time you act on it, and the failure is silent: you build against it, it's wrong, and the result *looks* right. So:
1. **Treat any handoff older than ~an hour as needing re-verification** — line numbers, "X is already merged/done/reverted", a quoted string, a wording an issue depends on.
2. **Verify at the granularity you'll act on** — a specific key/line/symbol on the default branch, not a substring grep that can hit siblings.
3. **When you hand off, point at the anchor as of a named commit** and say "re-check against the default branch," so the receiver knows the coordinate can move.

## Explanations live in the issue/PR, not just chat

If you explain a rationale, tradeoff, caveat, sequencing constraint, or environment note to the human, also write it into the relevant issue or PR. Chat is ephemeral; the tracked anchor is durable. When there's no issue for the thing you're explaining, that's the signal to open one.

## Surfacing decisions — one numbered list

When a response needs the human to review or decide anything, gather **every** such item into a single numbered list at the end, phrased so they can reply by number. Don't scatter questions through the prose.

## Parallel work & hot-file serialization

Working several **independent** issues at once is encouraged — one worktree-isolated branch per issue. But:
1. **Never keep two in-flight PRs editing the same hot file** (the repo's `CLAUDE.md` names its own hot files). Two branches editing one can merge textually clean yet be semantically broken. Serialize: land the first, rebase/rebuild the second on the result.
2. **Keep the merge queue shallow** — merge each PR as it goes green rather than stacking.
3. **After merging a batch or any overlapping pair, verify the combined default branch**, not just each PR in isolation. Green + green can still be a red main; fix forward.

## Multi-session coordination

> **Reaching coders on *other machines* (a cloud PM driving standing local coder sessions) is its own playbook: `crew/rules/cloud-to-local-dispatch.md`, which the `SessionStart` hook injects immediately below this file (after a `---`), so it is already in your context — scroll, don't go looking for it.** Two rules from it are load-bearing enough to state here: **confirm the coder roster with the *user* (which session is which coder) and never infer it** — a guessed mapping corrupts every dispatch; and **a self-report is not a result** — verify a coder's claim by the attempt/artifact, not its say-so. The playbook also covers the mechanism and the other traps (an empty `ListAgents` is expected, dispatch is create-then-fire, a trigger does not strip the coder's own connectors, summaries go stale). Read it before concluding you can't reach your coders. The rules below are about sessions that *can* see each other on one machine.

Multiple sessions on one account are mutually discoverable and can message each other, so discipline prevents collision:

- **One PM + one coder per repo.** Multiple *coders* under one PM is the intended fan-out; a second *PM* on the same repo is the collision to avoid. On session start, check for a same-repo peer of your role and stand down / resume the existing one rather than forking.
- **Claim before you start.** Before working an issue, assign it / add an `in-progress:<role>` label, and **verify it isn't already claimed** — this is what prevents two sessions filing or building the same thing (a real failure mode).
- **Message by target, and stay in your lane.** Address a specific session, and only your project counterpart (matched on repo + role); ignore off-project inbound. Structured handoffs still go through the issue — the channel is just "ping, it's ready."
- **Each concurrent coder in its own worktree/clone.** Never two sessions in one working directory; they stomp each other's uncommitted changes.
- **Ask in plain text, not an interactive prompt.** A blocking interactive question (an `AskUserQuestion`-style prompt) parks the session in a *requires-input* state the messaging channel **cannot** answer — a message fired at it just queues behind the prompt and the session stalls until a human clicks. So when you're a coordinated/pooled session and need to ask something, **end your turn with the question in plain text**; that leaves you **idle**, reachable, and the PM (or a human) can answer over the channel and you continue. Reserve interactive prompts for a human actively watching that terminal.

## Context hygiene (long-lived / pooled sessions)

A long-lived session that gets repurposed across many tasks **exhausts its context** — that's the real constraint, not machine resources. Keep it clean:
- **Prefer subagent-per-task.** Do each task's heavy lifting in a fresh worktree-isolated subagent that returns a short summary, so the orchestrator's own context stays small and never exhausts. This is the primary defense.
- **Otherwise, handoff + clear between tasks.** The durable, cross-session part is the rule: **write state to the issue** (`/crew:handoff`) so nothing is lost when context clears. For the local terminal-continuity mechanics of that reset, use the lossless flow rather than a bare `/clear`: `/crew:session-handoff` writes a scope-named summary file to `docs/handoffs/`, then `/clear`, then `/crew:session-pickup` restores from the file matching the tracker id or terminal window name. The two are complementary — the issue comment is what survives the machine going away; the handoff file carries the mid-investigation reasoning that does not belong in a public comment.

## What stays in the repo's own `CLAUDE.md` (not here)

The stack and commands; the hot-file list; the exact CI gate commands and any gates a naive check misses; deploy lanes; domain/compliance rules; project status; brand/design standards. This file is the *how we work*; the repo's `CLAUDE.md` is *the facts of this project*.
