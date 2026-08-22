---
description: Write current state to the tracked issue/PR, then leave a clean point to /clear and resume from.
argument-hint: "[optional issue/PR number]"
---
You are handing off to keep context lean. Do this in order, and do not clear until the state is safely written:

1. Identify the issue or PR this work belongs to ($ARGUMENTS if given, else infer from the current branch/PR).
2. Post a concise **state comment** to it: what's done, what's in flight, the exact next step, any open decision, and the branch + commit it's on. Assume the next session has zero memory of this one — the comment is the only thing that survives.
3. Confirm the comment landed (re-read it).
4. Tell the user you're ready to `/clear`, and that resuming means reading that issue/PR fresh.

The point is that clearing loses nothing because the state now lives on the durable anchor.

**Scope of this command vs `/crew:session-handoff`.** This one writes to the **tracked issue/PR** — durable, readable by the other role, and the only thing that survives the machine being reclaimed. `/crew:session-handoff` writes a rich uncommitted `docs/handoffs/<scope>.md` on this machine, carrying the mid-investigation detail (hypotheses ruled out, line-ranged pointers) that does not belong in a public issue comment, and pairs with `/crew:session-pickup` for a lossless terminal reset. They are complementary: when both apply, run this one first, then the local one.
