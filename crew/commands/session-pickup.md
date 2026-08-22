---
allowed-tools: Bash, Read, Edit
description: Resume a paused session from a docs/handoffs/<scope>.md file — loads the goal, in-flight reasoning, and next step, then renames the terminal
argument-hint: "[--list | <id-or-slug>]"
---

# Session Pickup

Resume a session that was paused with `/crew:session-handoff`. Reads the handoff file, primes the conversation with the goal + next step, renames tmux/iTerm to the session name, and updates the file's status.

## Input: $ARGUMENTS

- **No argument** → load the most recently updated handoff in `docs/handoffs/`.
- **`--list`** → print a table of available handoffs sorted by `updated` desc, then exit.
- **`<id-or-slug>`** → load the handoff whose filename matches. Tries exact stem match first (e.g. `issue-742` matches `issue-742-foo.md`, `868jga289` matches `868jga289-foo.md`), then prefix match against the stem.

## Step 1 — Resolve project root + collect handoff dirs

Handoffs can live in more than one place:

1. **Main repo's `docs/handoffs/`** — the happy path (committed or uncommitted on the default branch).
2. **A feature-branch worktree's `docs/handoffs/`** — when the handoff was written from a task worktree.
3. **A parked/drift worktree's `docs/handoffs/`** — if the repo runs a stop hook that auto-stashes uncommitted files when a session ends dirty, a handoff written from the default branch with no commit lands there, NOT in the main tree.

Search all of them; on duplicates, pick newest mtime.

```bash
PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || echo "")
if [ -z "$PROJECT_ROOT" ]; then
  echo "/session-pickup: not in a git repo. Aborting." >&2
  exit 1
fi

# Build a newline-delimited list of every docs/handoffs/ dir across
# the main checkout + every linked worktree.
HANDOFF_DIRS=$(
  {
    echo "$PROJECT_ROOT/docs/handoffs"
    git worktree list --porcelain 2>/dev/null \
      | awk '/^worktree /{print $2"/docs/handoffs"}'
  } | awk '!seen[$0]++'
)

# Keep only dirs that exist and contain at least one *.md (besides .gitkeep).
EXISTING_DIRS=""
while IFS= read -r d; do
  [ -z "$d" ] && continue
  [ -d "$d" ] || continue
  if ls -A "$d" 2>/dev/null | grep -qv '^\.gitkeep$'; then
    EXISTING_DIRS="${EXISTING_DIRS}${d}"$'\n'
  fi
done <<< "$HANDOFF_DIRS"

if [ -z "$EXISTING_DIRS" ]; then
  echo "/session-pickup: no handoffs found in main or any worktree's docs/handoffs/." >&2
  exit 1
fi

# Primary write-back hint — main repo's dir, even if empty.
HANDOFF_DIR="$PROJECT_ROOT/docs/handoffs"
```

## Step 2 — Resolve the target file

All three modes search every dir in `$EXISTING_DIRS`. When the same filename appears in multiple dirs (e.g. main has a stale copy and a parked worktree has a newer copy), the **newest mtime wins**.

### `--list` mode

If `$ARGUMENTS` is `--list`:

