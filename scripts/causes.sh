#!/usr/bin/env bash
# What /coordinator:causes folds: the extra-turn entries numbered past the watermark of the cause summary, whole.
# Read-only.
#   causes.sh [<logs>]   empty: ORCHESTRATOR_LOGS, else the default, applies
# Prints `turns: <path> · <n> entries`, `causes: <path> · processed through X-NNN` (or `none yet`), then `new: <n>`
# and each new entry.
set -euo pipefail

. "$(dirname "$0")/dirs.sh"
logs="$(resolve_dir "${1-}" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
turns="$logs/extra-turns.md"
causes="$logs/extra-turn-causes.md"

if [ ! -f "$turns" ]; then
  echo "turns: none at $turns"
  echo "new: none"
  exit 0
fi
echo "turns: $turns · $(grep -cE '^## X-[0-9]+ ' "$turns" || true) entries"

seen="$(grep -m1 -oE '^processed-through: X-[0-9]+' "$causes" 2>/dev/null | grep -oE '[0-9]+$' || true)"
if [ -n "$seen" ]; then
  echo "causes: $causes · processed through X-$seen"
else
  echo "causes: $causes · none yet"
fi

new="$(awk -v seen="${seen:-0}" '
  /^## X-[0-9]+ / { on = substr($2, 3) + 0 > seen + 0 }
  on' "$turns")"
if [ -z "$new" ]; then
  echo "new: none"
else
  echo "new: $(printf '%s\n' "$new" | grep -cE '^## X-[0-9]+ ')"
  printf '%s\n' "$new"
fi
