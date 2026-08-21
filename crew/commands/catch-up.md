---
description: Report GitHub issue/PR activity on this repo since a given time (updated, not just closed).
argument-hint: "[since — e.g. 2h, yesterday; default 1h]"
---
Report recent issue/PR activity so the user can steer. Do not act on the changes — just report.

1. Resolve the window from $ARGUMENTS (default: the last hour).
2. List issues **updated** in that window (`updated_at`, not just closed) on this repo, plus any relevant PR events.
3. Filter to signal: drop pure backlog/label noise; surface anything that changed state, got a comment needing a reply, or newly needs a decision.
4. Summarize as a short list — what changed, and what (if anything) needs the user. Gather anything needing a decision into a single numbered list at the end.
