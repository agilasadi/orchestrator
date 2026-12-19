#!/usr/bin/env bash
# Appends one /coordinator:tell entry to today's inbox in the logs folder and names the coordinator session to
# message, when today's log says one is running. Append-only: earlier entries are never touched.
#   tell.sh <logs> <session> "<working name> (<id>)" [<entry file>]   the entry lines on stdin when no file is given
# <logs> may be empty: ORCHESTRATOR_LOGS, else the default, applies. ORCHESTRATOR_DATE sets today.
# Prints `inbox: <path>`, then `coordinator: <name> [ref]` (the [ref] when the log has one) or `coordinator: none`,
# then, while today's log is open, `day title: Day · <Wed 16 Dec>`, the start of the title the band renames the day
# session to: hooks/session-title.ts writes the same, and no test holds the two together.
set -euo pipefail

. "$(dirname "$0")/dirs.sh"
usage='usage: tell.sh <logs> <session> "<working name> (<id>)" [<entry file>]'
[ $# -ge 3 ] || { echo "$usage" >&2; exit 2; }
logs="$(resolve_dir "$1" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
session="${2:?$usage}"
name="${3:?$usage}"
today="${ORCHESTRATOR_DATE:-$(date +%F)}"
inbox="$logs/$today-inbox.md"
log="$logs/$today.md"

entry="$(cat "${4:-/dev/stdin}")"
[ -n "$entry" ] || { echo "tell.sh: empty entry" >&2; exit 1; }

mkdir -p "$logs"
[ -f "$inbox" ] || echo "# Coordinator inbox $today · appended by /coordinator:tell, folded into $today.md by" \
  "/coordinator:start" > "$inbox"
{
  printf '\n## %s · %s · %s\n' "$(date +%H:%M)" "$session" "$name"
  printf '%s\n' "$entry"
} >> "$inbox"

coordinator="$(grep -m1 -E '^Session: ' "$log" 2>/dev/null \
  | sed -E 's/^Session: //; s/ \([^()]*SendMessage this name\).*$//; s/ · Inbox read through .*$//' || true)"
stamp="$(grep -m1 -E '^Updated [0-9:]+' "$log" 2>/dev/null || true)"
closed=""
case "$stamp" in
  *'closed by'* | *'handed off'*) coordinator="" closed=1 ;;
esac

echo "inbox: $inbox"
echo "coordinator: ${coordinator:-none}"
[ -n "$closed" ] || [ ! -f "$log" ] || LC_ALL=C perl -MPOSIX=strftime -e 'my ($y, $m, $d) = split /-/, $ARGV[0];
  (my $day = strftime("%a %e %b", 0, 0, 12, $d, $m - 1, $y - 1900)) =~ s/ +/ /g; print "day title: Day · $day\n"' \
  "$today"
