# crew — a portable PM + coder operating layer for Claude Code

A Claude Code plugin that carries one team's operating model into every repo, cloud and local, so you stop re-authoring the same workflow in every `CLAUDE.md`. Enable it once per repo and every session starts already knowing how you ship: issue-driven, mock-first, merge-on-green, one PM and one coder per repo, hot files serialized.

Everything it relies on is core Claude Code. Installing it per-repo is verified in the **terminal (TUI)**; how **Claude Code on the web** picks up a repo-committed plugin is currently unverified — see [Cloud sessions — unverified](#cloud-sessions--unverified).

## Why

A good `CLAUDE.md` ends up carrying two very different things: **facts about the project** (stack, commands, hot files, deploy lanes) and **how the team works** (roles, the issue→PR→merge flow, the design gate, coordination rules). The second half is identical across all your repos, yet it gets re-written, drifts, and rots. crew extracts that portable half into a plugin so it loads the same way everywhere, and leaves each repo's `CLAUDE.md` to carry only what's actually project-specific.

## What it does

1. **Always-on governance.** A `SessionStart` hook injects the portable rule set — [`operating-model.md`](crew/rules/operating-model.md) plus the cross-machine playbook it references, [`cloud-to-local-dispatch.md`](crew/rules/cloud-to-local-dispatch.md) — into every session: the PM/coder role split, issue-driven workflow, branch → PR → merge-on-green, the mock-first design gate, stale-state re-verification, "explanations live in the issue not chat," a single numbered decision list, hot-file serialization, multi-session coordination, and context hygiene.
2. **Issue-queue orchestration** — the `dispatch-issues` skill. Hand it a batch of ready issues ("work #40, #41, #42"); it plans parallel vs serial from the hot-file list, fans out one worktree-isolated subagent per issue, verifies each against the repo's *real* CI gates, drives red PRs to green, and merges. Per-issue work happens in throwaway subagent contexts, so the orchestrator's own context stays lean no matter how long the queue. A concrete pass is in [`references/worked-example.md`](crew/skills/dispatch-issues/references/worked-example.md).
3. **Coordination commands** — `/handoff` (write state to the tracked issue, then a clean `/clear` point), `/ping` (message this repo's counterpart session, strictly in-lane), `/catch-up` (report issue/PR activity since a time window).
4. **Lossless local reset** — `/session-handoff` writes the full in-flight state (goal, reasoning, ruled-out options, exact next step, key context) to `docs/handoffs/<scope>.md`; `/session-pickup` restores it in a fresh session and renames the terminal back. Complements `/handoff`: the issue comment survives the machine going away, the handoff file carries the mid-investigation detail that doesn't belong in a public comment.

## What stays per-repo

Project facts live in each repo's own `CLAUDE.md`: stack + commands, the hot-file list, the exact CI gate commands, deploy lanes, domain/compliance rules, brand standards, project status. **The plugin is *how we work*; the repo's `CLAUDE.md` is *the facts of this project*.** When they conflict on a project fact, the repo wins.

New repo? Start from **[`crew/templates/CLAUDE.md.template`](crew/templates/CLAUDE.md.template)** — copy it to your repo root as `CLAUDE.md` and fill in the blanks. It prompts for exactly the facts crew defers to, so a fresh repo goes from "install crew" to working with no back-and-forth.

## Install (per repo, committed so every session in the repo gets it)

```
/plugin marketplace add OrsaNova-Studios-LLC/claude-plugins
/plugin install crew@orsanova --scope project
git add .claude/settings.json && git commit -m "enable crew plugin"
```

The `--scope project` write to `.claude/settings.json` is what makes **terminal/CLI** sessions in the repo load it: commit that file and every CLI session in the repo, on any machine, inherits crew. (The manifest `name` — `orsanova` — is the install namespace, so commands resolve as `/crew:dispatch-issues`, `crew@orsanova`, etc.)

### Cloud sessions — unverified

> **This README previously claimed the same committed `.claude/settings.json` is what makes *cloud* sessions load crew ("a cloud session reads only repo-committed config, never `~/.claude/`"). One live test did not reproduce that, so the claim is withdrawn pending verification — and is not replaced with a confident alternative, because the replacement has not been tested either.**

**Observed** — Claude Code on the web, in a repo (`OITApps/automations`) whose committed `.claude/settings.json` carries *both* `"enabledPlugins": {"crew@orsanova": true}` and `"extraKnownMarketplaces": {"orsanova": {"source": {"source": "github", "repo": "OrsaNova-Studios-LLC/claude-plugins"}}}`:

- `~/.claude/plugins/installed_plugins.json` was `{"version": 2, "plugins": {}}`
- `~/.claude/plugins/synced/` was created at session start and was **empty**
- no `crew` skill and no `/crew:*` command resolved in the session
- the operating-model text was **not** injected into context
- the account's own plugin list returned 26 enabled claude.ai plugins, none of them `crew`

**Inferred (not established)** — Claude Code on the web *appears* to resolve plugins from the claude.ai **account** plugin registry (what `~/.claude/plugins/synced/` mirrors) rather than from repo-committed `extraKnownMarketplaces` + `enabledPlugins`, which is the Claude Code **CLI** mechanism. That is an inference from the five observations above, not a documented or tested fact.

**Falsifier — NOT YET RUN.** Enable `crew` on the claude.ai account, then start a fresh web session in a repo that has the committed config.
- If crew loads → the account registry is the path, and the original README claim was wrong as written.
- If it still does not load → the account registry isn't the explanation either, and something else is wrong.

Until that test is run, treat cloud loading as **unknown**. The terminal/CLI path above is the one this project has actually seen work.

## Requirements & assumptions

crew is deliberately generic, but it assumes a few things — worth knowing before you adopt it:

- **Claude Code**, web or TUI (uses the SessionStart hook, the Agent tool with worktree isolation, and cross-session messaging — all core).
- **GitHub** issues and PRs are the unit of work. The flow is issue → branch → PR → merge; state lives on issues/PRs, not in chat.
- **A `CLAUDE.md` in the repo** carrying the project facts crew defers to (hot-file list, CI gate commands). crew works without one, but the orchestrator has less to plan against.
- **Merge-on-green is optional but assumed available.** If the repo has an auto-merge workflow (CI-green → squash-merge), crew uses it; if not, it falls back to enabling PR auto-merge. Nothing breaks without one — you just merge manually.
- **Mock-first assumes you build UI.** The design gate is a no-op for pure-backend work.

No local machines are required: crew's default dispatch runs worktree-isolated subagents *inside the orchestrator's own session*, so a single cloud or terminal session does the whole loop.

## Advanced: a cloud PM driving local coders

crew's default fans out subagents in one session. If you'd rather run a **cloud PM that dispatches to standing coder sessions on your own machines** (for native builds, device testing, or to keep code-writing off a rate-limited cloud path), override just the dispatch step: resolve each coder's session id from the Remote MCP session list, then `create_trigger` (with `persistent_session_id`) + `fire_trigger` to wake it — the issue is still the hand-off; the trigger is just "it's ready." Keep crew's `operating-model.md` for all the how-we-work rules. Two traps worth stating in your repo's `CLAUDE.md`: an empty `ListAgents` from the cloud is *expected* (it only sees same-machine agents, so never conclude the coders are unreachable), and dispatch is always **create-then-fire** (create alone delivers nothing).

## Validate on first install (smoke tests)

- Start a session in the repo → confirm **both** rule files appear in context (the `SessionStart` hook injects them concatenated: the operating model, a `---`, then the cross-machine dispatch playbook). If not, check `hooks/session-start.sh`'s `additionalContext` shape against the current hooks spec.
- `/dispatch-issues` (or `/crew:dispatch-issues`), `/handoff`, `/ping`, `/catch-up`, `/session-handoff`, `/session-pickup` all resolve.

## Roadmap (not in v0.1)

- Packaged research / audit / mock-builder subagent definitions under `agents/`.
- An automated same-repo-PM ownership check (v0.1 keeps it as a governance instruction).
- A git `pre-commit` default-branch guard shipped and wired via `core.hooksPath`.

## License

MIT — see [`LICENSE`](LICENSE). Copyright 2026 OrsaNova Studios, LLC.

## Author

Built by OrsaNova Studios, LLC.
