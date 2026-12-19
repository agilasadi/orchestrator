#!/usr/bin/env bash
# The day's goals, and their only writer: <log>.goals.tsv, which the band reads, and the log's Goals lines, rendered
# from that file after every change. A value outside the schema is refused with one line saying what to fix, and
# nothing is written. Every write holds the logs folder's write lock (lock.sh), so coordinators side by side keep
# each other's changes. A coordinator runs it with ORCHESTRATOR_LANE (lane-scope.sh): a goal's lane changes that goal
# and its thread only, general adds goals and writes the none thread, day carries and imports; reply, shown, seen
# and pick are the band's.
#   goals.sh <log> add <name> --state <state> --why <why> [--link <url>] [--agent <id>] [--ref <file>]
#   goals.sh <log> set <name> [--name <name>] [--state …] [--why …] [--link …] [--agent <id>|""] [--ref <file>|""]
#                      [--keep]
#                                         a why that changes on an open goal takes --link or --ref for the new step,
#                                         or --keep when its link and ref still lead to it
#   goals.sh <log> drop <name>
#   goals.sh <log> pick <name>            the band, on the user's pick: the goal takes the highest priority + 1 and
#                                         leads the list; nothing when it alone has the highest already
#   goals.sh <log> list                   the Goals lines
#   goals.sh <log> render                 rewrites the log's Goals lines from the file
#   goals.sh <log> thread add|edit|append <topic|none> --re <HH:MM words|goal> --say <line>... [--drop-unseen]
#                      [--page built|answered]
#                                         one thread of the reply in <log>.threads.tsv, one per open topic and one
#                                         for none: what it answers (--re "HH:MM <the user's words>", cut to about
#                                         100 characters, or the goal a worker's result moved), then its lines; add
#                                         starts it, append adds a part to it, edit replaces it in place, every other
#                                         thread untouched. edit, and remove, refuse a thread the user has not seen
#                                         as it stands unless --drop-unseen is given
#                                         --page: these lines are also the topic's last reply on its page
#                                         (topics.sh reply), a feature built with its draft PR (built) or the
#                                         user's words answered (answered, --re "HH:MM <their words>")
#   goals.sh <log> thread remove <topic|none> [--drop-unseen]
#   goals.sh <log> thread list            each thread: its name, seen or unseen, what it answers, then its lines
#   goals.sh <log> reply [--picked <goal>] [--status | --new]
#                                         the reply, also written to <log>.reply.md, which the band checks the reply
#                                         against. While <logs>/.agents.tsv lists an agent other than a coordinator
#                                         running, waiting or pending: the threads not seen yet as they stand, then
#                                         the closing lines; refused when there are none. Otherwise: every thread,
#                                         then the closing lines. --status: a table of every open goal, then the
#                                         threads not seen yet as they stand and the closing lines, workers or not;
#                                         with none, the table and the closing lines. Each thread under its heading,
#                                         each part's line it answers quoted, each line its own paragraph, in the
#                                         order added. The versions it printed go to <log>.replies.tsv.
#                                         --new (the band's, for a lane's REPLY): only the threads no reply printed
#                                         yet as they stand, each from its first part no reply printed; refused,
#                                         "nothing new", when there are none
#   goals.sh <log> shown <session>        the band, on a reply pasted whole while the prompt was empty: the threads
#                                         reply printed last are shown in that session
#   goals.sh <log> seen <session>         the band, on the user's next message there: what it showed is seen, and
#                                         no later reply prints it again until it changes
#   goals.sh <log> closing [<picked>]     a reply's closing lines, from the goals alone: every goal that needs you,
#                                         the running ones, then Next: the picked goal when it needs you, else the
#                                         first other in band order that does, else the first other; a blank line
#                                         between parts
#   goals.sh <log> carry <earlier log>    adds the earlier day's goals not open here, each keeping its first day,
#                                         and its threads of a topic still open or not seen, each stamped with that
#                                         day, one seen staying seen
#   goals.sh <log> import <log>           reads Goals lines written before the file existed into it
#   goals.sh <log> turn add --trigger re-ask|correction|blocked|band --title <what happened> --quote <their words>
#                      --cost <what the turn went on> --avoid <the smallest change> [--turns <n>]
#                                         one entry X-NNN, numbered across days, in <logs>/extra-turns.md: a turn the
#                                         user spent for nothing; --turns, 1 when not given, counts the turns it cost
#   goals.sh <log> turn summary           the log's day there: turns by trigger, then the three entries that cost the
#                                         most, in the order written among equals
# A line carry or import cannot take stays in the log's Goals lines, marked "· refused: <why>", until set or drop
# fixes it; until then closing refuses, and no other command runs on a log whose Goals lines were never imported.
# Schema, one tab-separated row per goal under a header row:
#   name      one or two words, at most 24 characters, unique in the day: the title of an open topic (topics.sh),
#             written the same; add, set, carry and import refuse a goal no open topic is named for
#   state     running | needs you | waiting on <person>: who moves next; <person> is one or two words; running
#             names its agent. add and set refuse needs you until the topic's page lists what the user does next
#             (topics.sh next add); set to another state, or drop, clears that list (topics.sh next clear)
#   why       one to five words, at most 40 characters as shown (each link as its text): the one next thing; the
#             band's top line draws it whole. It never links the goal's own link (the name carries it); a link in
#             it, [#41](https://…), is a second thing to act on. A why add or set writes is refused when it holds
#             two steps: ";" or "then", or a step verb after a comma, " - ", "→" or ". " that follows an earlier
#             step verb ("Send Dave, push it"; "copy approved, merge it" and "merge #41, #42" are one step)
#   link      the https URL the goal is about: its ticket, or the PR when that is the next step; the band and the
#             closing lines put it on the name, led by what it is when the URL says so (PR #97, issue #8, compare)
#   agent     the agent on it now, or empty; running needs one
#   priority  a whole number, higher first; only pick raises it. A new goal takes the lowest - 1 (1 when none is
#             open), so it shows last; set, drop and carry keep every number. A goal still holding p1, p2 or p3 takes
#             a number below every numbered goal, in the order the band showed them: state, then p1 first
#   from      the day it was first carried from; written only by carry
#   ref       the file the band opens for the goal, as its path in the references folder (the refs: line of
#             open-log.sh), every symbolic link resolved: a file of its own the user is to read or answer, else its
#             topic's page, which takes the place of a ref given empty or of kind topic. --ref takes that path or an
#             absolute one. set, carry and import drop a ref whose file is gone, with a line saying so. A needs you
#             goal with no ref of its own is refused unless the TODO of its topic's notes (<logs>/notes, the
#             coordinator's file) opens with "**Next:** you — <step>", and one whose why names a send (message, DM,
#             post, paste, send, reply, ask, tell, email, comment) unless its page holds a draft (topics.sh draft add)
#             or that TODO the text, fenced under a numbered step. A ref given with --ref is named
#             YYYY-MM-DD-<kind>-<topic>.md, its kind a template in <logs>/templates and never draft, which lives on
#             the topic's page, or steps, which live in the notes' TODO, and sits in its kind's
#             folder, <refs>/<kind>s/ (dirs.sh kind_dir; a file of older/, from before kinds, or of releases/ is
#             taken as it is); --ref takes its bare name too. A kind without a template is written to its
#             new-kinds.md on first use, and a second file of it refused until its template exists.
#             add and set refuse a ref given with text between its title and first heading, a numbered item over two
#             lines or a relative link to no file (ref-shape.sh), and list one they take under the files of the
#             topic's page, for you (topics.sh file add), where it stays once the goal points elsewhere
# Lines are listed by priority, highest first, then in the order added: the band's order.
set -fuo pipefail

TAB=$'\t'
HEADER_BEFORE_REF="name${TAB}state${TAB}why${TAB}link${TAB}agent${TAB}priority${TAB}from"
HEADER="$HEADER_BEFORE_REF${TAB}ref"
MAX_NAME_WORDS=2
MAX_NAME_CHARS=24
MAX_WHY_WORDS=5
MAX_WHY_CHARS=40
LINK='\[([^][]+)\]\((https://[^[:space:]()]+)\)'
PERSON="[[:alnum:]][[:alnum:]._'-]*"
STATE="^(running|needs you|waiting on $PERSON( $PERSON)?)\$"
LOCAL_PATH='^(~/|\.{1,2}/)|/.*\.|\..*/'
TRAILING='[.,;:!?)]$'
BARE_URL='(https?://|www\.)'
# An agent's id, or session:<id> for a shared-mode session working the goal itself.
AGENT='^(session:)?[A-Za-z0-9_-]{1,64}$'
PRIORITY='^(-?[0-9]+|p[123])$'
URL='^https://[^[:space:]()]+$'
DAY='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
TODO_KINDS='^(draft|steps)$'
SEND_WORDS='message|dm|post|paste|send|reply|ask|tell|email|comment'
STEP_VERBS='add|answer|apply|approve|ask|build|call|check|close|comment|commit|confirm|create|decide|deploy|draft|drop|file|fix|get|install|mark|merge|message|move|open|paste|pick|ping|plan|post|push|read|rebase|rebuild|release|reload|reply|restart|retarget|retest|review|run|say|seed|send|share|ship|show|smoke|start|switch|sync|tell|test|try|update|verify|write'
STEP_VERB="(re-?)?($STEP_VERBS)"
FIRST_STEP="(^|[^[:alnum:]'-])($STEP_VERB|dm|email|slack)([^[:alnum:]'-].*)?"
NEXT_STEP="(,[[:space:]]*|[[:space:]]+-[[:space:]]+|[[:space:]]*→[[:space:]]*|[[:alnum:]]{2}\.[[:space:]]+)"
NEXT_STEP+="(($STEP_VERB|dm|email)([[:space:]]+[^[:space:]]|[[:space:]]*,)|$STEP_VERB[[:space:]]*\$)"
TWO_STEPS=";|[[:space:],]then[[:space:]]|$FIRST_STEP$NEXT_STEP"
UTF8_CONTINUATION_BYTES='\200-\277'
REFUSED=' · refused: '
NEEDS_AGENT='state running needs --agent <id>, the agent on it now; with none on it, give who moves next'
AGENT_ENDED='running, but its agent ended with the session: set its state, or --agent of one running now'

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }
die() { echo "goals.sh: $*" >&2; exit 1; }

