#!/usr/bin/env bash
#   open-log.sh [<workspace> [<logs>]]   either may be empty: its environment variable, else the default, applies
set -euo pipefail

here="$(dirname "$0")"
. "$here/dirs.sh"
workspace="$(resolve_dir "${1-}" "${ORCHESTRATOR_WORKSPACE:-}" "$PWD")"
logs="$(resolve_dir "${2-}" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
root="$(cd "$here/.." && pwd)"
builds="$(resolve_dir "${ORCHESTRATOR_BUILDS:-}" "" "$logs/builds")"
refs="$(refs_dir "$logs")"
templates="$logs/templates"
work="$logs/work"
notes="$(notes_dir "$logs")"
template="$root/assets/log-template.md"
today="$(date +%F)"
log="$logs/$today.md"
inbox="$logs/$today-inbox.md"
CLOSED='^Updated [0-9:]+ · closed by /(coordinator:end|end-orchestration)'

current_state() {
  awk '/^## /{ show = ($0 ~ /^## Current state/) } show' "$1"
}

entries_since() {
  awk -v since="$2" '/^## /{ show = ($0 ~ /^## [0-9][0-9]:[0-9][0-9] · /) && substr($0, 4, 5) >= since } show' "$1"
}

read_through() { grep -m1 -oE 'Inbox read through [0-9:]+' "$1" | grep -oE '[0-9:]+$' || true; }

inbox_entries() {
  local since
  [ -f "$inbox" ] || { echo "inbox: none today"; return 0; }
  since="$(read_through "$1")"
  echo "inbox: $inbox · entries from ${since:-the start} (fold each heading not yet in the log)"
  entries_since "$inbox" "${since:-00:00}"
}

earlier_inboxes() {
  local previous="${1-}" previous_day="" file day since entries
  [ -z "$previous" ] || previous_day="$(basename "$previous" .md)"
  for file in "$logs"/????-??-??-inbox.md; do
    [ -f "$file" ] || continue
    day="$(basename "$file" -inbox.md)"
    [[ $day < $today ]] && ! [[ $day < $previous_day ]] || continue
    since=00:00
    if [ "$day" = "$previous_day" ]; then
      since="$(grep -m1 -E '^Updated [0-9:]+ · (closed by|handed off)' "$previous" | grep -oE '[0-9]{2}:[0-9]{2}' \
        | head -1 || true)"
      [ -n "$since" ] || since="$(read_through "$previous")"
    fi
    entries="$(entries_since "$file" "${since:-00:00}")"
    [ -n "$entries" ] || continue
    echo "inbox: $file · entries from ${since:-00:00}, never taken that day (fold each heading not yet in a log)"
    printf '%s\n' "$entries"
  done
}

closed_line() {
  local written closed handed
  written="$(date -r "$1" '+%Y-%m-%d %H:%M')"
  closed="$(grep -m1 -E "$CLOSED" "$1" \
    | grep -oE '[0-9]{2}:[0-9]{2}' | head -1 || true)"
  handed="$(grep -m1 -E '^Updated [0-9:]+ · handed off' "$1" \
    | grep -oE '[0-9]{2}:[0-9]{2}' | head -1 || true)"
  if [ -n "$closed" ]; then
    echo "closed $closed by /coordinator:end · last written $written"
  elif [ -n "$handed" ]; then
    echo "handed off $handed · last written $written"
  else
    echo "NOT closed · last written $written"
  fi
}

mkdir -p "$logs" "$refs" "$templates" "$work" "$notes"
for kind in "$root"/assets/ref-templates/*.md; do
  [ -e "$templates/$(basename "$kind")" ] || cp "$kind" "$templates/"
done
echo "workspace: $workspace"
echo "refs: $refs"
echo "templates: $templates"
echo "work: $work"
echo "notes: $notes"
echo "topics: $refs/topics.md"
loose="$(find "$refs" -mindepth 1 -maxdepth 1 -name '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*' | wc -l | tr -d ' ')"
if [ "$loose" != 0 ]; then
  moves="$work/$today-refs-folders.txt"
  if bash "$here/refs-folders.sh" "$log" > "$moves" 2>&1; then
    echo "refs: moved $loose dated files into their kind folders · $(grep -m1 '^links: ' "$moves")"
    echo "refs moves: $moves, old path → new, for a path written by hand in the log or a brief"
  else
    echo "refs: $loose dated files left outside the kind folders: $(tail -n 1 "$moves")"
  fi
fi
# Every start: a file is written only when its text changed, a topic's file from before pages gives its notes
# ("split:"), and a page changed by hand is copied beside them ("page:").
bash "$here/topics.sh" "$log" render | grep -E '^(split|page): ' || true
[ -z "${ORCHESTRATOR_RELEASE_REPO:-}" ] || bash "$here/topics.sh" "$log" releases "$ORCHESTRATOR_RELEASE_REPO" || true
shown=""

if [ -f "$log" ]; then
  echo "log: $log (existing) · $(closed_line "$log")"
  current_state "$log"
  inbox_entries "$log"
  shown="$log"
else
  previous="$(ls "$logs"/????-??-??.md 2>/dev/null | tail -n 1 || true)"
  sed -e "s/{{DATE}}/$today/" -e "s/{{TIME}}/$(date +%H:%M)/" -e "s|{{RULES}}|$root/agents/coordinator.md|" \
    "$template" > "$log"
  echo "log: $log (new)"
  inbox_entries "$log"
  earlier_inboxes "$previous"
  if [ -n "$previous" ]; then
    echo "previous: $previous · $(closed_line "$previous")"
    current_state "$previous"
    shown="$previous"
  fi
fi

if [ -n "$shown" ]; then
  echo
  bash "$here/pickup.sh" "$shown" "$log" "$builds"
  echo
  bash "$here/waiting.sh" "$shown"
fi
echo
bash "$here/clean-worktrees.sh" --workspace "$workspace"
echo
bash "$here/machine-state.sh" "$workspace" "$logs" ${shown:+--log "$shown"}
echo
bash "$here/additions.sh" "$logs" start
