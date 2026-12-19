#!/usr/bin/env bash
# The pickup's reminders, from the Current state open-log.sh shows. Writes only the goals: when the shown log is an
# earlier day's, goals.sh carries its goals into today's (a `goals` line says how many).
#   pickup.sh <shown log> <log of today> [<builds folder>]
# `next` lines: the Next of that state, each to become a goal or a "Dropped" line. `carry` lines: the Carry over
# rows whose Needs you cell is filled and whose task has no goal today, each to become a `needs you` goal (a goal
# that exists keeps the row off the list, so nothing that needs the user leaves the band). `next task`: the number the
# next task entry of the log of today takes. `due` lines: lines of that state, and of the build manifests, naming
# the date of today or tomorrow (2026-10-23, 23 Oct, Oct 23) or the word "tomorrow"; a date inside a file name, or
# stamped as switched, from, since, updated, closed, written, merged, pushed or created, does not count. A
# warning when that state passes 30 lines.
# ORCHESTRATOR_DATE sets today.
set -uo pipefail

here="$(dirname "$0")"
usage='usage: pickup.sh <shown log> <log of today> [<builds folder>]'
shown="${1:?$usage}"
log="${2:?$usage}"
builds="${3-}"
MAX_LINES=30
STAMPED='([Ss]witched|[Ff]rom|[Ss]ince|[Uu]pdated|[Cc]losed|[Ww]ritten|[Mm]erged|[Pp]ushed|[Cc]reated)( (on|in|at))? '
STAMPED+='[0-9]{4}-[0-9]{2}-[0-9]{2}'
today="${ORCHESTRATOR_DATE:-$(date +%F)}"

next_day() { date -j -v+1d -f %F "$1" +%F 2>/dev/null || date -d "$1 + 1 day" +%F; }
day_form() {  # <date> <format>
  date -j -f %F "$1" "+$2" 2>/dev/null || date -d "$1" "+$2"
}
tomorrow="$(next_day "$today")"

state="$(awk '/^## /{ cs = ($0 ~ /^## Current state/); next } cs' "$shown")"

[ "$shown" = "$log" ] || bash "$here/goals.sh" "$log" carry "$shown" 2>&1

next="$(printf '%s\n' "$state" | awk '/^\*\*/ { n = ($0 ~ /^\*\*Next\*\*/); next } n && /^- / && !/^- none( |$)/')"
echo "next: $(printf '%s' "$next" | grep -c .) lines under Next in $(basename "$shown") (each becomes a goal, or" \
  "\"Dropped: <line>\" in the reply)"
[ -z "$next" ] || printf '%s\n' "$next"

goals_file="${log%.md}.goals.tsv"
has_goal() {  # <name>
  [ -f "$goals_file" ] && awk -F'\t' -v name="$1" 'NR > 1 && $1 == name { found = 1 } END { exit !found }' "$goals_file"
}
carry=''
while IFS=$'\t' read -r task cell; do
  [ -n "$task" ] || continue
  name="${task% (*}"
  has_goal "$name" || carry+="- $task · needs you: $cell"$'\n'
done < <(printf '%s\n' "$state" | awk -F'|' '
  /^\*\*/ { c = ($0 ~ /^\*\*Carry over\*\*/); next }
  c && /^\| / && $2 !~ /^ *Task *$/ && $2 !~ /^ *-+ *$/ {
    task = $2; cell = $4
    gsub(/^ +| +$/, "", task); gsub(/^ +| +$/, "", cell)
    if (cell != "" && cell != "—" && cell != "-") print task "\t" cell
  }')
echo "carry: $(printf '%s' "$carry" | grep -c .) Carry over rows waiting on you with no goal (each becomes a needs" \
  "you goal)"
[ -z "$carry" ] || printf '%s' "$carry"

last="$(grep -oE '^### T[0-9]+' "$log" 2>/dev/null | grep -oE '[0-9]+' | sort -n | tail -1)"
echo "next task: T$(( ${last:-0} + 1 ))"

# due_in <label>: the lines on stdin that name today or tomorrow, each led by the label
due_in() {
  awk -v label="$1" -v d1="$today" -v d2="$tomorrow" \
    -v n1="$(( 10#$(day_form "$today" %d) ))" -v n2="$(( 10#$(day_form "$tomorrow" %d) ))" \
    -v m1="$(day_form "$today" %b)" -v m2="$(day_form "$tomorrow" %b)" \
    -v f1="$(day_form "$today" %B)" -v f2="$(day_form "$tomorrow" %B)" -v stamped="$STAMPED" '
    function names(text, d, n, m, f) {
      return text ~ ("(^|[^0-9A-Za-z._/-])" d) || text ~ ("(^|[^0-9])" n " (" m "|" f ")([^a-z]|$)") ||
        text ~ ("(" m "|" f ") " n "([^0-9]|$)")
    }
    {
      text = $0
      gsub(stamped, "", text)
      if (names(text, d1, n1, m1, f1) || names(text, d2, n2, m2, f2) || text ~ /[Tt]omorrow/)
        print "- " label ": " $0
    }'
}

due="$(printf '%s\n' "$state" | due_in "$(basename "$shown")")"
if [ -n "$builds" ] && [ -d "$builds" ]; then
  for manifest in "$builds"/*.md; do
    [ -f "$manifest" ] && [ "$(basename "$manifest")" != README.md ] || continue
    found="$(due_in "$(basename "$manifest")" < "$manifest")"
    [ -z "$found" ] || due+="${due:+$'\n'}$found"
  done
fi
echo "due: $(printf '%s' "$due" | grep -c .) lines name today ($today) or tomorrow ($tomorrow)" \
  "(open the reply with them)"
[ -z "$due" ] || printf '%s\n' "$due" | cut -c1-240

size="$(printf '%s\n' "$state" | grep -c '[^[:space:]]')"
[ "$size" -le "$MAX_LINES" ] \
  || echo "warning: Current state is $size lines, past $MAX_LINES: fold it at the next write (Log)"
exit 0