log="${1-}"
command="${2-}"
[ -n "$log" ] && [ -n "$command" ] || { usage >&2; exit 1; }
case "$log" in
  *.md) ;;
  *) die "the first argument is the day's log, <logs>/YYYY-MM-DD.md, as open-log.sh prints it" ;;
esac
shift 2
file="${log%.md}.goals.tsv"
. "$(dirname "$0")/dirs.sh"
. "$(dirname "$0")/ref-shape.sh"
. "$(dirname "$0")/lock.sh"
. "$(dirname "$0")/lane-scope.sh"
refs_folder="$(refs_dir "$(dirname "$log")")"
notes_folder="$(notes_dir "$(dirname "$log")")"
templates_folder="$(dirname "$log")/templates"
new_kinds="$templates_folder/new-kinds.md"
KINDED='^[0-9]{4}-[0-9]{2}-[0-9]{2}-([a-z]+)-.+\.md$'
TOPIC_FILE='^[0-9]{4}-[0-9]{2}-[0-9]{2}-topic-.+\.md$'
new_kind=""
day="$(basename "$log" .md)"
replies_file="${log%.md}.replies.tsv"
threads_file="${log%.md}.threads.tsv"
agents_file="$(dirname "$log")/.agents.tsv"
OTHER_THREAD=Other
FENCE_LINE='^[[:space:]]*(```|~~~)'
HEADING_LINE='^ {0,3}#{1,6}([[:space:]]|$)'
MAX_RE_CHARS=100
# paragraphs(i): the lines line[i, 1..lines[i]] as Markdown paragraphs, one per line, so none runs into the next: a
# blank line between two, and between two quoted lines a ">" line so they stay one quote; table rows and a fenced
# block's lines stay together; an empty line outside a fence is dropped
PARAGRAPHS='
  function is_file(path,   quoted) {
    quoted = path
    gsub(/\047/, "\047\\\047\047", quoted)
    return system("test -f \047" quoted "\047") == 0
  }
  function file_icons(text,   icon, out, at, rest, path, taken, file, probe, ticks) {
    icon = "📄"
    out = ""
    while ((at = index(text, icon)) > 0) {
      out = out substr(text, 1, at - 1)
      rest = substr(text, at + length(icon))
      path = ""
      ticks = out
      if (substr(out, length(out)) != "[" && gsub(/`/, "", ticks) % 2 == 0) {
        if (match(rest, /^[ \t]*`[^`]+`/)) {
          taken = RLENGTH
          path = substr(rest, RSTART, RLENGTH)
          sub(/^[ \t]*`/, "", path)
          sub(/`$/, "", path)
        } else if (match(rest, /^[ \t]*[^ \t`]+/)) {
          path = substr(rest, 1, RLENGTH)
          sub(/^[ \t]*/, "", path)
          sub(/[.,;:!?)]+$/, "", path)
          match(rest, /^[ \t]*/)
          taken = RLENGTH + length(path)
        }
      }
      file = ""
      if (path ~ /^\/[^\/]/) file = path
      else if (path != "" && path !~ /^~/) file = ENVIRON["REFS"] "/" path
      if (file != "" && !is_file(file)) file = ""
      if (file == "") { out = out icon; text = rest; continue }
      probe = file
      gsub(/ /, "%20", probe)
      out = out "[" icon "](" probe ") `" file "`"
      text = substr(rest, taken + 1)
    }
    return out text
  }
  function paragraphs(i,   j, out, text, prev, fence, started) {
    for (j = 1; j <= lines[i]; j++) {
      text = line[i, j]
      if (!fence && text ~ /^[[:space:]]*$/) continue
      if (!fence && text !~ /^[[:space:]]*(```|~~~)/ && text !~ /^(    |\t)/) text = file_icons(text)
      if (started && (fence || (prev ~ /^[[:space:]]*[|]/ && text ~ /^[[:space:]]*[|]/))) out = out "\n"
      else if (started && prev ~ /^>/ && text ~ /^>/) out = out "\n>\n"
      else if (started) out = out "\n\n"
      out = out text
      if (text ~ /^[[:space:]]*(```|~~~)/) fence = !fence
      prev = text
      started = 1
    }
    return out
  }'
turns_file="$(dirname "$log")/extra-turns.md"
TURN_NOT_WRITTEN="could not write $turns_file: nothing was added"
TURNS_INTRO='# Extra turns

Each entry is a turn the user spent for nothing, numbered across days. Written by `goals.sh <log> turn add`, which the
band runs too; /coordinator:causes folds the entries into extra-turn-causes.md.'
MAX_TURN_TITLE_CHARS=80

# split <row>: its eight fields into the row_ variables; a short row leaves the rest empty
split_row() {
  local rest="$1$TAB"
  row_name="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_state="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_why="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_link="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_agent="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_priority="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_from="${rest%%"$TAB"*}" rest="${rest#*"$TAB"}"
  row_ref="${rest%%"$TAB"*}"
}

# rows <file>: its goal rows, one per line; nothing when it does not exist. Run check_header on it first.
rows() {
  [ -f "$1" ] || return 0
  tail -n +2 "$1" | grep -v '^$'
}

check_header() {
  [ ! -f "$1" ] || [ "$(head -n 1 "$1")" = "$HEADER" ] || [ "$(head -n 1 "$1")" = "$HEADER_BEFORE_REF" ] \
    || die "$1 does not start with the header goals.sh writes: it was edited by hand"
}

load() {
  local line
  names=() states=() whys=() links=() agents=() priorities=() froms=() refs=()
  check_header "$file"
  while IFS= read -r line; do
    split_row "$line"
    append
  done < <(rows "$file")
  number_priorities
}

append() {
  names+=("$row_name") states+=("$row_state") whys+=("$row_why") links+=("$row_link")
  agents+=("$row_agent") priorities+=("$row_priority") froms+=("$row_from") refs+=("$row_ref")
}

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# index_of <name> [<index to skip>]: the index of the open goal with that name, any case
index_of() {
  local i wanted
  wanted="$(lower "$1")"
  for ((i = 0; i < ${#names[@]}; i++)); do
    [ "$i" != "${2-}" ] && [ "$(lower "${names[$i]}")" = "$wanted" ] && { echo "$i"; return 0; }
  done
  return 1
}

open_names() {
  local i list=""
  for ((i = 0; i < ${#names[@]}; i++)); do list+="${list:+, }${names[$i]}"; done
  echo "${list:-none}"
}

# goal_section <log>: the lines under the log's first **Goals** line
goal_section() {
  [ -f "$1" ] || return 0
  awk '/^\*\*Goals\*\*/ { g = 1; next } g && (/^\*\*/ || /^#/) { exit } g && NF' "$1"
}

load_refused() {
  local line
  refused=()
  while IFS= read -r line; do
    case "$line" in *"$REFUSED"*) refused+=("$line") ;; esac
  done < <(goal_section "$log")
}

# refused_at <name>: the index of the refused line with that name, any case
refused_at() {
  local i wanted text
  wanted="$(lower "$1")"
  for ((i = 0; i < ${#refused[@]}; i++)); do
    text="${refused[$i]#- }"
    [ "$(lower "${text%% · *}")" = "$wanted" ] && { echo "$i"; return 0; }
  done
  return 1
}

unrefuse() {  # <index>
  local i kept=()
  for ((i = 0; i < ${#refused[@]}; i++)); do [ "$i" = "$1" ] || kept+=("${refused[$i]}"); done
  refused=(${kept[@]+"${kept[@]}"})
}

# refuse <goal line without "- ">: keeps it in the log's Goals lines, marked with the problem, and says so
refuse() {
  local r
  r="$(refused_at "${1%% · *}")" && unrefuse "$r"
  refused+=("- $1$REFUSED$problem")
  refused_count=$((refused_count + 1))
  echo "goals: refused \"$1\": $problem"
}

never_imported() {
  [ ! -f "$file" ] && goal_section "$log" | grep '^- ' | grep -vqE '^- none( yet)?$'
}

# parse_line <goal line without "- ">: its fields into the row_ variables, as the log writes them; sets problem to
# a field it cannot place, and still reads the rest
parse_line() {
  local rest="$1 · " field status
  problem=""
  row_name="${rest%% · *}" rest="${rest#* · }"
  status="${rest%% · *}" rest="${rest#* · }"
  row_state="${status%%: *}" row_why=""
  [ "$row_state" = "$status" ] || row_why="${status#*: }"
  row_link="" row_agent="" row_priority="p2" row_from="" row_ref=""
  while [ -n "$rest" ]; do
    field="${rest%% · *}" rest="${rest#* · }"
    case "$field" in
      https://*) row_link="$field" ;;
      "agent "*) row_agent="${field#agent }" ;;
      "priority "*) row_priority="${field#priority }" ;;
      p[1-3]) row_priority="$field" ;;
      "from "*) row_from="${field#from }" ;;
      "ref "*) row_ref="${field#ref }" ;;
      *) [ -n "$problem" ] || problem="\"$field\" is not a link, agent <id>, priority <n>, from <day> or ref <file>" ;;
    esac
  done
  [ -z "$problem" ]
}

# read_why <why>: why_text, the why as the band shows it (each link as its text), why_link, its first link, and
# why_urls, every link's URL, one per line
read_why() {
  local rest="$1" match
  why_text="" why_link="" why_urls=""
  while [[ $rest =~ $LINK ]]; do
    match="${BASH_REMATCH[0]}"
    why_text+="${rest%%"$match"*}${BASH_REMATCH[1]}"
    [ -n "$why_link" ] || why_link="${BASH_REMATCH[2]}"
    why_urls+="${BASH_REMATCH[2]}"$'\n'
    rest="${rest#*"$match"}"
  done
  why_text+="$rest"
}

# send_word <why text>: sent_word, the first whole word in it that names a send, as written; false when there is none
send_word() {
  sent_word="$(printf '%s' "$1" | grep -oiwE "$SEND_WORDS" | head -n 1)"
  [ -n "$sent_word" ]
}

two_steps() {
  step_join="$(printf '%s' "$1" | grep -oiE "$TWO_STEPS" | head -n 1 \
    | sed -E 's/[[:space:]]+[^[:space:],]$//; s/[[:space:],]+$//; s/.*(;|then|,|→|[[:space:]]-[[:space:]]|\.[[:space:]])/\1/
      s/^[[:space:]]+//')"
  [ -n "$step_join" ]
}

# why_links <url>: whether the why read last links that URL
why_links() { [[ $'\n'"$why_urls" == *$'\n'"$1"$'\n'* ]]; }

# drop_own_link: the why with each link to the goal's own link reduced to its text; true when one was dropped
drop_own_link() {
  local rest="$row_why" out="" match dropped=1
  while [[ $rest =~ $LINK ]]; do
    match="${BASH_REMATCH[0]}"
    out+="${rest%%"$match"*}"
    if [ "${BASH_REMATCH[2]}" = "$row_link" ]; then out+="${BASH_REMATCH[1]}" dropped=0; else out+="$match"; fi
    rest="${rest#*"$match"}"
  done
  row_why="$out$rest"
  return $dropped
}


word_count() {
  local words
  read -r -a words <<< "$1"
  echo "${#words[@]}"
}

char_count() {
  printf '%s' "$1" | LC_ALL=C tr -d "$UTF8_CONTINUATION_BYTES" | wc -c | tr -d ' '
}

# resolve_ref <file>: found_ref, the file's path in the references folder with every symbolic link resolved, from
# that path, an absolute one or a bare kinded name in its kind's folder; sets problem and fails when it is no file
# there. An empty <file> is no ref.
resolve_ref() {
  local path="$1" root real=""
  found_ref="" problem=""
  [ -n "$path" ] || return 0
  case "$path" in
    /*) ;;
    */*) path="$refs_folder/$path" ;;
    *)
      path="$refs_folder/$path"
      [ -f "$path" ] || ! [[ $1 =~ $KINDED ]] || path="$refs_folder/$(kind_dir "${BASH_REMATCH[1]}")/$1"
      ;;
  esac
  root="$(realpath "$refs_folder" 2>/dev/null || true)"
  [ ! -f "$path" ] || real="$(realpath "$path" 2>/dev/null || true)"
  if [ -z "$root" ] || [ -z "$real" ]; then
    problem="ref \"$1\" is no file in the references folder, $refs_folder: write it there first"
  elif [ "${real#"$root/"}" = "$real" ]; then
    problem="ref \"$1\" leads outside the references folder, $refs_folder"
  else
    found_ref="${real#"$root/"}"
  fi
  [ -z "$problem" ]
}

# check_kind: found_ref's kind, from YYYY-MM-DD-<kind>-<topic>.md, has a template or is new for this file alone, and
# the file sits in its kind's folder; sets new_kind to a kind to track, and problem when the name has no kind, the
# file sits elsewhere or a second file of a new kind comes. A file of older/ or of releases/ is taken as it is.
check_kind() {
  local kind first
  new_kind="" problem=""
  [ -n "$found_ref" ] || return 0
  case "${found_ref%%/*}" in "$REFS_OLDER_DIR" | "$REFS_RELEASES_DIR") return 0 ;; esac
  if ! [[ "$(basename "$found_ref")" =~ $KINDED ]]; then
    problem="ref \"$found_ref\": name it YYYY-MM-DD-<kind>-<topic>.md, the kind a template in $templates_folder"
    return 1
  fi
  kind="${BASH_REMATCH[1]}"
  if [ "$kind" = draft ]; then
    problem="ref \"$found_ref\": a draft goes on its topic's page, not a file: topics.sh \"$log\" draft add"
    problem+=" <title> --for <person> --say <line>..."
    return 1
  elif [[ $kind =~ $TODO_KINDS ]]; then
    problem="ref \"$found_ref\": a $kind goes in the TODO of its topic's notes, fenced under the step that uses it,"
    problem+=" not a file"
    return 1
  fi
  if [ "$(dirname "$found_ref")" != "$(kind_dir "$kind")" ]; then
    problem="ref \"$found_ref\": a $kind file goes in its kind's folder, $refs_folder/$(kind_dir "$kind"): move it"
    problem+=" there"
    return 1
  fi
  [ ! -f "$templates_folder/$kind.md" ] || return 0
  first="$(awk -v head="- $kind · " 'index($0, head) == 1 { split($0, f, " · "); print f[2]; exit }' \
    "$new_kinds" 2>/dev/null)"
  if [ -z "$first" ]; then
    new_kind="$kind"
  elif [ "$first" != "$found_ref" ]; then
    problem="second $kind ref: write $templates_folder/$kind.md from $first first"
    return 1
  fi
}

# track_kind: writes new_kind's first use to new-kinds.md, and says so
track_kind() {
  [ -n "$new_kind" ] || return 0
  printf -- '- %s · %s · %s\n' "$new_kind" "$row_ref" "$day" >> "$new_kinds"
  echo "goals: new kind $new_kind: first use, tracked in $new_kinds"
}

# keep_ref: row_ref as resolve_ref finds it; one whose file is gone or outside the folder is dropped, said in a line
keep_ref() {
  if resolve_ref "$row_ref"; then
    row_ref="$found_ref"
  else
    echo "goals: $row_name: ref \"$row_ref\" dropped, as it is no file in the references folder now"
    row_ref="" problem=""
  fi
}

# is_topic_ref <ref>: whether the ref is a topic's page, which a goal opens when it has no ref of its own
is_topic_ref() { [[ $(basename "${1:-x}") =~ $TOPIC_FILE ]]; }

# load_topics: the open topics' titles and files, from topics.sh list, once a run
load_topics() {
  local line listed
  [ -z "${topics_loaded-}" ] || return 0
  topic_titles=() topic_files=()
  listed="$(bash "$(dirname "$0")/topics.sh" "$log" list)" || exit 1
  while IFS= read -r line; do
    [ "$line" != "- none" ] || continue
    line="${line#- }"
    topic_titles+=("${line%% · *}") topic_files+=("${line##* · }")
  done <<< "$listed"
  topics_loaded=1
}

# find_topic <goal name>: topic_file, the file of the open topic titled so; sets problem and fails when none is, or
# one is in another case
find_topic() {
  local i open=""
  topic_file="" problem=""
  load_topics
  for ((i = 0; i < ${#topic_titles[@]}; i++)); do
    if [ "${topic_titles[$i]}" = "$1" ]; then
      topic_file="${topic_files[$i]}"
      return 0
    elif [ "$(lower "${topic_titles[$i]}")" = "$(lower "$1")" ]; then
      problem="name \"$1\" is written differently from its topic's, \"${topic_titles[$i]}\": one name, one spelling"
      return 1
    fi
    open+="${open:+, }${topic_titles[$i]}"
  done
  problem="no open topic is named \"$1\": name the goal for its topic, or record one with topics.sh add or rename;"
  problem+=" open: ${open:-none}"
  return 1
}

# topic_notes: the notes of topic_file's topic, the coordinator's file of the same name
topic_notes() { printf '%s/%s' "$notes_folder" "$(basename "$topic_file")"; }

# next_is_yours: whether the TODO of the topic's notes opens on the user, "**Next:** you — <step>"
next_is_yours() {
  local next
  next="$(awk '/^## / { todo = ($0 == "## TODO") }
    todo && /^\*\*Next:\*\* / { sub(/^\*\*Next:\*\* /, ""); print; exit }' "$(topic_notes)" 2> /dev/null)"
  case "$(lower "$next")" in "you — "?*) return 0 ;; esac
  return 1
}

# page_lists <list>: whether the topic's page lists anything in that list of its pages' file (topics.sh)
page_lists() {
  awk -F "$TAB" -v file="$(basename "$topic_file")" -v list="$1" 'NR > 1 && $1 == file && $2 == list { found = 1; exit }
    END { exit !found }' "$(dirname "$log")/pages.tsv" 2> /dev/null
}

# todo_has_text: whether the TODO of the topic's notes holds a fenced block under a numbered step, the text a send
# pastes
todo_has_text() {
  awk '/^## / { todo = ($0 == "## TODO"); next }
    todo && /^ *[0-9]+[.)][[:space:]]/ { step = 1 }
    todo && step && /^[[:space:]]*(```|~~~)/ { found = 1; exit }
    END { exit !found }' "$(topic_notes)" 2> /dev/null
}

# check_topic: the goal's topic, the open one of its name; row_ref, the goal's own ref, else that topic's page. Sets
# problem when no topic has the name, or when a goal that needs you has no ref of its own and the TODO of its topic's
# notes no "**Next:** you — <step>" line for the next coordinator to pick up, or, for a why that names a send, no
# fenced text to print again
check_topic() {
  find_topic "$row_name" || return 1
  if [ -z "$row_ref" ] && [ "$row_state" = "needs you" ] && ! next_is_yours; then
    problem="needs you with no ref of its own, and its notes, $(topic_notes), have no \"**Next:** you — <step>\""
    problem+=" under ## TODO: write that line first, or --ref the file to read"
    return 1
  fi
  if [ -z "$row_ref" ] && [ "$row_state" = "needs you" ] && send_word "$why_text" && ! page_lists draft \
    && ! todo_has_text; then
    problem="why names a send, \"$sent_word\": put the text on its page first, topics.sh \"$log\" draft add"
    problem+=" \"$row_name\" --for <person> --say <line>..., or a command fenced under its step in $(topic_notes)"
    return 1
  fi
  row_ref="${row_ref:-$topic_file}"
}

# check_shape <1 when a ref was given>: problem, when the ref just given breaks the shape every file the user opens
# keeps, or links a file that is not there. A topic's page needs no check: topics.sh writes it whole
check_shape() {
  problem=""
  if [ "$1" = 1 ] && [ "$row_ref" != "$topic_file" ]; then
    problem="$(ref_shape "$refs_folder/$row_ref" "ref \"$row_ref\"")"
    [ -n "$problem" ] || problem="$(ref_links "$refs_folder/$row_ref" "ref \"$row_ref\"")"
  fi
  [ -z "$problem" ]
}

# list_ref <goal> <its ref>: a file of its own the goal points the user to, listed under the files of its topic's
# page, where it stays once the goal points elsewhere; a line only when topics.sh says more than that it did. Run as
# no lane: this script checked the goal is the lane's
list_ref() {
  [ -z "$2" ] || [ "$2" = "$topic_file" ] \
    || ORCHESTRATOR_LANE= bash "$(dirname "$0")/topics.sh" "$log" file add "$1" --for you --link "$2" 2>&1 \
      | grep -v '^file: ' || true
}

# check_page_next: problem, when the goal needs the user and its topic's page lists nothing for them to do
check_page_next() {
  problem=""
  [ "$row_state" = "needs you" ] && ! page_lists next || return 0
  problem="needs you, and its page lists nothing for you to do: say what first, topics.sh \"$log\" next add"
  problem+=" \"$row_name\" --do review|meeting|browser|send|release|other --say '<what>'"
  return 1
}

# clear_page_next <goal>: the user has nothing left to do on it, so its topic's page lists nothing; a line only when
# the page listed something. Run as no lane: this script checked the goal is the lane's
clear_page_next() {
  ORCHESTRATOR_LANE= bash "$(dirname "$0")/topics.sh" "$log" next clear "$1" 2>&1 || true
}

# check_row: sets problem to the first thing in the row_ variables that breaks the schema
check_row() {
  local field value words word chars
  problem=""
  for field in name state why link agent priority from ref; do
    eval "value=\"\$row_$field\""
    case "$value" in
      *"$TAB"* | *$'\n'* | *$'\r'*) problem="$field has a tab or a line break: one line of plain text"; return 1 ;;
      *·*) problem="$field has \"·\", the log's field separator: rephrase it"; return 1 ;;
    esac
  done

  words="$(word_count "$row_name")"
  if [ "$words" = 0 ]; then
    problem="name is empty: one or two words naming the goal"
  elif [ "$words" -gt "$MAX_NAME_WORDS" ]; then
    problem="name \"$row_name\" has $words words, at most $MAX_NAME_WORDS"
  elif [ "${#row_name}" -gt "$MAX_NAME_CHARS" ]; then
    problem="name \"$row_name\" has ${#row_name} characters, at most $MAX_NAME_CHARS"
  elif [[ $row_name == *"  "* ]]; then
    problem="name \"$row_name\" has two spaces in a row"
  elif [[ $row_name == *[][]* ]]; then
    problem="name \"$row_name\" has a bracket: plain words, the link goes in --why"
  elif ! [[ $row_state =~ $STATE ]]; then
    problem="state \"$row_state\" is not running, needs you or waiting on <person>; built or merged go in the why"
  elif [ "$row_state" = running ] && [ -z "$row_agent" ]; then
    problem="$NEEDS_AGENT"
  fi
  [ -z "$problem" ] || return 1

  read_why "$row_why"
  words="$(word_count "$why_text")"
  chars="$(char_count "$why_text")"
  if [ "$words" = 0 ]; then
    problem="why is empty: the one next thing, at most $MAX_WHY_WORDS words"
    return 1
  fi
  if [[ $why_text == *[][]* ]]; then
    problem="why has a link that is not [text](https://…): fix its brackets or its URL"
    return 1
  fi
  if [[ $why_text =~ $BARE_URL ]]; then
    problem="why has a bare URL: write it as [text](https://…)"
    return 1
  fi
  for word in $why_text; do
    while [[ $word =~ $TRAILING ]]; do word="${word%?}"; done
    if [[ $word =~ $LOCAL_PATH ]]; then
      problem="why names a local path, $word: link the PR, ticket or compare URL instead"
      return 1
    fi
  done
  if [ "$words" -gt "$MAX_WHY_WORDS" ]; then
    problem="why has $words words, at most $MAX_WHY_WORDS: keep the one next thing"
  elif [ "$chars" -gt "$MAX_WHY_CHARS" ]; then
    problem="why shows $chars characters, at most $MAX_WHY_CHARS: the band's top line draws it whole"
  elif [ "${has_why-0}" = 1 ] && two_steps "$why_text"; then
    problem="why holds two steps, at \"$step_join\": keep the one next thing; the later one goes in your notes' TODO"
  elif [ -n "$row_link" ] && why_links "$row_link"; then
    problem="why links the goal's own link, $row_link: the name carries it; a why links a second thing to act on"
  elif [ -z "${taking-}" ] && link_label "$row_link" && [[ " $why_text " =~ [^0-9A-Za-z]"#$link_num"([^0-9]|$) ]]; then
    problem="why repeats the link's #$link_num: the name's label, \"$link_text\", carries it"
  elif [ -z "$row_link" ]; then
    problem="link is empty: pass --link with the URL the goal is about: its ticket, or the PR that is the next step"
  elif ! [[ $row_link =~ $URL ]]; then
    problem="link \"$row_link\" is not an https:// URL: the PR, compare URL or ticket"
  elif [ -n "$row_agent" ] && ! [[ $row_agent =~ $AGENT ]]; then
    problem="agent \"$row_agent\" is not an agent id: letters, digits, - and _, after session: for a session"
  elif ! [[ $row_priority =~ $PRIORITY ]]; then
    problem="priority \"$row_priority\" is not a whole number"
  elif [ -n "$row_from" ] && ! [[ $row_from =~ $DAY ]]; then
    problem="from \"$row_from\" is not a day, YYYY-MM-DD"
  fi
  [ -z "$problem" ]
}

