# crew — portable PM + coder operating layer

*(working name — rename to taste; the manifest `name` becomes the skill/command namespace, e.g. `/crew:dispatch-issues`.)*

A Claude Code plugin that carries one team's operating model into every repo — cloud and local — so you stop re-authoring the same workflow in every `CLAUDE.md`.

## What it does
1. **Always-on governance** — a `SessionStart` hook injects the portable operating model (roles, issue-driven flow, merge-on-green, mock-first, stale-state re-verify, explanations-in-issue, one-decision-list, hot-file serialization, multi-session coordination, context hygiene) into every session. See `rules/operating-model.md`.
2. **Issue-queue orchestration** — the `dispatch-issues` skill: hand it a batch of ready issues, it fans out worktree-isolated subagents, verifies each against the repo's real CI gates, drives to green, and merges.
3. **Coordination commands** — `/handoff` (state → issue → clean `/clear` point), `/ping` (message this repo's counterpart session, in-lane), `/catch-up` (report issue/PR activity since a time window).
4. **Lossless local reset** — `/session-handoff` writes the full in-flight state (goal, reasoning, ruled-out options, exact next step, key context) to `docs/handoffs/<scope>.md`; `/session-pickup` restores it in a fresh session and renames the terminal back. Complements `/handoff`: the issue comment survives the machine going away, the handoff file carries the detail that doesn't belong in a public comment.

## What stays per-repo
Project facts live in each repo's own `CLAUDE.md`: stack + commands, the hot-file list, the exact CI gate commands, deploy lanes, domain/compliance rules, brand standards, project status. The plugin is *how we work*; the repo's `CLAUDE.md` is *the facts of this project*.

## Install (per repo, committed so cloud sessions get it too)
```
/plugin marketplace add OrsaNova-Studios-LLC/claude-plugins
/plugin install crew@orsanova --scope project
git add .claude/settings.json && git commit -m "enable crew plugin"
```
The `--scope project` write to `.claude/settings.json` is what makes **cloud** sessions load it (cloud reads only repo-committed config, never `~/.claude/`). Local sessions load it the same way.

## Validate on first install (smoke tests)
- Start a session in the repo → confirm the operating-model rules appear in context (the `SessionStart` hook). If not, check `hooks/session-start.sh`'s `additionalContext` shape against the current hooks spec.
- `/dispatch-issues` (or `/crew:dispatch-issues`) resolves.
- `/handoff`, `/ping`, `/catch-up`, `/session-handoff`, `/session-pickup` resolve.

## Roadmap (not in v0.1)
- Packaged research / audit / mock-builder subagent definitions under `agents/`.
- An automated same-repo-PM ownership check (v0.1 keeps it as a governance instruction; automating it needs the hook to query sessions).
- A git `pre-commit` main-branch guard shipped + wired via `core.hooksPath`.
