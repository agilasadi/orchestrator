#!/usr/bin/env bash
# Lanes: one coordinator per open goal, side by side, plus general (words no goal covers, new goals) and day (the
# morning pickup, /coordinator:end, :handoff, :switch, :causes). The band routes each message to one lane, files it in
# that lane's inbox, <logs>/.lanes/<lane>/inbox/, and starts or reaches the lane's coordinator; this script is the
# part that needs no model. The numbers lanes share (briefs, tasks, questions) are taken here under the logs folder's
# write lock (lock.sh), never counted by a coordinator.
#   lanes.sh <log> route user|tell [--picked <goal>] [--text <words>]
#                                         the lane for a message: the one open topic the words name by title, ticket
#                                         id or PR (#<n>, pull/<n> or its URL), when that topic has its goal; else
#                                         the picked goal while it is open; else general. Words naming a
#                                         /coordinator:<cmd> anywhere are day's. A tell goes by its first line after
#                                         `TELL from`, then by the rest of it, and never to day
#   lanes.sh <log> latest                 each open goal and the last part of its thread the user was shown, the one
#                                         printed last first: "## <goal> · printed HH:MM|not today · <state>: <why>",
#                                         then that part's lines; what pick-lane.sh asks a model to route by
#   lanes.sh <log> inbox add <lane> [--time <epoch ms>]
#                                         the message on stdin into the lane's inbox; prints its file
#   lanes.sh <log> inbox list <lane> [--unsent]
#                                         the lane's messages not done yet, oldest first, a path a line
#   lanes.sh <log> inbox sent <agent> <file>...
#                                         each file delivered to that agent
#   lanes.sh <log> inbox done|back <agent> [<file>...]
#                                         the files delivered to the agent, every one or those named: done (it read
#                                         them), or back in the inbox undelivered (it was stopped or failed); a file
#                                         given back a third time goes to done as <name>.failed, printed
#                                         "dropped: <file>", so one message cannot restart its lane forever
#   lanes.sh <log> inbox waiting          each lane with a message not delivered yet, its name a line
#   lanes.sh <log> send <lane> --text <what it should do>
#                                         a coordinator's message to another lane's inbox; the band delivers it
#   lanes.sh <log> pickup <lane>          what the lane's coordinator reads first: its goal, topic, the topic's page
#                                         (the user's, as topics.sh page prints it) and where its own notes are,
#                                         thread, open questions, workers and every message its coordinators handled
#                                         before, word for word but workers' results; its new messages come in its
#                                         prompt. A goal's lane also gets the state of each PR its goal and its
#                                         notes' TODO link,
#                                         "PR <owner/repo>#<n>: open [(draft)]|MERGED <day> — …|CLOSED <day> — …",
#                                         from gh (ORCHESTRATOR_GH)
# inbox add, sent, done, back and ask are the band's: a coordinator (ORCHESTRATOR_LANE set) is refused them.
#   lanes.sh <log> brief new              the next free <logs>/briefs/<n>.md, created empty; prints its path
#   lanes.sh <log> task add --title <working name (id)> [--line <line>]...
#                                         a Tasks entry, numbered and timed, under the log's ## Tasks; prints T<n>
#   lanes.sh <log> task line T<n> --line <line>...
#                                         lines added at the end of that entry
#   lanes.sh <log> decision add --text <what was decided, by whom>
#                                         a line under Current state's **Decisions**, stamped with lane and time
#   lanes.sh <log> decision product --title <the decision> --quote <the user's words> [--topic <title>]
#                      [--why <their reason>] [--instead <the options not picked>]
#                                         a product decision the user made: one entry D-NNN, numbered across days, in
#                                         the product decisions file, then its line under **Decisions**; the topic,
#                                         the lane's goal when not given, comes with its tickets
#   lanes.sh <log> ask add <lane> --questions <json>
#                                         the band's: the day's next Q number, recorded for the lane; prints Q<n>
#   lanes.sh <log> ask lane Q<n>          the lane that asked it
#   lanes.sh <log> ask answered Q<n>
set -fuo pipefail

