---
description: Send a short message to this repo's counterpart session (PM↔coder) over the session channel.
argument-hint: "<message>"
---
Deliver a short message to this repo's counterpart session. Rules:

1. **Find the target.** List this account's sessions and pick the one on THIS repo playing the OTHER role (PM↔coder). Match on repo + role.
2. **Stay in lane.** Only ever target a same-repo, counterpart-role session. Never message another project's session.
3. **If no counterpart is running,** do not broadcast — post the message as a comment on the relevant issue/PR (the durable fallback) and say you did that instead.
4. **Deliver** "$ARGUMENTS" via the session channel (a one-shot trigger into that session's id, or SendMessage if the target is reachable that way).
5. **Keep it short** — the channel is for "ping, it's ready"; anything structured belongs in the issue.

Report which session (or issue fallback) you delivered to.
