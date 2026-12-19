#!/usr/bin/env bash
# The user's own part of one of this plugin's commands: <additions folder>/<command>.md, printed whole after a line
# naming it, or a line saying there is none. The folder is ORCHESTRATOR_ADDITIONS, else <logs>/additions.
#   additions.sh <logs> <command>   <logs> may be empty: ORCHESTRATOR_LOGS, else the default, applies
set -euo pipefail

. "$(dirname "$0")/dirs.sh"
usage='usage: additions.sh <logs> <command>'
[ $# -eq 2 ] || { echo "$usage" >&2; exit 2; }
logs="$(resolve_dir "$1" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
file="$(additions_dir "$logs")/$2.md"

if [ -s "$file" ]; then
  echo "additions: $file · the user's own part of /coordinator:$2, binding like its text"
  cat "$file"
else
  echo "additions: none at $file"
fi