TAB=$'\t'
ASKS_HEADER="q${TAB}lane${TAB}time${TAB}state${TAB}questions"
GENERAL=general
DAY_LANE=day
COMMAND_LINE='(^|[[:space:]])/coordinator:'
MAX_DECISION_TITLE_CHARS=100
MAX_PRS=8
GH_SECONDS=5
PR_URL='https://(www\.)?github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+'
DECISIONS_INTRO='# Product decisions

Each entry is a product decision the user made, numbered across days: how the product behaves for the people using
it, what is in or out of scope, or what ships when, with the words that made it. Written by `lanes.sh <log> decision
product`.'

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }
die() { echo "lanes.sh: $*" >&2; exit 1; }

log="${1-}"
command="${2-}"
[ -n "$log" ] && [ -n "$command" ] || { usage >&2; exit 1; }
case "$log" in
  *.md) ;;
  *) die "the first argument is the day's log, <logs>/YYYY-MM-DD.md, as open-log.sh prints it" ;;
esac
shift 2
here="$(dirname "$0")"
. "$here/dirs.sh"
. "$here/lock.sh"
. "$here/lane-scope.sh"
logs="$(dirname "$log")"
lanes_dir="$logs/.lanes"
goals_file="${log%.md}.goals.tsv"
topics_file="$logs/topics.tsv"
asks_file="${log%.md}.asks.tsv"
agents_file="$logs/.agents.tsv"
briefs_dir="$logs/briefs"

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# words <text>: lower case, every run of other characters one space, a space at each end
words() { printf ' %s ' "$(lower "$1" | tr -c 'a-z0-9\n' ' ' | tr -s ' \n' '  ')"; }

slug_of() {
  case "$1" in
    "$GENERAL" | "$DAY_LANE") printf '%s' "$1" ;;
    *) printf 'goal-%s' "$(lower "$1" | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')" ;;
  esac
}

lane_dir() { printf '%s/%s' "$lanes_dir" "$(slug_of "$1")"; }

goal_names() {  # the open goals' names, one a line
  [ -f "$goals_file" ] || return 0
  tail -n +2 "$goals_file" | cut -f1 | grep -v '^$'
}

open_goal() {  # <name>: the open goal's own spelling, any case
  local name
  while IFS= read -r name; do
    [ "$(lower "$name")" != "$(lower "$1")" ] || { printf '%s' "$name"; return 0; }
  done < <(goal_names)
  return 1
}

now_ms() { perl -MTime::HiRes=time -e 'printf "%d", time * 1000'; }

route() {
  local kind="${1-}" picked="" text="" lane
  shift || true
  [ "$kind" = user ] || [ "$kind" = tell ] || die "route takes user or tell"
  while [ $# -gt 0 ]; do
    case "$1" in
      --picked) picked="${2-}"; shift 2 ;;
      --text) text="${2-}"; shift 2 ;;
      *) die "route takes --picked <goal> and --text <words>, not $1" ;;
    esac
  done
  if [ "$kind" = tell ]; then
    text="$(printf '%s\n' "$text" | grep -v '^TELL from ' || true)"
    lane="$(named_topic "$(printf '%s\n' "$text" | head -n 1)")" && lane="$(open_goal "$lane")" && {
      echo "$lane"
      return
    }
  elif [[ $text =~ $COMMAND_LINE ]]; then
    echo "$DAY_LANE"
    return
  fi
  lane="$(named_topic "$text")" && lane="$(open_goal "$lane")" && { echo "$lane"; return; }
  if [ "$kind" = user ] && [ -n "$picked" ] && lane="$(open_goal "$picked")"; then echo "$lane"; return; fi
  echo "$GENERAL"
}