# options <arguments>: --name, --state, --why, --link, --agent, --ref into the given_ variables, and --keep
options() {
  given_name="" given_state="" given_why="" given_link="" given_agent="" given_ref=""
  has_name=0 has_state=0 has_why=0 has_link=0 has_agent=0 has_ref=0 has_keep=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --name | --state | --why | --link | --agent | --ref)
        [ $# -ge 2 ] || die "$1 needs a value"
        local key="${1#--}"
        eval "given_$key=\"\$2\" has_$key=1"
        shift 2
        ;;
      --keep) has_keep=1 && shift ;;
      --priority) die "priority changes only when the user picks the goal in the band" ;;
      *) die "unknown argument \"$1\": use --name, --state, --why, --link, --agent, --ref or --keep" ;;
    esac
  done
}

trim() {
  local text="$1"
  text="${text#"${text%%[![:space:]]*}"}"
  printf '%s' "${text%"${text##*[![:space:]]}"}"
}

row_line() {
  printf -- '- %s · %s: %s · %s%s · %s%s%s\n' "$row_name" "$row_state" "$row_why" "$row_link" \
    "${row_agent:+ · agent $row_agent}" "priority $row_priority" "${row_from:+ · from $row_from}" \
    "${row_ref:+ · ref $row_ref}"
}

line_of() {
  local row_name="${names[$1]}" row_state="${states[$1]}" row_why="${whys[$1]}" row_link="${links[$1]}" \
    row_agent="${agents[$1]}" row_priority="${priorities[$1]}" row_from="${froms[$1]}" row_ref="${refs[$1]}"
  row_line
}

state_rank() {
  case "$1" in
    "needs you") echo 0 ;;
    waiting*) echo 2 ;;
    *) echo 1 ;;
  esac
}