```bash
python3 - "$PROJECT_ROOT" "$EXISTING_DIRS" <<'PY'
import os, re, sys, pathlib
project_root = pathlib.Path(sys.argv[1]).resolve()
dirs = [pathlib.Path(d).resolve() for d in sys.argv[2].splitlines() if d.strip()]
# basename → (path, mtime, meta) — keep newest by mtime on duplicate basenames
seen = {}
for d in dirs:
    for f in d.glob("*.md"):
        if f.name == ".gitkeep":
            continue
        mtime = f.stat().st_mtime
        prev = seen.get(f.name)
        if prev and prev[1] >= mtime:
            continue
        raw = f.read_text(encoding="utf-8", errors="replace")
        fm = re.match(r"^---\n(.*?)\n---", raw, re.DOTALL)
        meta = {}
        if fm:
            for line in fm.group(1).splitlines():
                if ":" in line:
                    k, v = line.split(":", 1)
                    meta[k.strip()] = v.strip()
        seen[f.name] = (f, mtime, meta)

def loc_label(p: pathlib.Path) -> str:
    # p = .../<worktree-root>/docs/handoffs/<file>.md
    # strip three levels: file → handoffs → docs → worktree root
    wt_root = p.parent.parent.parent
    if wt_root == project_root:
        return "main"
    try:
        rel = wt_root.relative_to(project_root)
        return f"wt:{rel}"
    except ValueError:
        return str(wt_root)

rows = [
    {
        "file": name,
        "status": m.get("status", "?"),
        "updated": m.get("updated", "?"),
        "title": m.get("title", "(untitled)"),
        "loc": loc_label(p),
    }
    for name, (p, _mt, m) in seen.items()
]
rows.sort(key=lambda r: r["updated"], reverse=True)
print(f"{'FILE':<40}  {'STATUS':<8}  {'UPDATED':<22}  {'LOC':<32}  TITLE")
for r in rows:
    print(f"{r['file']:<40}  {r['status']:<8}  {r['updated']:<22}  {r['loc']:<32}  {r['title']}")
PY
exit 0
```

### Most-recent mode (no argument)

```bash
TARGET=$(
  while IFS= read -r d; do
    [ -z "$d" ] && continue
    find "$d" -maxdepth 1 -type f -name "*.md" ! -name ".gitkeep" -print0 2>/dev/null
  done <<< "$EXISTING_DIRS" \
    | xargs -0 ls -t 2>/dev/null \
    | head -1
)
```

### Explicit `<id-or-slug>` mode

Slash-command args arrive in `$ARGUMENTS`, not `$1`. Read it carefully — empty `$ARGUMENTS` means most-recent mode, not "match everything."

```bash
ARG="$ARGUMENTS"
if [ -z "${ARG// /}" ]; then
  echo "/session-pickup: empty argument passed to explicit mode (internal bug)." >&2
  exit 1
fi

# Helper: find <name-pattern> across every dir in $EXISTING_DIRS, newline-delimited.
search_dirs() {
  local pat="$1"
  while IFS= read -r d; do
    [ -z "$d" ] && continue
    find "$d" -maxdepth 1 -type f -name "$pat" 2>/dev/null
  done <<< "$EXISTING_DIRS"
}

# Helper: dedupe by basename, keeping newest mtime per basename.
# Uses python3 -c (NOT a heredoc) so stdin remains the piped input from search_dirs.
dedupe_newest() {
  python3 -c '
import sys, os
seen = {}
for line in sys.stdin:
    p = line.strip()
    if not p:
        continue
    name = os.path.basename(p)
    try:
        mt = os.path.getmtime(p)
    except OSError:
        continue
    prev = seen.get(name)
    if prev is None or prev[1] < mt:
        seen[name] = (p, mt)
for p, _ in seen.values():
    print(p)
'
}

TARGET=""

# 1. Exact stem match (filename == "${ARG}.md"). Newest wins on dup.
EXACT=$(search_dirs "${ARG}.md" | dedupe_newest | head -1)
[ -n "$EXACT" ] && TARGET="$EXACT"

# 2. Exact tracker-prefix match (e.g. issue-742 → issue-742-*.md, 868jga289 → 868jga289-*.md).
if [ -z "$TARGET" ]; then
  PREFIXED=$(search_dirs "${ARG}-*.md" | dedupe_newest)
  COUNT=$(printf "%s\n" "$PREFIXED" | grep -c . || true)
  if [ "$COUNT" = "1" ]; then
    TARGET="$PREFIXED"
  elif [ "$COUNT" -gt "1" ]; then
    echo "/session-pickup: multiple handoffs match prefix '${ARG}-':" >&2
    printf "%s\n" "$PREFIXED" | sed 's|^|  |' >&2
    echo "Pass an unambiguous id-or-slug." >&2
    exit 1
  fi
fi

# 3. Loose prefix match against any filename.
if [ -z "$TARGET" ]; then
  LOOSE=$(search_dirs "${ARG}*.md" | dedupe_newest)
  COUNT=$(printf "%s\n" "$LOOSE" | grep -c . || true)
  if [ "$COUNT" = "1" ]; then
    TARGET="$LOOSE"
  elif [ "$COUNT" -gt "1" ]; then
    echo "/session-pickup: multiple handoffs match '$ARG':" >&2
    printf "%s\n" "$LOOSE" | sed 's|^|  |' >&2
    echo "Pass an unambiguous id-or-slug." >&2
    exit 1
  fi
fi

if [ -z "$TARGET" ]; then
  echo "/session-pickup: no handoff matches '$ARG' in any worktree's docs/handoffs/." >&2
  exit 1
fi
```

