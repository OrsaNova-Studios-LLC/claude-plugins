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

1. **Resolve name → id.** `mcp__Claude_Code_Remote__list_sessions` (mine:true).
   Match each coder by its title; read its `id` (`session_…`). Cache the map;
   the ids are stable. (Note: bridge sessions may show an auto-generated title,
   not the pane name you see locally — map by probing, not by assuming.)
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

## The five things that will mislead you (and the truth)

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

4. **The channel is one-way; the deliverable is the artifact, not a reply.** You
   inject a turn into the coder; it cannot message you back through this channel.
   That is fine, because the coder's real output is the **PR / issue comment /
   card it updates** — a durable anchor you read directly — not its truncated
   status line. Design every dispatch so the result lands on an artifact you can
   read, and read that, not the summary. (This is `operating-model.md`'s "the
   repo is the source of truth" applied to the wire.)

5. **Poke-only triggers sit dormant until fired.** A trigger created without a
   schedule does nothing on its own — it waits for your `fire_trigger`. It will
   not surprise-run. (If you want a coder to wake on a schedule, that's a
   scheduled trigger, a different choice.)

## Worked shape

```
PM (cloud) needs #123 built by AE-2:
  list_sessions(mine:true) → find title "AE-2" → id session_017ML…
  create_trigger(persistent_session_id=session_017ML…, name="Build #123",
                 prompt="Branch off main, build issue #123, gates green,
                         open a ready PR with Closes #123, report back")
  fire_trigger(trigger_id)                     ← the coder wakes now
  … later, to check: git log origin/main + open PRs   (NOT the summary)
```

## What NOT to do

- Don't wait on a human to relay to the other machine — the trigger *is* the
  relay.
- Don't route real work around an untested connector gap (see #2) or move the PM
  onto the coder's machine to "fix" reachability that already works.
- Don't stack two in-flight PRs on one hot file across coders — serialize, per
  `operating-model.md`.
- Don't poll a coder's summary in a loop; check the artifact.
