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
   open a ready PR with `Closes #N`. The **issue is the spec**; the trigger is
   just "go". **The brief must name the reply path explicitly** — never a bare
   "report back." The trigger cannot carry a reply (trap #4), so spell out where
   the answer goes: the **durable artifact** (PR / issue comment / card)
   always, plus a `SendMessage` back **only in a direction known to work for
   this pair**.
   **Never write "reply here."** Over a trigger, "here" is nowhere — the coder
   cannot comply, and neither side gets an error saying so. That is not a
   hypothetical — observed 2026-08-26: five dispatch briefs each ending "post
   the verdict on the PR and reply here with one line" were unfollowable in
   their second half; the replies arrived only because the first half named a
   PR the PM happened to be subscribed to. Remove that second channel and the
   PM goes blind, with nothing raising an error.
4. **Addressing a reply: resolve it live, never from a pasted string.** A coder
   answering by `SendMessage` takes the PM's address from its **own** live
   `ListAgents` row *at send time* — never from a name copied into the brief.
   Observed: CLI names mutate while the ref stays put (`automations-32 [a685a2]`
   → `AE-1 [a685a2]` within one evening), and bare names collide across
   machines. A failed bare-name send is a cheap probe, not a dead end: the
   resolver's error names the exact `name [ref]` to re-send to.

## The six things that will mislead you (and the truth)

These are not hypotheticals — each one has been independently re-derived by a
fresh PM and each one is wrong.

1. **An empty `ListAgents` is EXPECTED, not a failure.** `ListAgents` /
   `SendMessage` only see agents on *your own machine*. From a cloud container
   they return nothing, because your coders are on the far side of a machine
   boundary those tools don't cross. This does **not** mean the coders are
   unreachable — it means you're using the wrong tool. Reach them with the
   trigger procedure above. Never conclude "no coders exist" or "I'm isolated"
   from an empty `ListAgents`. **This is a claim about the view *from the cloud
   container*, and it is not symmetric** — see #4: a *local* session has been
   observed listing a cloud session in `ListAgents` and messaging it
   successfully.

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

4. **Two channels, two directions — do not collapse them into "one-way".**
   The dispatch trigger and `SendMessage` are different wires with different
   reach, and the direction that fails is not the one you would guess. What was
   actually seen — **one account, 2026-08-26, one direction each, not a
   documented platform guarantee**:
   - **The trigger is one-way in the PM → coder direction.** You inject a turn
     into the coder; **the coder cannot answer through that trigger.** This much
     is exactly as the old wording said.
   - **`SendMessage` runs the *other* way.** A local (Studio) session
     `SendMessage`-ing a cloud session **succeeded**; the same call from the
     cloud session outbound was **refused outright** — "this cloud session
     cannot message other sessions yet." In this setup the local session is the
     coder and the cloud session is the PM, so: **coder → cloud PM works;
     cloud PM → coder does not.** The *return* leg has a wire the outbound leg
     lacks — the reverse of the intuition the old wording encouraged.
   - **Not tested, so not claimed:** whether a coder can `create_trigger` /
     `fire_trigger` back into the PM's session. Treat that as **unverified**,
     not as impossible.
   Do **not** generalize this to "cloud sessions can never initiate." It is what
   one account saw on one day; probe your own directions (a failed send is cheap
   and its error is informative) rather than inheriting these as guarantees.

   **The conclusion is unchanged, and it is the important half:** the
   deliverable is the **durable artifact — the PR / issue comment / card the
   coder updates** — not a reply and not its truncated status line. Design every
   dispatch so the result lands on an artifact you can read, and read that. A
   message is an accelerant on top; the artifact is the record. (This is
   `operating-model.md`'s "the repo is the source of truth" applied to the
   wire.)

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

## Worked shape

```
PM (cloud) needs #123 built by AE-2:
  list_sessions(mine:true) → show the user the sessions, ASK which is AE-2,
                             user confirms → id session_017ML…   (never guessed)
  create_trigger(persistent_session_id=session_017ML…, name="Build #123",
                 prompt="Branch off main, build issue #123, gates green,
                         open a ready PR with Closes #123. Report by
                         commenting on that PR (that is the deliverable);
                         optionally also SendMessage me, resolving my
                         address from your own live ListAgents row.")
  fire_trigger(trigger_id)                     ← the coder wakes now
  … later, to check: git log origin/main + open PRs   (NOT the summary)
```

## What NOT to do

- Don't infer the roster (which session is which coder) — ask the user and let
  them confirm it. A guessed mapping corrupts every dispatch downstream.
- Don't take a coder's self-report as a result — verify by the attempt/artifact.
- Don't wait on a human to relay to the other machine — the trigger *is* the
  relay.
- Don't write "reply here" (or any bare "report back to me") into a brief the
  trigger delivers — name the artifact, plus a `SendMessage` direction you have
  confirmed works. An unfollowable instruction fails silently.
- Don't paste a session name into a brief as the reply address — have the
  responder resolve it live from its own `ListAgents` at send time.
- Don't route real work around an untested connector gap (see #2) or move the PM
  onto the coder's machine to "fix" reachability that already works.
- Don't stack two in-flight PRs on one hot file across coders — serialize, per
  `operating-model.md`.
- Don't poll a coder's summary in a loop; check the artifact.
