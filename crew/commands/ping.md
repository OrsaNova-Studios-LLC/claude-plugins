---
description: Send a short message to this repo's counterpart session (PM↔coder) over the session channel.
argument-hint: "<message>"
---
Deliver a short message to this repo's counterpart session. Rules:

1. **Find the target.** List this account's sessions and pick the one on THIS repo playing the OTHER role (PM↔coder). Match on repo + role.
2. **Stay in lane.** Only ever target a same-repo, counterpart-role session. Never message another project's session.
3. **If no counterpart is running,** do not broadcast — post the message as a comment on the relevant issue/PR (the durable fallback) and say you did that instead.
4. **Deliver** "$ARGUMENTS" via the session channel (a one-shot trigger into that session's id, or SendMessage if the target is reachable that way).
5. **Name the return path — the trigger cannot carry one.** Delivery and reply
   are two different wires. A trigger injects a turn into the target; the target
   **cannot answer through that trigger**. So if the message needs a response,
   the message itself must say how the response comes back:
   - **a `SendMessage` back, in a direction that actually works for this pair.**
     Directionality is not symmetric and is not something to assume. *Observed
     2026-08-26, on one account:* a local (Studio) session could `SendMessage` a
     cloud session, and the same call cloud→local was refused outright — "this
     cloud session cannot message other sessions yet." Treat that as one day's
     observation on one account, not a platform guarantee: check your own
     direction before you depend on it. The responder resolves the address from
     its **own live `ListAgents` row at send time**, never from a name pasted
     into the message.
   - **plus a durable artifact** — an issue/PR/card comment the sender actually
     reads. **The message is the accelerant; the artifact is the record.** If
     only one of the two can exist, keep the artifact.
6. **Never write "reply here"** into anything delivered by trigger. Over a
   trigger, "here" is nowhere — the target cannot comply, and neither side gets
   an error saying so. Name the artifact (and the working `SendMessage`
   direction, if there is one) instead.
7. **Keep it short** — the channel is for "ping, it's ready"; anything structured belongs in the issue.

Report which session (or issue fallback) you delivered to.