# named_topic <text>: the one open topic the text names by title, ticket id or PR; fails on none or several
named_topic() {
  [ -f "$topics_file" ] || return 1
  local said prs title tickets topic_prs ticket pr hit found="" count=0
  said="$(words "$1")"
  prs=" $(printf '%s' "$1" | grep -oE '(#|pull/)[0-9]+' | grep -oE '[0-9]+' | tr '\n' ' ') "
  # \037 between the fields: a tab is whitespace to read, so two in a row (an empty field) would fold into one
  while IFS=$'\037' read -r title tickets topic_prs; do
    [ -n "$title" ] || continue
    hit=0
    [[ $said == *"$(words "$title")"* ]] && hit=1
    for ticket in $tickets; do
      ticket="${ticket##*/}" ticket="${ticket#CU-}"
      [[ $said == *" $(lower "$ticket") "* ]] && hit=1
    done
    for pr in $topic_prs; do
      [[ $1 == *"$pr"* ]] || [[ $prs == *" ${pr##*/} "* ]] && hit=1
    done
    [ "$hit" = 0 ] || { found="$title" count=$((count + 1)); }
  done < <(awk -F'\t' -v OFS='\037' 'NR > 1 && $11 == "" { print $1, $8, $9 }' "$topics_file")
  [ "$count" = 1 ] && printf '%s' "$found"
}

inbox() {
  local action="${1-}"
  shift || true
  case "$action" in
    add) inbox_add "$@" ;;
    list) inbox_list "$@" ;;
    sent) inbox_sent "$@" ;;
    done | back) inbox_move "$action" "$@" ;;
    waiting) inbox_waiting ;;
    *) die "inbox takes add, list, sent, done, back or waiting" ;;
  esac
}

inbox_add() {
  local lane="${1-}" time="" dir text kind file
  [ -n "$lane" ] || die "inbox add takes a lane"
  shift
  [ "${1-}" != --time ] || time="${2-}"
  [ -n "$time" ] || time="$(now_ms)"
  text="$(cat)"
  [ -n "$text" ] || die "inbox add takes the message on stdin; it was empty"
  kind="$(lower "${text%%[[:space:]]*}")"
  dir="$(lane_dir "$lane")"
  mkdir -p "$dir/inbox" "$dir/done"
  printf '%s\n' "$lane" > "$dir/name"
  file="$dir/inbox/$time-$$-${kind:-message}.md"
  printf '%s\n' "$text" > "$file.tmp" && mv "$file.tmp" "$file"
  echo "$file"
}

inbox_list() {
  local lane="${1-}" dir file
  [ -n "$lane" ] || die "inbox list takes a lane"
  dir="$(lane_dir "$lane")/inbox"
  [ -d "$dir" ] || return 0
  for file in $(ls "$dir" | sort); do
    case "$file" in
      *.md) echo "$dir/$file" ;;
      *.md.sent-*) [ "${2-}" = --unsent ] || echo "$dir/$file" ;;
    esac
  done
}