# ordered: the open goals' indexes in band order
ordered() {
  local i
  for ((i = 0; i < ${#names[@]}; i++)); do
    printf '%s\t%s\n' "${priorities[$i]}" "$i"
  done | sort -t "$TAB" -k1,1nr -k2,2n | cut -f2
}

# number_priorities: gives each goal still holding p1, p2 or p3 a number below every numbered goal, in the order
# the band showed them (state, then p1 first, then the order added); with none numbered the last takes 1
number_priorities() {
  local i lowest="" next lettered=()
  for ((i = 0; i < ${#names[@]}; i++)); do
    if [[ ${priorities[$i]} =~ ^p[123]$ ]]; then
      lettered+=("$(state_rank "${states[$i]}")$TAB${priorities[$i]#p}$TAB$i")
    elif [ -z "$lowest" ] || [ "${priorities[$i]}" -lt "$lowest" ]; then
      lowest="${priorities[$i]}"
    fi
  done
  [ ${#lettered[@]} -gt 0 ] || return 0
  if [ -n "$lowest" ]; then next=$((lowest - 1)); else next=${#lettered[@]}; fi
  for i in $(printf '%s\n' "${lettered[@]}" | sort -t "$TAB" -k1,1n -k2,2n -k3,3n | cut -f3); do
    priorities[$i]="$next"
    next=$((next - 1))
  done
}

# goal_lines: the open goals in band order, then the refused lines
goal_lines() {
  local i
  for i in $(ordered); do line_of "$i"; done
  for ((i = 0; i < ${#refused[@]}; i++)); do echo "${refused[$i]}"; done
}

save() {  # [<index to leave out>]
  local i tmp="$file.tmp.$$"
  number_priorities
  {
    echo "$HEADER"
    for ((i = 0; i < ${#names[@]}; i++)); do
      [ "$i" != "${1-}" ] || continue
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${names[$i]}" "${states[$i]}" "${whys[$i]}" "${links[$i]}" \
        "${agents[$i]}" "${priorities[$i]}" "${froms[$i]}" "${refs[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$file"
}

needs_log() {
  [ -f "$log" ] || die "no log at $log: run open-log.sh first"
  grep -q '^\*\*Goals\*\*' "$log" || die "$log has no **Goals** line: add one under ## Current state, then render"
}

render() {
  local lines tmp="$log.tmp.$$"
  lines="$(goal_lines)"
  GOALS_HEAD="**Goals** (written by goals.sh from $(basename "$file"): change them with it, never here)" \
    GOALS_LINES="${lines:-- none}" awk '
      !done && /^\*\*Goals\*\*/ { print ENVIRON["GOALS_HEAD"]; print ENVIRON["GOALS_LINES"]; skip = done = 1; next }
      skip && (/^\*\*/ || /^#/) { skip = 0; print "" }
      skip { next }
      { print }
    ' "$log" > "$tmp" && mv "$tmp" "$log"
}

commit() {  # <what happened> <index>
  save && render
  [ -z "${2-}" ] && echo "$1" || echo "$1: $(line_of "$2")"
}

add() {
  [ $# -ge 1 ] || die "add needs a name: add <name> --state <state> --why <why>"
  local r
  row_name="$(trim "$1")"
  shift
  options "$@"
  [ "$has_state" = 1 ] && [ "$has_why" = 1 ] || die "add needs --state and --why"
  [ "$has_keep" = 0 ] || die "add takes no --keep: a new goal has no old step whose link or ref it keeps"
  row_state="$(trim "$given_state")" row_why="$(trim "$given_why")" row_agent="$(trim "$given_agent")"
  row_priority=1 row_from=""
  [ ${#names[@]} = 0 ] || row_priority=$(($(printf '%s\n' "${priorities[@]}" | sort -n | head -n 1) - 1))
  resolve_ref "$(trim "$given_ref")" || die "$problem"
  ! is_topic_ref "$found_ref" || found_ref=""
  check_kind || die "$problem"
  row_ref="$found_ref"
  read_why "$row_why"
  row_link="$(trim "$given_link")"
  check_row || die "$problem"
  index_of "$row_name" > /dev/null && die "a goal named \"$row_name\" is open: change it with set"
  check_topic || die "$problem"
  check_page_next || die "$problem"
  check_shape "${found_ref:+1}" || die "$problem"
  needs_log
  track_kind
  r="$(refused_at "$row_name")" && unrefuse "$r"
  append
  commit added $((${#names[@]} - 1))
  list_ref "$row_name" "$found_ref"
}

set_goal() {
  [ $# -ge 2 ] || die "set needs a name and at least one of --name, --state, --why, --link, --agent, --ref"
  local i r="" text was_state ref_given=""
  if i="$(index_of "$(trim "$1")")"; then
    row_name="${names[$i]}" row_state="${states[$i]}" row_why="${whys[$i]}" row_link="${links[$i]}"
    row_agent="${agents[$i]}" row_priority="${priorities[$i]}" row_from="${froms[$i]}" row_ref="${refs[$i]}"
  elif r="$(refused_at "$(trim "$1")")"; then
    text="${refused[$r]#- }"
    parse_line "${text%"$REFUSED"*}"
  else
    die "no open goal named \"$1\"; open: $(open_names)"
  fi
  shift
  options "$@"
  was_state="$row_state"
  [ "$has_name" = 0 ] || row_name="$(trim "$given_name")"
  [ "$has_state" = 0 ] || row_state="$(trim "$given_state")"
  [ "$has_why" = 0 ] || row_why="$(trim "$given_why")"
  [ "$has_agent" = 0 ] || row_agent="$(trim "$given_agent")"
  if [ "$has_ref" = 1 ]; then
    resolve_ref "$(trim "$given_ref")" || die "$problem"
    ! is_topic_ref "$found_ref" || found_ref=""
    check_kind || die "$problem"
    row_ref="$found_ref" ref_given="${found_ref:+1}"
  else
    keep_ref
    ! is_topic_ref "$row_ref" || row_ref=""
  fi
  if [ "$row_state" != running ]; then
    [ "$has_agent" = 1 ] || row_agent=""
  elif [ "$was_state" != running ] && [ "$has_agent" = 0 ]; then
    die "$NEEDS_AGENT"
  fi
  read_why "$row_why"
  [ "$has_link" = 0 ] || row_link="$(trim "$given_link")"
  check_row || die "$problem"
  index_of "$row_name" "$i" > /dev/null && die "a goal named \"$row_name\" is open already"
  check_topic || die "$problem"
  check_page_next || die "$problem"
  check_shape "$ref_given" || die "$problem"
  [ -n "$r" ] || [ "$row_why" = "${whys[$i]}" ] || [ "$has_link$has_ref$has_keep" != 000 ] \
    || die "why changes, but its link, $row_link, and 📄 $row_ref still open the old step: give --link or --ref for" \
      "the new one, or --keep if they still lead to it"
  needs_log
  track_kind
  if [ -n "$r" ]; then
    unrefuse "$r"
    append
    commit set $((${#names[@]} - 1))
    list_ref "$row_name" "${ref_given:+$row_ref}"
    return
  fi
  names[$i]="$row_name" states[$i]="$row_state" whys[$i]="$row_why" links[$i]="$row_link"
  agents[$i]="$row_agent" priorities[$i]="$row_priority" refs[$i]="$row_ref"
  commit set "$i"
  list_ref "$row_name" "${ref_given:+$row_ref}"
  [ "$was_state" != "needs you" ] || [ "$row_state" = "needs you" ] || clear_page_next "$row_name"
}

drop() {
  [ $# -eq 1 ] || die "drop takes one goal name"
  local i r name text
  if i="$(index_of "$(trim "$1")")"; then
    needs_log
    name="${names[$i]}"
    save "$i" && load && render && echo "dropped: $name"
    ! find_topic "$name" 2> /dev/null || clear_page_next "$name"
  elif r="$(refused_at "$(trim "$1")")"; then
    needs_log
    text="${refused[$r]#- }"
    unrefuse "$r"
    render && echo "dropped: ${text%% · *}"
  else
    die "no open goal named \"$1\"; open: $(open_names)"
  fi
}

# pick <name>: the goal takes the highest priority + 1, unless it alone has the highest already
pick() {
  [ $# -eq 1 ] || die "pick takes one goal name"
  local i j was highest
  i="$(index_of "$(trim "$1")")" || die "no open goal named \"$1\"; open: $(open_names)"
  needs_log
  was="${priorities[$i]}" highest="$(printf '%s\n' "${priorities[@]}" | sort -n | tail -n 1)"
  for ((j = 0; j < ${#names[@]}; j++)); do
    [ "$j" = "$i" ] || [ "${priorities[$j]}" != "$highest" ] || priorities[$i]=$((highest + 1))
  done
  [ "${priorities[$i]}" != "$was" ] || { echo "on top already: $(line_of "$i")"; return 0; }
  commit picked "$i"
}

closing() {
  local picked p i next="" other="" lines="" running="" list="" text
  for ((i = 0; i < ${#refused[@]}; i++)); do
    text="${refused[$i]#- }"
    list+="${list:+, }${text%% · *}"
  done
  [ -z "$list" ] || die "refused goals would be missing from these lines; fix each with set or drop: $list"
  picked="$(trim "${1-}")"
  picked="${picked#Picked goal: }"
  p="$(index_of "$picked")" || p=""
  [ -z "$p" ] || [ "${states[$p]}" != "needs you" ] || next="$p"
  for i in $(ordered); do
    [ -n "$next" ] || [ "$i" = "$p" ] || [ "${states[$i]}" != "needs you" ] || next="$i"
    [ -n "$other" ] || [ "$i" = "$p" ] || other="$i"
    case "${states[$i]}" in
      "needs you") lines+="- $(goal_head "$i"): ${whys[$i]}$(ref_note "$i")"$'\n' ;;
      running) running+="${running:+ · }${names[$i]}" ;;
    esac
  done
  next="${next:-${other:-$p}}"
  if [ -z "$lines" ]; then
    echo "Needs you: nothing."
  else
    echo "**Needs you:**"
    printf '%s' "$lines"
  fi
  printf '\nRunning: %s\n\n' "${running:-none.}"
  if [ -z "$next" ]; then
    echo "Next: nothing open."
  else
    echo "Next: $(goal_head "$next") — ${whys[$next]}$(ref_note "$next")"
  fi
}

# link_label <url>: link_text, what the link is, read off the URL ("PR #97", "issue #8", "compare"), and link_num,
# its number; false, both empty, for any other URL, a ticket's included
link_label() {
  link_text="" link_num=""
  if [[ $1 =~ ^https://github\.com/[^/]+/[^/]+/(pull|issues)/([0-9]+) ]]; then
    link_num="${BASH_REMATCH[2]}"
    [ "${BASH_REMATCH[1]}" = pull ] && link_text="PR #$link_num" || link_text="issue #$link_num"
  elif [[ $1 =~ ^https://github\.com/[^/]+/[^/]+/compare/ ]]; then
    link_text="compare"
  fi
  [ -n "$link_text" ]
}

# goal_head <index>: the goal's name, a link to the goal's link when it has one, led by what the link is; the
# reply's first words, as the band draws the name
goal_head() {
  if [ -z "${links[$1]}" ]; then
    printf '%s' "${names[$1]}"
  elif link_label "${links[$1]}"; then
    printf '[%s: %s](%s)' "$link_text" "${names[$1]}" "${links[$1]}"
  else
    printf '[%s](%s)' "${names[$1]}" "${links[$1]}"
  fi
}

# ref_note <index>: ` · [📄](<file>)` for a goal with a ref, linking the file the band's button opens by its absolute
# path, spaces encoded so the link holds; empty otherwise
ref_note() {
  local path="$refs_folder/${refs[$1]}"
  [ -z "${refs[$1]}" ] || printf ' · [📄](%s)' "${path// /%20}"
}

status_table() {
  local i
  echo '| Goal | State |'
  echo '|---|---|'
  for i in $(ordered); do printf '| %s | %s: %s |\n' "${names[$i]}" "${states[$i]}" "${whys[$i]//|/\\|}"; done
}

# recorded_title <name>: the title of a topic of that name, open or closed, any case, as a goal dropped earlier still
# names its topic
recorded_title() {
  awk -F "$TAB" -v wanted="$(lower "$1")" 'NR > 1 && tolower($1) == wanted { print $1; found = 1; exit }
    END { exit !found }' "$(dirname "$log")/topics.tsv" 2> /dev/null
}

# re_line <--re value>: what the reply answers, as its first line shows it: "**You, HH:MM:** <the user's words, cut
# at a word to about 100 characters>", or "**<goal>:** an agent's result" for an open goal, or one dropped earlier,
# any case
re_line() {
  local given words cut="" word i
  given="$(trim "$(printf '%s' "$1" | tr '\t\r\n' '   ' | tr -s ' ')")"
  [ -n "$given" ] || die "reply needs --re: \"HH:MM <the user's words>\" it answers, or the goal a worker's result moved"
  if [[ $given =~ ^([01][0-9]|2[0-3]):[0-5][0-9]\ (.+)$ ]]; then
    words="${BASH_REMATCH[2]}"
    if [ "$(char_count "$words")" -le "$MAX_RE_CHARS" ]; then
      cut="$words"
    else
      for word in $words; do
        [ "$(char_count "$cut${cut:+ }$word")" -le "$MAX_RE_CHARS" ] || break
        cut+="${cut:+ }$word"
      done
      cut="${cut:-${words:0:$MAX_RE_CHARS}}…"
    fi
    printf '**You, %s:** %s' "${given:0:5}" "$cut"
  elif i="$(index_of "$given")"; then
    printf "**%s:** an agent's result" "${names[$i]}"
  elif word="$(recorded_title "$given")"; then
    printf "**%s:** an agent's result" "$word"
  else
    die "--re \"$given\" is neither \"HH:MM <the user's words>\" nor a goal of today; open: $(open_names)"
  fi
}

printed_versions() {
  [ -f "$replies_file" ] || return 0
  awk -F "$TAB" '$1 == "printed" { print $2 }' "$replies_file"
}

# printed_parts: per thread, the most parts a reply printed of it, "<name>\037<parts>" a line
printed_parts() {
  [ -f "$replies_file" ] || return 0
  awk -F "$TAB" '$1 == "printed" && $3 != "" && $4 + 0 > most[$3] { most[$3] = $4 + 0 }
    END { for (name in most) printf "%s\037%d\n", name, most[name] }' "$replies_file"
}

# seen_versions: the thread versions the user has seen, one per line: printed by a run the band showed in a session,
# then a message the user sent there, or carried from a day they saw it on. Rows an earlier version wrote (reply,
# say, delivered, carried, from) are skipped.
seen_versions() {
  [ -f "$replies_file" ] || return 0
  awk -F "$TAB" '
    $1 == "carried-seen" { seen[$2] = 1; next }
    $1 == "run" { n++; next }
    $1 == "printed" && n { printed[n] = printed[n] " " $2; next }
    $1 == "shown" && n { by[n] = $2; next }
    $1 == "seen" && $2 != "" {
      for (i = 1; i <= n; i++) {
        if (by[i] != $2) continue
        k = split(printed[i], list, " ")
        for (j = 1; j <= k; j++) seen[list[j]] = 1
      }
    }
    END { for (v in seen) print v }
  ' "$replies_file"
}

# next_version: the number a thread's new rows take, above every one in the threads file and every one printed, so a
# thread removed and added again is never taken as seen
next_version() {
  cat "$threads_file" "$replies_file" 2> /dev/null | awk -F "$TAB" '
    $1 == "thread" && $3 + 0 > max { max = $3 + 0 }
    ($1 == "printed" || $1 == "carried-seen") && $2 + 0 > max { max = $2 + 0 }
    END { print max + 1 }'
}

# stored_thread <name>: the name of the thread in the file of that name, any case; fails when there is none
stored_thread() {
  [ -f "$threads_file" ] || return 1
  awk -F "$TAB" -v want="$(lower "$(trim "$1")")" '$1 == "thread" && tolower($2) == want { print $2; found = 1; exit }
    END { exit !found }' "$threads_file"
}

open_threads() {
  local list
  list="$(awk -F "$TAB" '$1 == "thread" { print $2 }' "$threads_file" 2> /dev/null | paste -sd , - | sed 's/,/, /g')"
  echo "${list:-no thread yet}"
}

# thread_title <name>: thread_name, the title of the open topic of that name in any case, or none; sets problem and
# fails when no open topic has it
thread_title() {
  local i wanted open=""
  wanted="$(lower "$(trim "$1")")"
  thread_name="" problem=""
  [ "$wanted" != none ] || { thread_name=none; return 0; }
  load_topics
  for ((i = 0; i < ${#topic_titles[@]}; i++)); do
    [ "$(lower "${topic_titles[$i]}")" != "$wanted" ] || { thread_name="${topic_titles[$i]}"; return 0; }
    open+="${open:+, }${topic_titles[$i]}"
  done
  problem="no open topic is named \"$(trim "$1")\": a thread is an open topic's, or none; open: ${open:-none}"
  return 1
}

# thread_lines <add|edit|append> <arguments>: thread_re, what the thread answers, from --re, and thread_says, a say
# row per line of --say, each after a line break; drop_unseen from edit's --drop-unseen; page_kind from --page, with
# the --re and --say given kept in page_re and page_says for the page. Dies when --re or every line is missing, or a
# line outside a fenced block is a heading, as the reply draws one per thread
thread_lines() {
  local sub="$1" given="" has_re=0 says=() say line fence=0 any=0
  shift
  drop_unseen=0 page_kind=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --re | --say | --page)
        [ $# -ge 2 ] || die "$1 needs a value"
        case "$1" in
          --re) given="$2" has_re=1 ;;
          --say) says+=("$2") ;;
          *) page_kind="$2" ;;
        esac
        shift 2
        ;;
      --drop-unseen) [ "$sub" = edit ] && drop_unseen=1 && shift || die "thread $sub takes no --drop-unseen" ;;
      *) die "unknown argument \"$1\": thread $sub takes --re, --say and --page" ;;
    esac
  done
  page_re="$given" page_says=(${says[@]+"${says[@]}"})
  [ "$has_re" = 1 ] && [ -n "$(trim "$given")" ] \
    || die "thread $sub needs --re: \"HH:MM <the user's words>\" it answers, or the goal a worker's result moved"
  thread_re="$(re_line "$given")" || exit 1
  thread_says=""
  for say in ${says[@]+"${says[@]}"}; do
    while IFS= read -r line; do
      if [[ $line =~ $FENCE_LINE ]]; then
        fence=$((1 - fence))
      elif [ "$fence" = 0 ] && [[ $line =~ $HEADING_LINE ]]; then
        die "line \"$line\" is a heading: the reply heads each thread itself; write it without the #"
      fi
      [[ ! $line =~ [^[:space:]] ]] || any=1
      thread_says+=$'\n'"say$TAB$line"
    done <<< "$say"
  done
  [ "$any" = 1 ] || die "thread $sub needs --say: at least one line"
}

# page_reply <thread name>: with --page, the lines just given as the topic's last reply on its page, refused before
# the thread is written when topics.sh refuses them
page_reply() {
  local say args=()
  [ -n "$page_kind" ] || return 0
  [ "$1" != none ] || die "--page records a topic's last reply: the none thread has no topic"
  for say in ${page_says[@]+"${page_says[@]}"}; do args+=(--say "$say"); done
  bash "$(dirname "$0")/topics.sh" "$log" reply "$1" --kind "$page_kind" --re "$page_re" ${args[@]+"${args[@]}"} \
    > /dev/null || exit 1
}

# write_threads append|replace|remove <name> [<rows>]: the threads file with that thread's rows appended, replaced in
# place or removed, every other row as it was
write_threads() {
  local tmp="$threads_file.tmp.$$"
  { [ -f "$threads_file" ] || : > "$threads_file"; } 2> /dev/null || die "could not write $threads_file"
  ROWS="${3-}" awk -F "$TAB" -v mode="$1" -v want="$(lower "$2")" '
    $1 == "thread" { on = (tolower($2) == want); if (on && mode == "replace") print ENVIRON["ROWS"] }
    !on { print }
    END { if (mode == "append") print ENVIRON["ROWS"] }
  ' "$threads_file" > "$tmp" && mv "$tmp" "$threads_file"
}

thread_add() {
  thread_title "${1-}" || die "$problem"
  shift
  thread_lines add "$@"
  ! stored_thread "$thread_name" > /dev/null || die "thread \"$thread_name\" is open: replace its lines with thread edit"
  page_reply "$thread_name"
  write_threads append "$thread_name" "thread$TAB$thread_name$TAB$(next_version)$TAB$thread_re$thread_says"
  echo "added thread: $thread_name"
}

# keep_unseen <name> <1 to drop>: dies when the thread holds a version the user has not seen and dropping it was not
# asked for, as an edit or a remove would lose it unread
keep_unseen() {
  local version
  [ "$2" != 1 ] || return 0
  version="$(awk -F "$TAB" -v name="$1" '$1 == "thread" && $2 == name { print $3; exit }' "$threads_file")"
  ! seen_versions | grep -qxF "$version" || return 0
  die "thread \"$1\" holds lines you have not seen: add yours with thread append, or pass --drop-unseen to drop them"
}

thread_edit() {
  local name
  name="$(stored_thread "${1-}")" || die "no thread \"$(trim "${1-}")\"; open: $(open_threads)"
  shift
  thread_lines edit "$@"
  keep_unseen "$name" "$drop_unseen"
  page_reply "$name"
  write_threads replace "$name" "thread$TAB$name$TAB$(next_version)$TAB$thread_re$thread_says"
  echo "edited thread: $name"
}

# thread_append <name> <arguments>: the thread as it stands under a new version, then a part row with what this turn
# answers and its lines
thread_append() {
  local name head rest
  name="$(stored_thread "${1-}")" || die "no thread \"$(trim "${1-}")\"; open: $(open_threads)"
  shift
  thread_lines append "$@"
  rest="$(awk -F "$TAB" -v name="$name" '$1 == "thread" { on = ($2 == name); if (on) { print $4; next } } on' \
    "$threads_file")"
  head="${rest%%$'\n'*}" rest="${rest#"$head"}"
  page_reply "$name"
  write_threads replace "$name" \
    "thread$TAB$name$TAB$(next_version)$TAB$head$rest"$'\n'"part$TAB$thread_re$thread_says"
  echo "appended to thread: $name"
}

thread_remove() {
  local name
  name="$(stored_thread "${1-}")" || die "no thread \"$(trim "${1-}")\"; open: $(open_threads)"
  case "${2-}" in
    "" | --drop-unseen) keep_unseen "$name" "${2:+1}" ;;
    *) die "unknown argument \"$2\": thread remove takes the thread's name, then --drop-unseen or nothing" ;;
  esac
  write_threads remove "$name"
  echo "removed thread: $name"
}

thread_list() {
  [ -s "$threads_file" ] || { echo 'no thread yet'; return 0; }
  SEEN="$(seen_versions | paste -sd ' ' -)" awk -F "$TAB" '
    BEGIN { k = split(ENVIRON["SEEN"], list, " "); for (i = 1; i <= k; i++) seen[list[i]] = 1 }
    $1 == "thread" { printf "- %s · %s · %s\n", $2, ($3 in seen ? "seen" : "unseen"), $4 }
    $1 == "part" { print "  > " $2 }
    $1 == "say" { print "  " substr($0, 5) }
  ' "$threads_file"
}

thread() {
  local sub="${1-}"
  [ $# = 0 ] || shift
  case "$sub" in
    add | edit | append | remove) needs_log && "thread_$sub" "$@" ;;
    list) thread_list ;;
    *) die "thread takes add, edit, append, remove or list: thread add <topic|none> --re <HH:MM words|goal> --say …" ;;
  esac
}

# threads all|unseen: a first line with the versions it prints, then every thread, or those whose version the user
# has not seen, in the order added: each under its heading, then each part, the line it answers quoted, then its lines
threads() {
  [ -f "$threads_file" ] || { echo; return 0; }
  SEEN="$(seen_versions | paste -sd ' ' -)" PRINTED="$(printed_versions | paste -sd ' ' -)" \
    PARTS="$(printed_parts)" REFS="$refs_folder" \
    awk -F "$TAB" -v mode="$1" -v other="$OTHER_THREAD" "$PARAGRAPHS"'
    BEGIN {
      k = split(ENVIRON["SEEN"], list, " "); for (i = 1; i <= k; i++) seen[list[i]] = 1
      k = split(ENVIRON["PRINTED"], list, " "); for (i = 1; i <= k; i++) printed[list[i]] = 1
      k = split(ENVIRON["PARTS"], list, "\n")
      for (i = 1; i <= k; i++) if (split(list[i], pair, "\037") == 2) shown[pair[1]] = pair[2]
    }
    $1 == "thread" { n++; name[n] = $2; version[n] = $3; parts[n] = 1; re[n, 1] = $4; next }
    $1 == "part" && n { re[n, ++parts[n]] = $2; next }
    $1 == "say" && n { part = n "." parts[n]; line[part, ++lines[part]] = substr($0, 5) }
    END {
      for (i = 1; i <= n; i++) {
        if (mode == "unseen" && (version[i] in seen)) continue
        if (mode == "new" && (version[i] in printed)) continue
        first = mode == "new" && shown[name[i]] + 0 < parts[i] ? shown[name[i]] + 1 : 1
        ids = ids (ids == "" ? "" : " ") version[i] ":" parts[i]
        text = text (text == "" ? "" : "\n\n") "### " (name[i] == "none" ? other : name[i])
        for (p = first; p <= parts[i]; p++) {
          text = text "\n\n> " re[i, p]
          body = paragraphs(i "." p)
          if (body != "") text = text "\n\n" body
        }
      }
      print ids
      if (text != "") print text
    }
  ' "$threads_file"
}

# workers_busy: whether the band's agents file lists an agent other than a coordinator running, waiting or pending
workers_busy() {
  [ -f "$agents_file" ] && awk -F "$TAB" '
    NR > 1 && $2 !~ /:coordinator$/ && $4 ~ /^(running|waiting|pending)$/ { busy = 1 }
    END { exit !busy }' "$agents_file"
}

# record_run <mode> <version:parts...>: the run and the thread versions it printed, each with its thread's name and
# its parts then, in the replies file, in one write, as the band appends to it too
record_run() {
  local entry printed version name
  entry="run$TAB$(date +%H:%M)$TAB$1"$'\n'
  for printed in $2; do
    version="${printed%%:*}"
    name="$(awk -F "$TAB" -v v="$version" '$1 == "thread" && $3 == v { print $2; exit }' "$threads_file")"
    entry+="printed$TAB$version$TAB$name$TAB${printed#*:}"$'\n'
  done
  printf '%s' "$entry" 2> /dev/null >> "$replies_file" || die "could not write $replies_file: nothing was printed"
}

# mark <session>: the command's line in the replies file; nothing while no reply is kept
mark() {
  [ $# = 1 ] && [[ $1 =~ $AGENT ]] || die "$command takes the session's id"
  [ ! -f "$replies_file" ] || printf '%s\t%s\n' "$command" "$1" >> "$replies_file" || die "could not write $replies_file"
}

# carry_threads <earlier log> <its day>: the earlier day's threads not here yet: of a topic still open, and any the user
# had not seen, a none or a closed topic's too, each as a new version, the time of what each part answers stamped with
# that day; one they had seen stays seen. threads_note says how many, and names those left
carry_threads() {
  local from="${1%.md}.threads.tsv" name version seen keep="" known="" left="" count=0
  threads_note=""
  [ -f "$from" ] || return 0
  seen=" $(replies_file="${1%.md}.replies.tsv" seen_versions | paste -sd ' ' -) "
  while IFS="$TAB" read -r name version; do
    if stored_thread "$name" > /dev/null; then
      continue
    elif [[ $seen != *" $version "* ]] || { [ "$name" != none ] && thread_title "$name"; }; then
      keep+="$name"$'\n' count=$((count + 1))
      [[ $seen != *" $version "* ]] || known+="$name"$'\n'
    else
      left+="${left:+, }$name"
    fi
  done < <(awk -F "$TAB" '$1 == "thread" { print $2 "\t" $3 }' "$from")
  [ -z "$keep" ] || KEEP="$keep" KNOWN="$known" awk -F "$TAB" -v version="$(next_version)" -v day="$2" \
    -v marks="$replies_file" '
    function stamped(re) {
      if (re ~ /^\*\*You, [0-9][0-9]:[0-9][0-9]:\*\*/) sub(/^\*\*You, /, "**You, " day " ", re)
      return re
    }
    BEGIN {
      k = split(ENVIRON["KEEP"], list, "\n"); for (i = 1; i <= k; i++) keep[list[i]] = 1
      k = split(ENVIRON["KNOWN"], list, "\n"); for (i = 1; i <= k; i++) known[list[i]] = 1
    }
    $1 == "thread" {
      on = ($2 in keep)
      if (!on) next
      printf "thread\t%s\t%d\t%s\n", $2, version, stamped($4)
      if ($2 in known) printf "carried-seen\t%d\n", version >> marks
      version++
      next
    }
    on && $1 == "part" { printf "part\t%s\n", stamped($2); next }
    on { print }
  ' "$from" 2> /dev/null >> "$threads_file" || die "could not write $threads_file"
  [ "$count" = 0 ] && [ -z "$left" ] || threads_note="; threads: $count carried${left:+, left: $left}"
}

reply() {
  local picked="" status=0 mode=all block printed versions text="" tmp="${log%.md}.reply.md.tmp.$$"
  while [ $# -gt 0 ]; do
    case "$1" in
      --picked)
        [ $# -ge 2 ] || die "--picked needs a value"
        picked="$2"
        shift 2
        ;;
      --status) status=1 && shift ;;
      --new) mode=new && shift ;;
      --say | --re) die "reply takes no $1: put the lines in their thread with thread add, edit or append, then reply" ;;
      *) die "unknown argument \"$1\": use --picked or --status" ;;
    esac
  done
  needs_log
  block="$(closing "$picked")" || exit 1
  [ "$status" = 0 ] || mode=unseen
  [ "$mode" = new ] || ! workers_busy || mode=unseen
  printed="$(threads "$mode")" || exit 1
  versions="${printed%%$'\n'*}"
  printed="${printed#"$versions"}" printed="${printed#$'\n'}"
  [ "$mode" != new ] || [ -n "$printed" ] || die "nothing new: every thread was printed as it stands"
  [ "$mode" = all ] || [ "$status" = 1 ] || [ -n "$printed" ] \
    || die "nothing to send: you have seen every thread as it stands; add to the thread this answers first"
  [ "$status" = 0 ] || text="$(status_table)"
  [ -z "$printed" ] || text+="${text:+$'\n\n'}$printed"
  text+="${text:+$'\n\n'}$block"
  record_run "$mode" "$versions"
  printf '%s\n' "$text" > "$tmp" && mv "$tmp" "${log%.md}.reply.md"
  printf '%s\n' "$text"
}

turns_text() { [ "$1" = 1 ] && echo '1 turn' || echo "$1 turns"; }

turn_add() {
  local trigger="" title="" quote="" cost="" avoid="" turns=1 key value number
  while [ $# -gt 0 ]; do
    case "$1" in
      --trigger | --title | --quote | --cost | --avoid | --turns)
        [ $# -ge 2 ] || die "$1 needs a value"
        key="${1#--}" value="$(trim "$2")"
        eval "$key=\"\$value\""
        shift 2
        ;;
      *) die "unknown argument \"$1\": use --trigger, --title, --quote, --cost, --avoid or --turns" ;;
    esac
  done
  case "$trigger" in
    re-ask | correction | blocked | band) ;;
    *) die "trigger \"$trigger\" is not re-ask, correction, blocked or band" ;;
  esac
  for key in title quote cost avoid; do
    eval "value=\"\$$key\""
    [ -n "$value" ] || die "turn add needs --$key"
    case "$value" in *$'\n'* | *$'\r'*) die "--$key has a line break: one line" ;; esac
  done
  value="$(char_count "$title")"
  [ "$value" -le "$MAX_TURN_TITLE_CHARS" ] \
    || die "title has $value characters, at most $MAX_TURN_TITLE_CHARS: the one thing that happened"
  [[ $turns =~ ^[1-9][0-9]?$ ]] || die "turns \"$turns\" is not a number from 1 to 99"
  [ -f "$turns_file" ] || printf '%s\n' "$TURNS_INTRO" 2> /dev/null > "$turns_file" || die "$TURN_NOT_WRITTEN"
  number="$(awk '/^## X-[0-9]+ / { n = substr($2, 3) + 0; if (n > max) max = n } END { printf "X-%03d", max + 1 }' \
    "$turns_file")"
  {
    printf '\n## %s | %s — %s\n\n' "$number" "$day" "$title"
    printf -- '- Trigger: %s — "%s"\n' "$trigger" "$quote"
    printf -- '- Cost: %s — %s\n' "$(turns_text "$turns")" "$cost"
    printf -- '- Avoidable by: %s\n' "$avoid"
  } 2> /dev/null >> "$turns_file" || die "$TURN_NOT_WRITTEN"
  echo "added: $number · $trigger · $title"
}

turn_summary() {
  [ $# = 0 ] || die "turn summary takes no arguments"
  { [ ! -f "$turns_file" ] || cat "$turns_file"; } | awk -v day="$day" -v file="$turns_file" '
    /^## X-[0-9]+ \| / {
      on = ($4 == day)
      if (on) { n++; id[n] = $2; title[n] = $0; sub(/^## [^—]*— /, "", title[n]); turns[n] = 1 }
      next
    }
    on && /^- Trigger: / { trigger[n] = $3 }
    on && /^- Cost: [0-9]+ turns? / { turns[n] = $3 + 0 }
    on && /^- Avoidable by: / { avoid[n] = substr($0, length("- Avoidable by: ") + 1) }
    END {
      split("re-ask correction blocked band", order, " ")
      for (i = 1; i <= n; i++) { total += turns[i]; by[trigger[i]] += turns[i] }
      if (!n) { print "Extra turns today: none · " file; exit }
      line = "Extra turns today: " total
      for (k = 1; k <= 4; k++) if (by[order[k]]) line = line " · " order[k] " " by[order[k]]
      print line " · " file
      for (shown = 0; shown < 3 && shown < n; shown++) {
        best = 0
        for (i = 1; i <= n; i++) if (!used[i] && (!best || turns[i] > turns[best])) best = i
        used[best] = 1
        cost = turns[best] > 1 ? ", " turns[best] " turns" : ""
        print "- " id[best] " " trigger[best] cost ": " title[best] " → " avoid[best]
      }
    }'
}

turn() {
  local command="${1-}"
  [ $# = 0 ] || shift
  [[ $day =~ $DAY ]] || die "turn takes the day's log, <logs>/YYYY-MM-DD.md"
  case "$command" in
    add) turn_add "$@" ;;
    summary) turn_summary "$@" ;;
    *) die "turn takes add --trigger <trigger> --title … --quote … --cost … --avoid … [--turns <n>], or summary" ;;
  esac
}

# take <first day, or empty> <the goal's line, shown if refused>: the row_ variables into the file, unless a goal
# of that name is open; refused when problem is set already, the goal is running (refused without its agent, which
# ended with its session) or the row breaks the schema
take() {
  local r taking=1
  ! index_of "$row_name" > /dev/null || return 0
  row_from="${row_from:-$1}"
  read_why "$row_why"
  [ -n "$row_link" ] || row_link="$why_link"
  if [ -z "$problem" ] && drop_own_link; then
    echo "goals: $row_name: the why's link to the goal's own link dropped; the name carries it"
    read_why "$row_why"
  fi
  if [ -z "$problem" ] && [ "$row_state" = running ]; then
    row_agent="" problem="$AGENT_ENDED"
    refuse "$(row_line | cut -c3-)"
    return 0
  fi
  [ -n "$problem" ] || keep_ref
  [ -n "$problem" ] || ! is_topic_ref "$row_ref" || row_ref=""
  [ -n "$problem" ] || check_row || true
  [ -n "$problem" ] || check_topic || true
  if [ -n "$problem" ]; then
    refuse "$2"
    return 0
  fi
  r="$(refused_at "$row_name")" && unrefuse "$r"
  append
  taken=$((taken + 1))
}

# take_lines <log> <first day, or empty> [refused]: each goal line under that log's Goals, parsed; with refused,
# only the lines marked refused
take_lines() {
  local line text
  while IFS= read -r line; do
    case "$line" in
      "- none" | "- none yet") continue ;;
      *"$REFUSED"*) ;;
      "- "*) [ -z "${3-}" ] || continue ;;
      *) [ -n "${3-}" ] || echo "goals: skipped \"$line\": not a goal line"; continue ;;
    esac
    text="${line#- }"
    text="${text%"$REFUSED"*}"
    parse_line "$text"
    [ -z "$2" ] || [ "$row_from" != "" ] || text+=" · from $2"
    take "$2" "$text"
  done < <(goal_section "$1")
}

refused_note() {
  [ "$refused_count" = 0 ] || echo "; refused $refused_count, kept in the log's Goals lines: fix each with set or drop"
}

carry() {
  [ $# -eq 1 ] || die "carry takes the earlier day's log"
  local earlier="$1" day line
  day="$(basename "$earlier" .md)"
  [[ $day =~ $DAY ]] || die "carry takes a daily log, <logs>/YYYY-MM-DD.md"
  needs_log
  taken=0 refused_count=0
  if [ -f "${earlier%.md}.goals.tsv" ]; then
    check_header "${earlier%.md}.goals.tsv"
    while IFS= read -r line; do
      split_row "$line"
      problem="" row_from="${row_from:-$day}"
      take "$day" "$(row_line | cut -c3-)"
    done < <(rows "${earlier%.md}.goals.tsv")
    take_lines "$earlier" "$day" refused
  else
    take_lines "$earlier" "$day"
  fi
  save && render
  carry_threads "$earlier" "$day"
  echo "goals: carried $taken from $day$(refused_note)$threads_note"
}

import_goals() {
  [ $# -eq 1 ] || die "import takes the log whose Goals lines it reads"
  [ -f "$1" ] || die "no log at $1"
  needs_log
  taken=0 refused_count=0
  take_lines "$1" ""
  save && render
  echo "goals: imported $taken from $(basename "$1")$(refused_note)"
}

case "$command" in
  add) general_only "A new goal"
    not_a_lane_name "${1-}" ;;
  set) own_lane_only "${1-}"
    [[ " $* " != *" --name "* ]] || general_only "A rename"
    [[ " $* " != *" --name "* ]] || not_a_lane_name "$(printf '%s\n' "$@" | sed -n '/^--name$/{n;p;}')" ;;
  drop) own_lane_only "${1-}" ;;
  thread) case "${1-}" in
      list) ;;
      *) if [ "${2-}" = none ]; then general_only "The none thread"; else own_lane_only "${2-}"; fi ;;
    esac ;;
  reply) no_lane "The band prints the reply: end your turn with REPLY (or REPLY --status), nothing else" ;;
  shown | seen | pick) no_lane "$command is the band's" ;;
  carry | import) day_only "$command" ;;
esac
case "$command" in
  list | closing) ;;
  thread | turn) [ "${1-}" = list ] || [ "${1-}" = summary ] || take_write_lock "$(dirname "$log")" ;;
  *) take_write_lock "$(dirname "$log")" ;;
esac
case "$command" in
  turn) turn "$@"; exit ;;
  shown | seen) mark "$@"; exit ;;
esac
load
load_refused
if [ "$command" != import ] && never_imported; then
  die "$(basename "$log") has Goals lines and no goals file yet: run goals.sh $log import $log first"
fi
case "$command" in
  import) import_goals "$@" ;;
  add) add "$@" ;;
  set) set_goal "$@" ;;
  drop) drop "$@" ;;
  pick) pick "$@" ;;
  list) lines="$(goal_lines)" && echo "${lines:-- none}" ;;
  render) needs_log && render && echo "rendered ${#names[@]} goals into $log" ;;
  closing) closing "$@" ;;
  reply) reply "$@" ;;
  thread) thread "$@" ;;
  carry) carry "$@" ;;
  *) usage >&2; die "unknown command \"$command\"" ;;
esac
