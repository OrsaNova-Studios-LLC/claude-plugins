---
description: Send a short message to this repo's counterpart session (PM↔coder) over the session channel.
argument-hint: "<message>"
---
Deliver a short message to this repo's counterpart session. Rules:

1. **Find the target.** List this account's sessions and pick the one on THIS repo playing the OTHER role (PM↔coder). Match on repo + role.
2. **Stay in lane.** Only ever target a same-repo, counterpart-role session. Never message another project's session.
3. **If no counterpart is running,** do not broadcast — post the message as a comment on the relevant issue/PR (the durable fallback) and say you did that instead.
4. **Deliver** "$ARGUMENTS" over the session channel. Pick the path by where the target lives, and follow it to the end:
   - **Same-machine, agent-visible target** (it shows up in `ListAgents`) → `SendMessage` to its name/id. One call, done.
   - **Any other target** (a different machine, or a cloud↔local pair — the usual case) → **two calls, in order**:
     1. `create_trigger` with `persistent_session_id: <target session id>`, `initiation: own_followup`, a short `name`, and the message in `prompt`.
     2. `fire_trigger` with the `trigger_id` that call returned.

   **Creating the trigger delivers nothing.** A poke-only trigger sits dormant until it is fired, so stopping after `create_trigger` is the bug — it looks like a successful dispatch and the counterpart never wakes. Only report delivery after `fire_trigger` returns. (Full playbook: `crew/rules/cloud-to-local-dispatch.md`.)
5. **Keep it short** — the channel is for "ping, it's ready"; anything structured belongs in the issue.

Report which session (or issue fallback) you delivered to, and by which mechanism — `SendMessage`, or `create_trigger` + `fire_trigger` (name the fired `trigger_id`).