inbox_sent() {
  local agent="${1-}" file
  [ -n "$agent" ] && [ $# -ge 2 ] || die "inbox sent takes an agent and its files"
  shift
  for file in "$@"; do
    [ -f "$file" ] || continue
    mv "$file" "${file%.sent-*}.sent-$agent"
  done
}

inbox_move() {  # done|back <agent> [<file>...]
  local action="$1" agent="${2-}" file
  [ -n "$agent" ] || die "inbox $action takes an agent"
  shift 2
  set +f
  if [ $# = 0 ]; then
    for file in "$lanes_dir"/*/inbox/*.sent-"$agent"; do [ -f "$file" ] && move_one "$action" "$file"; done
  else
    for file in "$@"; do [ -f "${file%.md}.md.sent-$agent" ] && move_one "$action" "${file%.md}.md.sent-$agent"; done
  fi
  set -f
}

move_one() {  # done|back <file>.md.sent-<agent>
  local base="${2%.sent-*}" tries=0 name
  local done_dir
  done_dir="$(dirname "$(dirname "$2")")/done"
  name="$(basename "$base" .md)"
  [[ $name =~ \.r([0-9]+)$ ]] && tries="${BASH_REMATCH[1]}"
  if [ "$1" = done ]; then
    mv "$2" "$done_dir/$(basename "$base")"
  elif [ "$tries" -ge 2 ]; then
    mv "$2" "$done_dir/${name%.r[0-9]*}.failed"
    echo "dropped: $done_dir/${name%.r[0-9]*}.failed"
  else
    mv "$2" "$(dirname "$2")/${name%.r[0-9]*}.r$((tries + 1)).md"
  fi
}

inbox_waiting() {
  local dir
  set +f
  for dir in "$lanes_dir"/*/; do
    ls "$dir/inbox" 2> /dev/null | grep -q '\.md$' && cat "$dir/name"
  done
  set -f
}

send() {
  local lane="${1-}" text="" from="${ORCHESTRATOR_LANE:-shell}" target
  [ -n "$lane" ] || die "send takes a lane: a goal's name, $GENERAL or $DAY_LANE"
  shift
  [ "${1-}" = --text ] && text="${2-}"
  [ -n "$text" ] || die "send takes --text <what it should do>"
  case "$lane" in
    "$GENERAL" | "$DAY_LANE") target="$lane" ;;
    *) target="$(open_goal "$lane")" \
      || die "no open goal named \"$lane\": open: $(goal_names | paste -sd ',' - | sed 's/,/, /g'); or $GENERAL" ;;
  esac
  [ "$(lower "$target")" != "$(lower "$from")" ] || die "\"$target\" is your own lane: do it yourself"
  printf 'LANE from %s %s\n%s\n' "$from" "$(date +%H:%M)" "$text" | inbox_add "$target" > /dev/null
  echo "sent to $target"
}

pickup() {
  local lane="${1-}" goal file thread notes=""
  [ -n "$lane" ] || die "pickup takes a lane"
  echo "lane: $lane"
  echo "log: $log"
  case "$lane" in
    "$DAY_LANE") ;;
    "$GENERAL")
      echo 'open goals (each is its own lane: send it work with lanes.sh send):'
      bash "$here/goals.sh" "$log" list 2>&1
      echo 'open topics:'
      bash "$here/topics.sh" "$log" list 2>&1
      echo 'thread none:'
      thread_of none ;;
    *)
      goal="$(open_goal "$lane")" || goal=""
      echo "goal: $(bash "$here/goals.sh" "$log" list 2>&1 | grep -F -- "- ${goal:-$lane} · " || echo "none open")"
      echo "topic: $(bash "$here/topics.sh" "$log" list 2>&1 | grep -F -- "- $lane · " || echo "none open")"
      file="$(bash "$here/topics.sh" "$log" list 2>&1 | grep -F -- "- $lane · " | sed 's/.* · //')"
      if [ -n "$file" ]; then
        notes="$(notes_dir "$logs")/$(basename "$file")"
        bash "$here/topics.sh" "$log" page "$lane" 2>&1
      fi
      pr_states "$goal" "$notes"
      echo "thread:"
      thread="$(thread_of "$lane")"
      echo "${thread:-- none}"
      echo "workers:"
      workers_of "$lane" ;;
  esac
  echo "questions open:"
  asks_of "$lane"
  echo "earlier messages, handled already, oldest first:"
  earlier_of "$lane"
}

# linked_prs <goal> <its topic's notes>: each PR the goal's link and why and the notes' TODO link, <owner>/<repo>#<n>,
# first seen first; the same PR once, whatever the case of its owner and repo or the zeros before its number
linked_prs() {
  {
    [ -z "$1" ] || [ ! -f "$goals_file" ] \
      || awk -F'\t' -v goal="$1" 'NR > 1 && $1 == goal { print $4; print $3 }' "$goals_file"
    [ -z "$2" ] || [ ! -f "$2" ] || awk '/^## / { todo = ($0 == "## TODO"); next } todo' "$2"
  } | grep -oE "$PR_URL" | awk -F/ '{ pr = $(NF - 3) "/" $(NF - 2) "#" ($NF + 0) } !seen[tolower(pr)]++ { print pr }'
}

