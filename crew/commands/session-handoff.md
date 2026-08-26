---
allowed-tools: Bash, Read, Write
description: Save in-flight session context to docs/handoffs/ so a fresh session can pick up where this one left off
argument-hint: "[--from-jsonl | --done]"
---

# Session Handoff

Save the current session's in-flight reasoning, state, and next-step decisions to `docs/handoffs/<scope>.md` in the project repo, structured so a fresh session can read it and continue without losing context.

This command is for the **gap** between long-term memory, forward-looking declarative plans, and the tracker (work scope). None of those capture *mid-investigation reasoning* — what's been tried, what's been ruled out, what the immediate next step is. That's the handoff file's job.

**Relationship to `/crew:handoff`.** They are different substrates, and both are correct:
- `/crew:handoff` writes durable state to the **tracked issue/PR**. It survives the machine being reclaimed and is what the *other role* reads. Use it whenever the state is issue-worthy — which is most of the time.
- This command writes a rich local file that is deliberately **not auto-committed**. It carries the mid-investigation detail (hypotheses ruled out, line-ranged pointers, exact next action) that does not belong in a public issue comment, and pairs with `/crew:session-pickup` for a lossless terminal reset on the same machine.

When both apply, run `/crew:handoff` first (durable anchor), then this (local reset).

## Input: $ARGUMENTS

- **No argument** → handoff to the auto-detected scope.
- **`--from-jsonl`** → force JSONL synthesis path (read the session transcript and synthesize, instead of relying on conversation context). Use when the conversation is long and earlier context may be compacted.
- **`--done`** → delete the handoff file for the detected scope. Idempotent (silent no-op if no file matches). Use when work finished outside of a completion flow (abandoned, scoped-out, completed without a PR).

## Step 1 — Resolve project root

```bash
PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || echo "")
if [ -z "$PROJECT_ROOT" ]; then
  echo "/session-handoff: not in a git repo. Aborting." >&2
  exit 1
fi
HANDOFF_DIR="$PROJECT_ROOT/docs/handoffs"
mkdir -p "$HANDOFF_DIR"
```

## Step 2 — Resolve scope

Apply this order. State the detected scope to the user before continuing.

1. **Tracker ID.** Search the conversation context (current branch name, plan files referenced this session, todos, recent text) for whichever tracker this repo uses:
   - **GitHub issue** (the default for repos that track in GitHub Issues) — a `#<N>` reference or an `issue-<N>` / `<type>/<N>-<slug>` branch segment.
   - **Non-GitHub tracker id** — some repos track work in another system (ClickUp, Jira, Linear, …). Match whatever id shape that tracker uses; a ClickUp-style `868[a-z0-9]{6,}` is one common example.

   Resolution rules (identical for either tracker):
   - If exactly one ID is in scope across branch + conversation → use it.
   - If the branch name itself contains exactly one ID → prefer it over conversation matches.
   - If the branch contains **multiple distinct** IDs (rare but happens after merges/rebases) → abort and prompt the user for which to use; do not silently guess.
   - If multiple IDs are in conversation but only one is on the branch → use the branch one.
   - If no ID on branch and multiple in conversation → use the most recently mentioned, but state which one was chosen.

   Fetch the title to build a slug.

   GitHub:

   ```bash
   if [ -n "$ISSUE_NUM" ]; then
     TASK_ID="issue-$ISSUE_NUM"
     TASK_NAME=$(gh issue view "$ISSUE_NUM" --json title -q .title 2>/dev/null || echo "")
   fi
   ```

   Other tracker: resolve the title using whatever CLI, MCP tool, or API that tracker exposes — the repo's own `CLAUDE.md` is where that's documented (the command, and where its credential comes from). This is deliberately unspecified here because it's a per-project fact, not a portable one.

   ```bash
   if [ -n "$TRACKER_ID" ]; then
     TASK_ID="$TRACKER_ID"
     # Look up the title with the repo's documented tracker command, e.g.
     #   TASK_NAME=$(<tracker CLI> view "$TRACKER_ID" --json title -q .title 2>/dev/null || echo "")
     TASK_NAME=""
   fi
   ```

   **Never inline a credential, vault name, or org-specific host into this command.** If the lookup isn't available (no CLI, no token, no documented command), skip it silently and fall through — an unresolved title costs you a slug, not the handoff. The id alone is enough to name the file.