## Step 3 — Read frontmatter + body

Use the Read tool to read `$TARGET` end-to-end. Extract from frontmatter:
- `title`
- `session_name`
- `tracker` (fall back to a `clickup:` key — files written by the pre-plugin command use that name)
- `branch`
- `worktree`
- `status`

Extract the seven sections from the body. Confirm at minimum that `## Goal` and `## Next step` are present; warn if either is missing (a malformed handoff is still loadable, but the user should know).

## Step 3.5 — Freshness check

A handoff can grow stale between write and pickup — another session may have finished the work, a PR may have already shipped the in-flight change, or files described as "uncommitted" may now be on the default branch. Detect this before printing the seed so the user isn't told to do work that's already done.

Run three checks against the frontmatter and `## State` body:

```bash
PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
DEFAULT_BRANCH=$(git -C "$PROJECT_ROOT" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"

# 1. Worktree existence — if frontmatter `worktree:` is non-null, does it exist on disk?
WORKTREE_GONE=""
if [ -n "$WORKTREE" ] && [ "$WORKTREE" != "null" ] && [ ! -d "$WORKTREE" ]; then
  WORKTREE_GONE=1
fi

# 2. Branch existence — does the `branch:` ref still resolve?
BRANCH_GONE=""
if [ -n "$BRANCH" ] && [ "$BRANCH" != "null" ]; then
  if ! git -C "$PROJECT_ROOT" rev-parse --verify "$BRANCH" >/dev/null 2>&1 \
     && ! git -C "$PROJECT_ROOT" rev-parse --verify "origin/$BRANCH" >/dev/null 2>&1; then
    BRANCH_GONE=1
  fi
fi

# 3. Recent merge signal — grep last 14 days of the default branch for the tracker id.
RECENT_MERGE=""
if [ -n "$TRACKER" ] && [ "$TRACKER" != "null" ]; then
  # For GitHub scopes the id is stored as `issue-742`; the commit trailer says `#742`.
  GREP_ID="${TRACKER#issue-}"
  [ "$GREP_ID" != "$TRACKER" ] && GREP_ID="#${GREP_ID}"
  RECENT_MERGE=$(git -C "$PROJECT_ROOT" log "origin/$DEFAULT_BRANCH" --since=14.days --oneline --grep="$GREP_ID" 2>/dev/null | head -3)
fi
```

If any of `WORKTREE_GONE`, `BRANCH_GONE`, or `RECENT_MERGE` is set, prepend a `⚠️  Handoff may be stale` block to Step 5's output, BEFORE the goal/next-step seed:

```
⚠️  Handoff may be stale:
   - worktree path no longer exists: <path>            (if WORKTREE_GONE)
   - branch ref gone (locally and on origin): <branch> (if BRANCH_GONE)
   - recent default-branch commits referencing <tracker>:
       <sha> <subject>
       ...                                              (if RECENT_MERGE non-empty)

Verify the "next step" is still applicable before acting.
```

Do NOT block the pickup — just surface the signal. The user may still want to resume (e.g. a follow-up commit on top of a merged PR, or a brand-new branch with the same plan).

## Step 4 — Rename terminal context

Restore the terminal window name so the session is identifiable again — and so a later `/crew:session-handoff` resolves back to the same scope from the window name.

If the machine has a session-rename helper, use it (it handles tmux, iTerm2, OSC fallback, and Claude Code's banner). Otherwise fall back to setting tmux/OSC directly:

```bash
RENAMER="$HOME/.claude/hooks/rename-session.sh"
if [ -x "$RENAMER" ]; then
  "$RENAMER" "$SESSION_NAME" || true