# with_cutoff <seconds> <command>...: the command, its whole process group killed after that long, exit 142 then.
# Not alarm before exec: gh, a Go program, ignores SIGALRM. Not timeout(1): macOS ships none
with_cutoff() {
  perl -e 'my $s = shift; my $pid = fork; defined $pid or exit 127;
    if (!$pid) { setpgrp(0, 0); exec @ARGV or exit 127 }
    $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 }; alarm $s;
    waitpid $pid, 0; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"
}

# pr_states <goal> <its topic's notes>: a line per linked PR, read from gh side by side, each call cut off after
# GH_SECONDS; what gh could not tell is one "PR states unknown" line, and pickup goes on
pr_states() {
  local gh="${ORCHESTRATOR_GH:-gh}" all prs pr dir i=0 n repo state draft day why="" unknown="" status
  all="$(linked_prs "$1" "$2")"
  [ -n "$all" ] || return 0
  prs="$(printf '%s\n' "$all" | head -n "$MAX_PRS")"
  n="$(printf '%s\n' "$all" | wc -l | tr -d ' ')"
  [ "$n" -le "$MAX_PRS" ] || echo "PR states unknown: $((n - MAX_PRS)) linked PRs past the first $MAX_PRS, not read"
  command -v "$gh" > /dev/null || { echo "PR states unknown: gh not found"; return 0; }
  dir="$(mktemp -d)" || { echo "PR states unknown: no temporary folder"; return 0; }
  for pr in $prs; do
    i=$((i + 1))
    ( with_cutoff "$GH_SECONDS" "$gh" pr view "${pr##*#}" --repo "${pr%#*}" \
        --json state,isDraft,mergedAt,closedAt --jq '"\(.state) \(.isDraft) \(.mergedAt // .closedAt // "-")"' \
        > "$dir/$i.out" 2> "$dir/$i.err"
      echo $? > "$dir/$i.status" ) &
  done
  wait
  i=0
  for repo in $prs; do
    i=$((i + 1)) status="$(cat "$dir/$i.status" 2> /dev/null)" state=""
    [ "$status" != 0 ] || read -r state draft day < "$dir/$i.out"
    case "$state" in
      OPEN) echo "PR $repo: open$([ "$draft" != true ] || echo ' (draft)')" ;;
      MERGED | CLOSED) echo "PR $repo: $state ${day:0:10} — the goal or TODO still points at it" ;;
      ?*) echo "PR $repo: $state" ;;
      *) unknown+=", $repo"
        [ -n "$why" ] || case "$status" in
          142) why="gh gave no answer in ${GH_SECONDS}s" ;;
          0) why="gh gave no state" ;;
          *) why="$(grep -m1 . "$dir/$i.err" | cut -c1-100)" why="${why:-gh failed}" ;;
        esac ;;
    esac
  done
  rm -r "$dir"
  [ -z "$unknown" ] || echo "PR states unknown: $why (${unknown#, })"
}

thread_of() {  # <topic|none>: its part of goals.sh thread list
  bash "$here/goals.sh" "$log" thread list 2>&1 | awk -v head="- $1 · " '
    index($0, head) == 1 { on = 1; print; next }
    /^- / { on = 0 }
    on { print }'
}