2. **Current terminal window name** — if no tracker ID, read the tmux window name (set by whatever renames the session):

   ```bash
   SESSION_NAME=$(tmux display-message -p '#W' 2>/dev/null || echo "")
   ```

3. **Fallback** — if neither resolves, prompt the user for a 2-5 word slug. Abort if none given. Do not silently date-stamp.

Sanitize the slug:

```bash
sanitize() {
  printf '%s' "$1" \
    | LC_ALL=C tr -d '\000-\037"' \
    | LC_ALL=C tr ':.' '--' \
    | LC_ALL=C tr '[:upper:]' '[:lower:]' \
    | LC_ALL=C tr -c 'a-z0-9-' '-' \
    | sed 's/-\+/-/g; s/^-//; s/-$//' \
    | head -c 50
}
```

Compose filename:
- Tracker scope: `${TASK_ID}-$(sanitize "$TASK_NAME").md` (e.g. `issue-742-coa-adapters.md`; or just `${TASK_ID}.md` when the title couldn't be resolved)
- Session scope: `$(sanitize "$SESSION_NAME").md`
- Freeform: `$(sanitize "$USER_SLUG").md`

Final path: `$HANDOFF_DIR/<filename>`.

## Step 3 — `--done` short-circuit

If `$ARGUMENTS` contains `--done`:

```bash
TARGET="$HANDOFF_DIR/<resolved-filename>"
if [ -f "$TARGET" ]; then
  rm "$TARGET"
  echo "Removed handoff: $TARGET"
else
  echo "No handoff file at $TARGET (already removed or never created)."
fi
exit 0
```

## Step 4 — Compose handoff content

**Primary path: from conversation context.** Synthesize the seven sections below from the active conversation. Be concrete; cite paths and line numbers; quote command output where load-bearing. Do not pad — empty sections are acceptable if there's genuinely nothing to record.

If `--from-jsonl` is set OR the conversation is long enough that synthesis from active context alone would miss meaningful work (assistant judgment call — when in doubt, use JSONL), pull the session transcript. Important: Claude Code logs sessions under the **main repo** path encoding, not the worktree's — resolve the main-repo path first:

```bash
MAIN_REPO=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")
if [ -z "$MAIN_REPO" ] || [ "$MAIN_REPO" = "." ]; then
  MAIN_REPO="$PROJECT_ROOT"
fi
SESSION_DIR="$HOME/.claude/projects/-$(echo "$MAIN_REPO" | sed 's|/|-|g; s|^-||' | sed 's|/--|-|')"
JSONL="$SESSION_DIR/${CLAUDE_CODE_SESSION_ID}.jsonl"
if [ ! -f "$JSONL" ]; then
  # Fallback: most recent JSONL in the project's session dir
  JSONL=$(ls -t "$SESSION_DIR"/*.jsonl 2>/dev/null | head -1)
fi
if [ -z "$JSONL" ] || [ ! -f "$JSONL" ]; then
  echo "/session-handoff: --from-jsonl requested but no transcript found at $SESSION_DIR" >&2
  echo "  Falling back to conversation-context synthesis."
fi
```

Then extract the tail of the transcript (last 200 messages), read the output, and synthesize from it:

```bash
python3 - "$JSONL" <<'PY'
import json, sys, pathlib

path = pathlib.Path(sys.argv[1])
rows = []
with path.open(encoding="utf-8", errors="replace") as fh:
    for line in fh:
        line = line.strip()
        if not line:
            continue
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError:
            continue

def flatten(msg):
    """Return readable text for one transcript row, or '' to skip it."""
    m = msg.get("message") or {}
    role = m.get("role") or msg.get("type") or ""
    content = m.get("content")
    if isinstance(content, str):
        text = content
    elif isinstance(content, list):
        parts = []
        for block in content:
            if not isinstance(block, dict):
                continue
            if block.get("type") == "text":
                parts.append(block.get("text", ""))
            elif block.get("type") == "tool_use":
                parts.append(f"[tool_use: {block.get('name','')}]")
            elif block.get("type") == "tool_result":
                r = block.get("content")
                if isinstance(r, list):
                    r = " ".join(
                        b.get("text", "") for b in r
                        if isinstance(b, dict) and b.get("type") == "text"
                    )
                parts.append(f"[tool_result] {str(r)[:600]}")
        text = "\n".join(p for p in parts if p)
    else:
        text = ""
    text = text.strip()
    return f"### {role}\n{text}\n" if text else ""

out = [t for t in (flatten(r) for r in rows[-200:]) if t]
print("\n".join(out))
PY
```

Do **not** quote raw turns into the handoff file — synthesize.

### The seven sections (fixed order)

1. **`## Goal`** — one paragraph. What we're trying to accomplish overall.
2. **`## State`** — bulleted facts derivable from git/PR state: commits made (with SHAs or short messages), PRs opened (with numbers), files touched, services configured. Keep terse; don't re-narrate.
3. **`## In-flight reasoning`** — the load-bearing section. Hypotheses tried, what worked, what didn't, **why** options were ruled out. This is the synthesis layer that no other system captures.
4. **`## Open questions / blockers`** — bulleted; each item names what's needed to resolve it.
5. **`## Next step`** — exact next action. The first thing the new session should do. One paragraph or a short ordered list.
6. **`## Key context`** — files, paths, IDs, commands the next session needs at hand. Cite paths with line ranges (e.g. `src/utils/analytics.ts:120-145`); avoid full file dumps.
7. **`## History`** — managed automatically by this command. Do not write content here yourself.

## Step 5 — Secret scan

After writing the body to `$BODY_PATH` and before the python merge writes the final file, run this scrub-in-place script. It replaces each credential-shaped match with `<redacted>` and prints how many it caught.

```bash
python3 - "$BODY_PATH" <<'PY'
import re, sys, pathlib
patterns = [
    r"(?i)\bpassword\s*[:=]\s*\S+",
    r"(?i)\bsecret\s*[:=]\s*\S+",
    r"(?i)\btoken\s*[:=]\s*\S+",
    r"(?i)\bapi[_-]?key\s*[:=]\s*\S+",
    r"\bBearer\s+[A-Za-z0-9._-]{16,}",
    r"\bpk_(?:live|test)_[A-Za-z0-9]{16,}",
    r"\bsk-(?:proj-|ant-|live-|test-)?[A-Za-z0-9_-]{20,}",
    r"\bghp_[A-Za-z0-9]{30,}",
    r"\bgithub_pat_[A-Za-z0-9_]{40,}",
    r"\bxox[baprs]-[A-Za-z0-9-]{10,}",
    r"\bAKIA[0-9A-Z]{16}\b",            # AWS access key
    r"\bASIA[0-9A-Z]{16}\b",            # AWS temp credential
]
p = pathlib.Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
total = 0
for pat in patterns:
    text, n = re.subn(pat, "<redacted>", text)
    total += n
p.write_text(text, encoding="utf-8")
if total:
    print(f"Note: redacted {total} suspected credential(s) before writing.")
PY
```

The scan operates on the body file, not the final assembled output, because the python merge step wraps `$BODY_PATH` content unchanged into the file. Frontmatter values are populated from shell-controlled variables and don't need scanning.

## Step 6 — Write the handoff file (idempotent)

If `$TARGET` already exists, preserve `created` and the `## History` section and update everything else. Otherwise create fresh.

```bash
NOW_ISO=$(date -u +%Y-%m-%dT%H:%M:%SZ)
ORIGIN_SESSION_ID="${CLAUDE_CODE_SESSION_ID:-unknown}"
ORIGIN_CWD="$PWD"
BRANCH=$(git -C "$PROJECT_ROOT" branch --show-current 2>/dev/null || echo "")
WORKTREE=""
if [ "$PROJECT_ROOT" != "$PWD" ] && [[ "$PWD" == *"/.worktrees/"* || "$PWD" == *".worktrees/"* ]]; then
  WORKTREE="$PWD"
fi
```

First write the assembled sections 1-6 to a tempfile (without the `## History` header — that's appended automatically):

```bash
BODY_PATH=$(mktemp -t handoff-body.XXXXXX)
cat > "$BODY_PATH" <<'BODY'
## Goal

<one paragraph>

## State

- <bullet>

## In-flight reasoning

<paragraphs / bullets>

## Open questions / blockers

- <bullet>

## Next step

<one paragraph or short ordered list>

## Key context

- <pointers>
BODY
```

Then run this Python helper to merge frontmatter and history:

```bash
python3 - \
  "$TARGET" \
  "$NOW_ISO" \
  "$BRANCH" \
  "$WORKTREE" \
  "$ORIGIN_SESSION_ID" \
  "$ORIGIN_CWD" \
  "$SCOPE_TYPE" \
  "$TRACKER_ID" \
  "$SESSION_NAME" \
  "$TITLE" \
  "$BODY_PATH" <<'PY'
import os, re, sys, pathlib

(
    target, now, branch, worktree, session_id, cwd,
    scope_type, tracker_id, session_name, title, body_path,
) = sys.argv[1:12]

body = pathlib.Path(body_path).read_text(encoding="utf-8").rstrip() + "\n"

existing_created = now
existing_history = ""
status = "open"
if os.path.exists(target):
    raw = pathlib.Path(target).read_text(encoding="utf-8")
    m = re.match(r"^---\n(.*?)\n---\n", raw, re.DOTALL)
    if m:
        for line in m.group(1).splitlines():
            if line.startswith("created:"):
                existing_created = line.split(":", 1)[1].strip()
    h = re.search(r"\n## History\n(.*)$", raw, re.DOTALL)
    if h:
        existing_history = h.group(1).lstrip("\n").rstrip() + "\n"

frontmatter = (
    "---\n"
    f"title: {title}\n"
    f"scope_type: {scope_type}\n"
    f"tracker: {tracker_id or 'null'}\n"
    f"session_name: {session_name}\n"
    f"created: {existing_created}\n"
    f"updated: {now}\n"
    f"origin_session_id: {session_id}\n"
    f"origin_cwd: {cwd}\n"
    f"branch: {branch}\n"
    f"worktree: {worktree or 'null'}\n"
    f"status: {status}\n"
    "---\n\n"
)

history_section = "## History\n\n"
if existing_history:
    history_section += existing_history
history_section += f"- [{now}] handoff written\n"

pathlib.Path(target).write_text(
    frontmatter + body + "\n" + history_section,
    encoding="utf-8",
)
print(f"Wrote handoff: {target}")
PY

rm -f "$BODY_PATH"
```

## Step 7 — Confirm + handoff

After writing:

1. Print: `Handoff saved: <relative-path>` (relative to `$PROJECT_ROOT`).
2. Print a one-line summary of the goal + next step.
3. Tell the user how to resume:
   - Same machine, fresh session: run `/crew:session-pickup` (loads most recent) or `/crew:session-pickup <id-or-slug>`.
   - Other machine: `git pull` first (and note the file is uncommitted unless they committed it).
4. **Do not auto-commit.** Handoffs travel through PRs only when load-bearing for the feature; the user decides when (or if) to commit.

## Notes

- **Scope is one-handoff-per-scope.** Re-running this command against the same scope overwrites the file; `created` and `## History` are preserved.
- **The file is local and uncommitted by default,** so it does not survive the machine going away. That is the deliberate split with `/crew:handoff` — anything that must survive a reclaimed session belongs on the issue.
- **Cleanup.** Delete when the work lands: `/crew:session-handoff --done`, or `git rm` the file as part of the completion commit so the merge becomes its tombstone.
- **If the repo has session hooks that park uncommitted files** (a stop hook that stashes dirty state into a drift worktree, or a sweep that commits stray docs), exempt `docs/handoffs/` from them. A parked handoff is invisible to `/crew:session-pickup`, which is the one way this file silently goes missing.
