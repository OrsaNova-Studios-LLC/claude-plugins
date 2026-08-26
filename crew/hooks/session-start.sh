#!/usr/bin/env bash
# Inject the portable operating model into every session's context at start.
# This is how the plugin carries always-on prose governance (plugins ship code,
# not memory, so a SessionStart hook is the vehicle). Emits SessionStart
# additionalContext as JSON on stdout.
#
# Both rule files go in, concatenated: operating-model.md points the reader at
# cloud-to-local-dispatch.md by name, so injecting only the first leaves a
# session pointed at a file it has no way to open.
#
# NOTE: validate the additionalContext field/shape against the current hooks
# spec on first install (smoke-test: start a session, confirm the rules appear
# in context). If the shape has drifted, adjust the JSON below.
set -euo pipefail

RULES_DIR="${CLAUDE_PLUGIN_ROOT:-.}/rules"

# Order matters: the operating model first, then the playbook it references.
RULE_FILES=(
  "$RULES_DIR/operating-model.md"
  "$RULES_DIR/cloud-to-local-dispatch.md"
)

# Keep only the files that exist; a missing one is skipped, not fatal.
PRESENT=()
for f in "${RULE_FILES[@]}"; do
  [ -f "$f" ] && PRESENT+=("$f")
done
[ "${#PRESENT[@]}" -gt 0 ] || exit 0

BUNDLE=$(mktemp)
trap 'rm -f "$BUNDLE"' EXIT
first=1
for f in "${PRESENT[@]}"; do
  if [ "$first" -eq 0 ]; then
    printf '\n---\n\n' >>"$BUNDLE"
  fi
  cat "$f" >>"$BUNDLE"
  first=0
done

if command -v node >/dev/null 2>&1; then
  node -e 'const fs=require("fs");const c=fs.readFileSync(process.argv[1],"utf8");process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:c}}))' "$BUNDLE"
elif command -v jq >/dev/null 2>&1; then
  jq -Rs '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:.}}' "$BUNDLE"
else
  # Last resort: plain stdout (added to context on hosts that append hook output).
  cat "$BUNDLE"
fi