latest() {
  local replies_file="${log%.md}.replies.tsv" sep=$'\037' name state why priority row at when
  [ -f "$goals_file" ] || return 0
  # Order: printed last first (the row number of its last print), then goals never printed today by priority.
  # \037 between the fields: a goal never printed has empty ones, which read would fold away if they were tabs.
  tail -n +2 "$goals_file" | while IFS="$TAB" read -r name state why _ _ priority _; do
    [ -n "$name" ] || continue
    row=0 at=""
    if [ -f "$replies_file" ]; then
      IFS="$TAB" read -r row at < <(awk -F"$TAB" -v goal="$name" '
        $1 == "run" { time = $2 } $1 == "printed" && $3 == goal { last = NR "\t" time } END { print last }' \
        "$replies_file")
    fi
    printf "%s$sep%s$sep%s$sep%s$sep%s\n" "${row:-0}" "$at" "${priority:-0}" "$name" "$state: $why"
  done | sort -t "$sep" -k1,1nr -k3,3nr | while IFS="$sep" read -r _ at _ name state; do
    when="${at:+printed $at}"
    echo "## $name · ${when:-not today} · $state"
    # Its thread's last part, from the line that opens it; the head when it has no other.
    thread_of "$name" | awk '
      NR == 1 { sub(/^- [^·]* · [^·]* · /, ""); n = 0; part[++n] = $0; next }
      /^  > \*\*/ { sub(/^  > /, ""); n = 0 }
      { sub(/^  /, ""); part[++n] = $0 }
      END { for (i = 1; i <= n; i++) print part[i] }'
    echo
  done
}

workers_of() {  # <lane>: the agents the band launched for it, W<n> <lane>, with their status
  [ -f "$agents_file" ] || { echo "- none"; return; }
  awk -F'\t' -v lane="$1" 'NR > 1 && $3 ~ /^W[0-9]+ / { name = $3; sub(/^W[0-9]+ /, "", name)
    if (tolower(name) == tolower(lane)) { print "- " $1 " · " $3 " · " $4; n++ } }
    END { if (!n) print "- none" }' "$agents_file"
}

asks_of() {
  [ -f "$asks_file" ] || { echo "- none"; return; }
  awk -F'\t' -v lane="$1" 'NR > 1 && $2 == lane && $4 == "open" { print "- " $1 " · " $3 " · " $5; n++ }
    END { if (!n) print "- none" }' "$asks_file"
}

# earlier_of <lane>: the lane's handled messages but workers' results, under the day each came, the band's closing
# lines cut. Whole, never summarised: a later coordinator that read only summaries re-asked a decision already given.
earlier_of() {
  local dir file seconds day shown="" n=0
  dir="$(lane_dir "$1")/done"
  [ -d "$dir" ] || { echo "- none"; return; }
  for file in $(ls "$dir" | grep -E -- '-(user|answer|tell|lane)(\.r[0-9]+)?\.md$' | sort); do
    seconds=$(( ${file%%-*} / 1000 ))
    day="$(date -r "$seconds" +%F 2> /dev/null || date -d "@$seconds" +%F)"
    [ "$day" = "$shown" ] || { echo "[$day]"; shown="$day"; }
    awk '{ line[NR] = $0 }
      END {
        last = NR
        n = split("Lane|Day|Last reply|No agent|Priorities|Picked goal", band, "|")
        for (b = 1; b <= n; b++) if (last > 0 && index(line[last], band[b] ": ") == 1) last--
        for (i = 1; i <= last; i++) print line[i]
      }' "$dir/$file"
    echo
    n=$((n + 1))
  done
  [ "$n" -gt 0 ] || echo "- none"
}

brief() {
  [ "${1-}" = new ] || die "brief takes new"
  take_write_lock "$logs"
  mkdir -p "$briefs_dir"
  local n
  n="$(ls "$briefs_dir" | grep -E '^[0-9]+\.md$' | sed 's/\.md$//' | sort -n | tail -1)"
  n=$((${n:-0} + 1))
  : > "$briefs_dir/$n.md"
  echo "$briefs_dir/$n.md"
}

task() {
  local action="${1-}"
  shift || true
  [ -f "$log" ] || die "no log at $log: run open-log.sh first"
  case "$action" in
    add) task_add "$@" ;;
    line) task_line "$@" ;;
    *) die "task takes add or line" ;;
  esac
}

lines_of() {  # --line <line>... into the lines array, each starting "- "
  lines=()
  while [ $# -gt 0 ]; do
    [ "$1" = --line ] && [ -n "${2-}" ] || die "give each line as --line <line>"
    case "$2" in -\ *) lines+=("$2") ;; *) lines+=("- $2") ;; esac
    shift 2
  done
}

