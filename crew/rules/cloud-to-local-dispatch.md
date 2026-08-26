# Cloud PM → local coders: cross-machine dispatch

This is the **portable playbook for a PM running in one place (usually a cloud
session) that dispatches build work to coder sessions running somewhere else
(usually standing sessions on your own machines).** It exists because this exact
setup produces a predictable set of wrong turns on first contact — each one is a
plausible inference from a warning or an empty result — and every one of them is
avoidable if you read this first.

`operating-model.md` is the *how we work* (roles, issue-driven flow, mock-first,
merge-on-green). This file is the *how the PM reaches coders on other machines*.
Read it before you conclude you can't reach your coders.

## The loop, end to end (do not improvise a different one)

When you have standing coder sessions on other machines, every task runs this
exact loop. Nothing else. If you find yourself re-deriving the setup, probing
reachability again, or reasoning about the channel, stop — you are lost; come
back to these five steps.

1. **Confirm the roster with the user.** Ask the user for the coder session
   names and which is which (AE-1 / AE-2 / TT-1 …), and have them confirm the
   name→session-id mapping. **Never infer it** (see the rule below). Do this
   once, cache it, re-confirm if anything looks off.
2. **Prepare the task as an issue.** The spec lives in a GitHub issue (or the
   repo's tracker); the dispatch just points at it.
3. **Dispatch: create_trigger then fire_trigger** into that coder's session id
   (two calls — see the procedure below).
4. **The coder works and writes to the durable artifact** — a PR, an issue
   comment, a card — using *its own* connectors and runbooks. That artifact is
   the report; the status summary is not.
5. **You read the artifact** (git log, the PR, the card) — never the coder's
   summary — and decide the next step.

That is the whole workflow. The sections below are the mechanics and the traps;
they do not add steps.

## Two dispatch models — know which one you're in

crew's `dispatch-issues` skill spawns **worktree-isolated subagents inside the
PM's own session** (the Agent/Task tool). That is the default and needs no other
machines: one session does the whole loop. Use it when spawning coders in your
own session is fine.

The **other** model — this file — is for when the coders are **separate,
standing Claude Code sessions on other machines** (native builds, device
testing, or to keep code-writing off a rate-limited cloud path). Then the PM
does **not** spawn subagents; it wakes those standing sessions over the **Claude
Code Remote MCP**. If you have named coder sessions (AE-1/2/3, TT-1/2/3, …), you
are in this model, and crew's subagent dispatch is *not* what reaches them.

## Precondition (verify once)

Each coder is a real Claude Code session with **Remote Control connected, on the
same account** as the PM. Confirm by listing sessions (below): if a coder does
not appear there, there is nothing to dispatch into — start it as a
remote-control-connected session first.

## The dispatch procedure

1. **Confirm the roster with the user — never infer it.** List sessions with
   `mcp__Claude_Code_Remote__list_sessions` (mine:true), but do **not** decide
   which session is which coder on your own. Bridge/CCR titles can be
   auto-generated and creation order is not identity, so guessing produces a
   wrong mapping that then corrupts every dispatch. Instead: **ask the user for
   the coder names and confirm the name→`session_…`-id mapping with them before
   you dispatch anything.** If the sessions aren't clearly named yet, ask the
   user to name/rename them and confirm. The user always confirms the roster;
   you never assume it. Cache the confirmed map (ids are stable); re-confirm if
   a name or id looks off.
2. **Dispatch = TWO calls, always.**
   `mcp__Claude_Code_Remote__create_trigger` with
   `persistent_session_id: <coder id>`, `initiation: own_followup`, a `name`,
   and the task in `prompt` → then `mcp__Claude_Code_Remote__fire_trigger` with
   the returned `trigger_id`. **Creating a trigger delivers nothing; firing is
   what wakes the coder.** This is the single most common papercut.
3. The task `prompt` is a complete standalone brief (the coder starts cold):
   branch off the latest default branch, build the issue, run the repo's gates,
   open a ready PR with `Closes #N`, report back. The **issue is the spec**; the
   trigger is just "go".

## The six things that will mislead you (and the truth)

These are not hypotheticals — each one has been independently re-derived by a
fresh PM and each one is wrong.

1. **An empty `ListAgents` is EXPECTED, not a failure.** `ListAgents` /
   `SendMessage` only see agents on *your own machine*. From a cloud container
   they return nothing, because your coders are on the far side of a machine
   boundary those tools don't cross. This does **not** mean the coders are
   unreachable — it means you're using the wrong tool. Reach them with the
   trigger procedure above. Never conclude "no coders exist" or "I'm isolated"
   from an empty `ListAgents`.

2. **The "trigger stores no MCP connectors" warning does NOT strip the coder's
   own tools.** `create_trigger` prints a warning that the trigger carries no
   connector grants. That is about what the *poke* passes through — it does
   **not** reconfigure the target session. A standing coder session keeps its
   own MCP connectors (GitHub, ClickUp, Salesforce, whatever it was started
   with) when a trigger delivers a turn. **Do not re-architect around a
   connector gap you inferred from this warning. Probe it:** fire the coder a
   one-line, read-only task that calls one of the connectors in question and
   report success or the literal error. Test, don't assume — a wrong "the
   system can't do this" is the costly direction, because nothing ever corrects
   it.

3. **`get_session` / list summaries go stale.** A coder's `post_turn_summary`
   can be minutes-to-hours behind reality. Never decide a task's state from it.
   The source of truth is **git** (`git log origin/main`, the open-PR list) and
   the durable artifact the coder writes (the issue/PR). "Its summary says
   it's still working" is not evidence it is still working.

4. **This dispatch channel is one-way; the deliverable is the artifact, not a reply.** You
   inject a turn into the coder; it cannot answer back *through the trigger you fired*.
   That is fine, because the coder's real output is the **PR / issue comment /
   card it updates** — a durable anchor you read directly — not its truncated
   status line. Design every dispatch so the result lands on an artifact you can
   read, and read that, not the summary. (This is `operating-model.md`'s "the
   repo is the source of truth" applied to the wire.) A *live* "I'm done" ping is
   possible but travels a **separate** channel and needs setup — see **The reply
   path** below; don't mistake "can't reply through the trigger" for "can't report."

5. **Poke-only triggers sit dormant until fired.** A trigger created without a
   schedule does nothing on its own — it waits for your `fire_trigger`. It will
   not surprise-run. (If you want a coder to wake on a schedule, that's a
   scheduled trigger, a different choice.)

6. **A self-report is not a result.** A coder saying it can see another session,
   that a tool works, or that a mapping is right, is a *claim*, not proof —
   exactly as fallible as your own inference. Verify by the actual attempt or
   the artifact: if a coder claims it can reach a peer, have it *try* and report
   the literal outcome; if it claims a connector works, have it *call* it. Taking
   a peer's report for a result is the same mistake as inferring the roster —
   confirm against reality, and (for the roster specifically) against the user.

## The reply path (coder → PM) — the artifact is the contract, a live ping is a bonus

Dispatch is one-way; **reporting back is a separate question with two channels — don't conflate them:**

1. **The report is the artifact. Always.** The coder's deliverable is the **ready PR (`Closes #N`) plus its issue comments** — a durable anchor the PM reads straight from git (`git log origin/main`, the open-PR list, a PR subscription). It needs zero live connectivity and survives either session dying. Design every dispatch so the result lands here, and **read git; never sit waiting for a message.** This is the contract.

2. **A live "done" ping is an optional accelerant — a *different* channel than the dispatch, and only when reachable.** The coder cannot answer through the trigger you fired, but it may reach the PM separately: `SendMessage` **if the PM's session appears in the coder's `ListAgents`** (same machine, or Remote Control connected both ways). **Do not assume the coder can fire a trigger back at you.** The mirror-of-the-dispatch move — `create_trigger` + `fire_trigger` into the PM's session id — needs those tools to actually be on the *coder's* roster, and they may not be: one TUI coder session, asked on 2026-08-26, reported its roster carrying `RemoteTrigger` and neither `create_trigger` nor `fire_trigger`. Treat that as what it is — **a single session's self-report of its own roster, on one client, on one day** (trap 6: a self-report is not a result), and a roster is a function of how a session was configured, not of "TUI" as a category. So: don't write a trigger-back into a brief as though it were available. If it matters, have the coder *check its own roster and say what it actually has* before you depend on it. If `SendMessage` doesn't reach and no trigger-back is available, **the artifact is the report and that is sufficient** — see 1. For any ping to land, the dispatch brief must name **who to report to and how — the PM's session name + ref** (e.g. `SendMessage to "<PM name> [<ref>]"`), resolved by the coder from its **own live `ListAgents`** at send time, never "reply here": across machines there is no "here."

**The asymmetry that misfires:** documenting the dispatch (create-then-fire) but leaving the return leg unstated — so the coder finishes and the PM only learns by manually checking. Close it *in the brief*: every dispatch says **both** what to build and how to report — e.g. *"open a ready PR with `Closes #N`; then `SendMessage` the PM at `<name + ref>` if I'm reachable, else the PR is the report."* The name + ref is mandatory; a bare "message the PM" or "reply here" is exactly the gap. And whichever way the ping goes, it is still only a nudge to go **read the artifact** — a self-report is not a result (trap 6).

## Worked shape

```
PM (cloud) needs #123 built by AE-2:
  list_sessions(mine:true) → show the user the sessions, ASK which is AE-2,
                             user confirms → id session_017ML…   (never guessed)
  create_trigger(persistent_session_id=session_017ML…, name="Build #123",
                 prompt="Branch off main, build issue #123, gates green,
                         open a ready PR with Closes #123; then SendMessage me at
                         '<PM name> [<ref>]' if I'm in your ListAgents, else the
                         PR is your report")     ← name+ref, not "reply here"
  fire_trigger(trigger_id)                     ← the coder wakes now
  … later, to check: git log origin/main + open PRs   (NOT the summary);
                     the PR is the contract whether or not a live ping arrives
```

## What NOT to do

- Don't infer the roster (which session is which coder) — ask the user and let
  them confirm it. A guessed mapping corrupts every dispatch downstream.
- Don't take a coder's self-report as a result — verify by the attempt/artifact.
- Don't wait on a human to relay to the other machine — the trigger *is* the
  relay.
- Don't route real work around an untested connector gap (see #2) or move the PM
  onto the coder's machine to "fix" reachability that already works.
- Don't stack two in-flight PRs on one hot file across coders — serialize, per
  `operating-model.md`.
- Don't poll a coder's summary in a loop; check the artifact.