elif [ -n "$SESSION_NAME" ]; then
  tmux rename-window "$SESSION_NAME" 2>/dev/null || true
  printf '\033]0;%s\007' "$SESSION_NAME" 2>/dev/null || true
fi
```

In a cloud session there is no terminal to rename; skip this step silently rather than reporting a failure.

If the handoff was created in a worktree (`worktree:` is non-null) and the user is **not** currently in that worktree, suggest the `cd`:

```bash
if [ -n "$WORKTREE" ] && [ "$WORKTREE" != "null" ] && [ "$PWD" != "$WORKTREE" ]; then
  if [ -d "$WORKTREE" ]; then
    echo "Note: original handoff was in $WORKTREE — consider 'cd $WORKTREE' before continuing."
  else
    echo "Note: original handoff worktree was $WORKTREE (no longer exists on this machine)."
  fi
fi
```

Do not auto-`cd`; the parent shell can't be moved by this command, and changing the agent's `cwd` mid-run is surprising.

## Step 5 — Seed the conversation

Print to the user, in this order:

1. Header: `Resumed: <title>` (one line)
2. Frontmatter facts: `tracker`, `branch`, `worktree`, `created`, `updated`, `status`
3. **If `$TARGET` is NOT under `$PROJECT_ROOT/docs/handoffs/`** — also print `Found in: <path>` so the user knows the handoff lived in a worktree (commonly a parked/drift worktree from the previous session's stop hook). When the on-disk path is such a worktree, mention that explicitly: `Found in parked worktree (auto-stashed by stop hook).`
4. The full `## Goal` paragraph verbatim
5. The full `## Next step` section verbatim
6. A 3-5 bullet summary of `## In-flight reasoning` — the user's mental-model primer

Then list any `## Open questions / blockers` if non-empty.

Reference (do **not** dump verbatim) the `## Key context` section — call out one or two of the most important pointers.

## Step 6 — Update the file

Flip `status` to `resumed` and append a `## History` line. Use the Edit tool against `$TARGET`:

```bash
NOW_ISO=$(date -u +%Y-%m-%dT%H:%M:%SZ)
```

Two surgical edits:
1. Replace the `status:` line in frontmatter:
   - `status: open` → `status: resumed` (or leave `resumed` as `resumed`)
2. Append to the `## History` section:
   - `- [<NOW_ISO>] resumed`

```bash
python3 - "$TARGET" "$NOW_ISO" <<'PY'
import re, sys, pathlib
target, now = sys.argv[1], sys.argv[2]
p = pathlib.Path(target)
raw = p.read_text(encoding="utf-8")
raw = re.sub(r"^status:\s*\S+", "status: resumed", raw, count=1, flags=re.MULTILINE)
if "\n## History" in raw:
    raw = raw.rstrip() + f"\n- [{now}] resumed\n"
else:
    raw = raw.rstrip() + f"\n\n## History\n\n- [{now}] resumed\n"
p.write_text(raw, encoding="utf-8")
PY
```

## Step 7 — Stop and wait

**Do not auto-execute the next step.** The handoff describes what to do; the user decides when to start. State of mind matters: a fresh session resuming complex in-flight work needs a beat to internalize before acting.

End with: `Ready. Next step is queued — say go (or give different direction).`

## Notes

- **Re-verify before acting.** A handoff is a snapshot, not a fact. Before executing the next step, re-check the specific lines/symbols/claims it names against the default branch — that is the stale-state rule in `rules/operating-model.md`, and it applies hardest right here.
- **If the work also has a tracked issue,** read the issue's latest comments too. `/crew:handoff` writes there, and it may be newer than this file.
- **No deletion on pickup.** The file stays in place after pickup so a crashed resume is recoverable. Clean up when the work lands (`/crew:session-handoff --done`, or `git rm` in the completion commit).
- **Pickup is idempotent.** Running it twice in the same session re-prints the seed. The file's `## History` accumulates `resumed` entries — this is correct (every pickup should be logged).
- **`--list` is read-only.** Does not flip status, does not rename terminal.