task_add() {
  local title="" n lane_note=""
  [ "${1-}" = --title ] && title="${2-}" && shift 2
  [ -n "$title" ] || die "task add takes --title <working name (id)>"
  lines_of "$@"
  take_write_lock "$logs"
  n="$(grep -oE '^### T[0-9]+' "$log" | grep -oE '[0-9]+' | sort -n | tail -1)"
  n=$((${n:-0} + 1))
  [ -z "${ORCHESTRATOR_LANE:-}" ] || lane_note=" · lane $ORCHESTRATOR_LANE"
  grep -q '^## Tasks' "$log" || printf '\n## Tasks\n' >> "$log"
  { printf '\n### T%s · %s · %s%s\n' "$n" "$(date +%H:%M)" "$title" "$lane_note"
    [ ${#lines[@]} = 0 ] || printf '%s\n' "${lines[@]}"; } >> "$log"
  echo "T$n"
}

task_line() {
  local task="${1-}" tmp="$log.tmp.$$"
  [[ $task =~ ^T[0-9]+$ ]] || die "task line takes T<n>, the entry's number"
  shift
  lines_of "$@"
  [ ${#lines[@]} -gt 0 ] || die "task line takes at least one --line"
  take_write_lock "$logs"
  grep -qE "^### $task( |\$)" "$log" || die "no entry $task in $log"
  ADDED="$(printf '%s\n' "${lines[@]}")" awk -v head="### $task" '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) if (index(line[i], head " ") == 1 || line[i] == head) { start = i; break }
      end = NR + 1
      for (i = start + 1; i <= NR; i++) if (line[i] ~ /^##/) { end = i; break }
      last = end - 1
      while (last > start && line[last] ~ /^[[:space:]]*$/) last--
      for (i = 1; i <= NR; i++) { print line[i]; if (i == last) print ENVIRON["ADDED"] }
    }
  ' "$log" > "$tmp" && mv "$tmp" "$log"
  echo "$task: ${#lines[@]} lines added"
}

decision() {
  local text="" tmp="$log.tmp.$$" stamp
  [ "${1-}" != product ] || { shift; product_decision "$@"; return; }
  [ "${1-}" = add ] && [ "${2-}" = --text ] && text="${3-}"
  [ -n "$text" ] || die "decision takes add --text <what was decided, by whom>, or product --title … --quote …"
  [ -f "$log" ] || die "no log at $log: run open-log.sh first"
  take_write_lock "$logs"
  grep -q '^\*\*Decisions\*\*' "$log" || die "$log has no **Decisions** line under ## Current state"
  stamp="${ORCHESTRATOR_LANE:-shell} $(date +%H:%M)"
  LINE="- $text ($stamp)" awk '
    !done && /^\*\*Decisions\*\*/ { print; on = 1; next }
    on && /^- none$/ { next }
    on && (/^$/ || /^\*\*/ || /^#/) { print ENVIRON["LINE"]; on = 0; done = 1 }
    { print }
    END { if (on) print ENVIRON["LINE"] }
  ' "$log" > "$tmp" && mv "$tmp" "$log"
  echo "decided: $text ($stamp)"
}

# product_decision: checked whole before the entry or its Decisions line is written
product_decision() {
  local title="" quote="" topic="" why="" instead="" file number tickets=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --title | --quote | --topic | --why | --instead)
        [ $# -ge 2 ] || die "$1 needs a value"
        case "$2" in *$'\n'* | *$'\r'*) die "$1 has a line break: one line" ;; esac
        printf -v "${1#--}" '%s' "$2"
        shift 2 ;;
      *) die "unknown argument \"$1\": use --title, --quote, --topic, --why or --instead" ;;
    esac
  done
  [ -n "$title" ] || die "decision product needs --title: the decision, in product words"
  [ -n "$quote" ] || die "decision product needs --quote: the user's words that made it; without them, no entry"
  [ "$(printf '%s' "$title" | LC_ALL=C tr -d '\200-\277' | wc -c)" -le "$MAX_DECISION_TITLE_CHARS" ] \
    || die "title over $MAX_DECISION_TITLE_CHARS characters: the decision in one line"
  [ -f "$log" ] || die "no log at $log: run open-log.sh first"
  grep -q '^\*\*Decisions\*\*' "$log" || die "$log has no **Decisions** line under ## Current state"
  [ -n "$topic" ] || topic="$(open_goal "${ORCHESTRATOR_LANE-}")" || topic=""
  [ -z "$topic" ] || [ ! -f "$topics_file" ] || tickets="$(awk -F'\t' -v title="$(lower "$topic")" \
    'NR > 1 && tolower($1) == title { print $8; exit }' "$topics_file")"
  file="$(product_decisions_file "$logs")"
  take_write_lock "$logs"
  [ -f "$file" ] || printf '%s\n' "$DECISIONS_INTRO" 2> /dev/null > "$file" \
    || die "could not write $file: nothing was added"
  number="$(awk '/^## D-[0-9]+ / { n = substr($2, 3) + 0; if (n > max) max = n } END { printf "D-%03d", max + 1 }' \
    "$file")"
  {
    printf '\n## %s | %s — %s\n\n' "$number" "$(basename "$log" .md)" "$title"
    [ -z "$topic" ] || printf -- '- Topic: %s%s\n' "$topic" "${tickets:+ · ${tickets// /, }}"
    [ -z "$why" ] || printf -- '- Why: %s\n' "$why"
    [ -z "$instead" ] || printf -- '- Instead of: %s\n' "$instead"
    printf -- '- Said: "%s"\n' "$quote"
  } 2> /dev/null >> "$file" || die "could not write $file: nothing was added"
  decision add --text "${topic:+$topic: }$title (the user, $number)" > /dev/null
  echo "added: $number · $title"
}

ask() {
  local action="${1-}" q
  shift || true
  case "$action" in
    add) ask_add "$@" ;;
    lane) q="${1-}"
      [ -f "$asks_file" ] && awk -F'\t' -v q="$q" 'NR > 1 && $1 == q { print $2; found = 1 } END { exit !found }' \
        "$asks_file" || die "no question $q today" ;;
    answered) q="${1-}"
      take_write_lock "$logs"
      [ -f "$asks_file" ] || die "no question $q today"
      awk -F'\t' -v OFS='\t' -v q="$q" 'NR > 1 && $1 == q { $4 = "answered" } { print }' "$asks_file" \
        > "$asks_file.tmp.$$" && mv "$asks_file.tmp.$$" "$asks_file"
      echo "answered: $q" ;;
    *) die "ask takes add, lane or answered" ;;
  esac
}

