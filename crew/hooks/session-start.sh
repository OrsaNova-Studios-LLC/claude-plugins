#!/usr/bin/env bash
# Inject the portable operating model into every session's context at start.
# This is how the plugin carries always-on prose governance (plugins ship code,
# not memory, so a SessionStart hook is the vehicle). Emits SessionStart
# additionalContext as JSON on stdout.
#
# NOTE: validate the additionalContext field/shape against the current hooks
# spec on first install (smoke-test: start a session, confirm the rules appear
# in context). If the shape has drifted, adjust the JSON below.
set -euo pipefail

RULES="${CLAUDE_PLUGIN_ROOT:-.}/rules/operating-model.md"
[ -f "$RULES" ] || exit 0

if command -v node >/dev/null 2>&1; then
  node -e 'const fs=require("fs");const c=fs.readFileSync(process.argv[1],"utf8");process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:c}}))' "$RULES"
elif command -v jq >/dev/null 2>&1; then
  jq -Rs '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:.}}' "$RULES"
else
  # Last resort: plain stdout (added to context on hosts that append hook output).
  cat "$RULES"
fi