ask_add() {
  local lane="${1-}" questions="" n in_log
  [ -n "$lane" ] && [ "${2-}" = --questions ] && questions="${3-}"
  [ -n "$questions" ] || die "ask add takes a lane and --questions <json>"
  take_write_lock "$logs"
  [ -f "$asks_file" ] || echo "$ASKS_HEADER" > "$asks_file"
  n="$(tail -n +2 "$asks_file" | cut -f1 | grep -oE '[0-9]+' | sort -n | tail -1)"
  in_log="$( [ -f "$log" ] && grep -oE '(^|[^[:alnum:]])Q[0-9]+' "$log" | grep -oE '[0-9]+' | sort -n | tail -1)"
  [ "${in_log:-0}" -le "${n:-0}" ] || n="$in_log"
  n=$((${n:-0} + 1))
  printf 'Q%s\t%s\t%s\topen\t%s\n' "$n" "$lane" "$(date +%H:%M)" "$(printf '%s' "$questions" | tr '\t\n' '  ')" \
    >> "$asks_file"
  echo "Q$n"
}

case "$command" in
  inbox | ask) no_lane "lanes.sh $command is the band's: hand work to another lane with lanes.sh send" ;;
esac
case "$command" in
  route) route "$@" ;;
  latest) latest ;;
  inbox) inbox "$@" ;;
  send) send "$@" ;;
  pickup) pickup "$@" ;;
  brief) brief "$@" ;;
  task) task "$@" ;;
  decision) decision "$@" ;;
  ask) ask "$@" ;;
  *) usage >&2; die "unknown command \"$command\"" ;;
esac
