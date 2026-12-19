#!/usr/bin/env bash
# The topics, their projects and the user's releases, and their only writer: topics.tsv, pages.tsv, projects.tsv,
# releases.tsv and release-prs.tsv in the logs folder, rendered after every change into the references folder:
# topics.md, topics-archive.md and releases.md in the folder itself, each project's file in projects/, each release's
# file in releases/ and each topic's page in topics/. A page is the user's and is written whole from the tsv files:
# what the user does next, the last reply they were given, the drafts they send, the files made for them or others,
# what changes for the people using the product, the resources (ticket, PRs, the request, documents) and the open
# questions, nothing else. What the coordinator keeps for itself (steps, state, traps) is the topic's notes, a file of
# the same name in <logs>/notes, which no command here reads the shape of. A rendered file is written only when its
# text changed. Each list in those files is one line per item, a draft's and a reply's lines together. A value
# outside the shape below is refused with one
# line saying what to fix, and nothing is written. Every write holds the logs folder's write lock (lock.sh). A
# coordinator runs it with ORCHESTRATOR_LANE (lane-scope.sh): a goal's lane changes its own topic only; add, rename,
# project and releases run in the general lane.
#   topics.sh <log> add <title> [--ticket <id|url>]... [--pr <url>]... [--via <prefix> --link <target> --say <text>]
#   topics.sh <log> rename <title> <new title>
#   topics.sh <log> status <title> --via <prefix> --link <target> --say <text> [--date YYYY-MM-DD]
#   topics.sh <log> ticket <title> <id|url>
#   topics.sh <log> pr <title> <url>
#   topics.sh <log> change add <title> --say <text>
#   topics.sh <log> change set <title> <n> --say <text>
#   topics.sh <log> change drop <title> <n>
#                                         the page's "Product changes", <n> as the page numbers them
#   topics.sh <log> resource add <title> --via Slack|Artifact|Doc --link <target> --say <label>
#   topics.sh <log> resource drop <title> <n>
#                                         the page's "Resources" after its tickets and PRs, which stay
#   topics.sh <log> question add <title> --for <person> --say <question>
#   topics.sh <log> question close <title> <n> --say <the answer>
#   topics.sh <log> question drop <title> <n>
#                                         the page's "Open questions"; a closed one leaves the page and stays, with
#                                         its answer, in what page prints
#   topics.sh <log> next add <title> --do review|meeting|browser|send|release|other --say <text> [--link <url>]
#   topics.sh <log> next drop <title> <n>
#   topics.sh <log> next clear <title>
#                                         the page's "What you do next": what the user does right away; goals.sh
#                                         clears it once the goal no longer needs the user
#   topics.sh <log> reply <title> --kind built|answered [--re "HH:MM <their words>"] --say <line>...
#                                         the page's "Last reply", one per topic, each replacing the one before;
#                                         goals.sh thread … --page writes it from the thread's own lines
#   topics.sh <log> draft add <title> --for <person> [--link <url>] --say <line>...
#   topics.sh <log> draft drop <title> <n>
#                                         the page's "Drafts to send": text the user sends someone, whole
#   topics.sh <log> file add <title> --for <person> --link <path|url> [--say <label>]
#   topics.sh <log> file drop <title> <n>
#                                         the page's "Files": a file made in this work for the user or someone else
#   topics.sh <log> page <title>          the page's path, the notes' path, the page's lists and the questions
#                                         answered: a lane's read of its topic; reads only
#   topics.sh <log> close <title>
#   topics.sh <log> reopen <title>
#   topics.sh <log> project add <name> --about <line>
#   topics.sh <log> project link|unlink <name> <title>
#   topics.sh <log> list                  the open topics, one line each, its page last as its path in the
#                                         references folder: the coordinator's read at a turn's start
#   topics.sh <log> check                 the open topics whose ticket the log names and whose status is older than
#                                         the log's day (stale), and those whose notes' **Next:** is the user's;
#                                         reads only
#   topics.sh <log> releases <owner/repo> [--tag <tag>]
#                                         records the signed-in user's GitHub releases there not listed yet (the
#                                         first time, those of the last 30 days), each with the topics whose PRs it
#                                         shipped: merged into its tag and not into the release before it, and
#                                         the PRs its release notes list under "What's Changed" with their Full
#                                         Changelog link, which top its file, read too for a listed release
#                                         whose notes were not; --tag counts that one release again, for a PR
#                                         recorded after it was listed
#   topics.sh <log> render                writes every rendered file whose text changed, from the tsv files
# Shape:
#   title    the topic's one name, shared with its goal (goals.sh): one or two words, at most 24 characters, no
#            brackets and no "·"; unique among open and closed topics, any case. It changes only through rename; its
#            page keeps its name, <refs>/topics/<the day it was recorded>-topic-<slug>.md, and so do its notes,
#            <logs>/notes/<that name>, started from <logs>/templates/topic.md less its <placeholder> lines, its
#            example fences and the sections they leave empty, save ## TODO
#   change   what someone using the product sees or can do after this work, one line of at most 240 characters, no
#            URL. Never how it was built: a commit, a worker (W<n>), a path on this machine or a worktree is refused
#   resource a link the user keeps finding: Slack (the request or a thread), Artifact (claude.ai) or Doc (any https
#            URL), with a label of at most 60 characters. A ticket or a PR is recorded with ticket or pr, and listed
#            first; a ticket recorded as a bare id is linked in the form of the first ticket recorded with its URL. A
#            file made in this work is a file
#   question what nobody has answered yet: who answers it, one or two words, then one line of at most 240 characters
#            holding a "?", no URL. close takes the answer in the same shape, without the "?"
#   next     what the user does right away, of a kind: review (review the PR, then mark it ready; --link its GitHub
#            pull URL), meeting (bring back a meeting's outcome), browser (check something there; --link the page,
#            http:// or https://), send (send a draft of the page, which needs one), release or other; then one line
#            of at most 240 characters, no URL, in product words
#   reply    the last reply the user was given on the topic, of a kind: built (a feature built, its lines holding
#            the draft PR's GitHub pull URL) or answered (the user's question, --re "HH:MM <their words>", answered
#            by its lines); the lines as the reply printed them, at most 1500 characters, dated the log's day
#   draft    text the user sends someone: who, one or two words, where it goes (--link, an https URL), then its
#            lines as the user sends them, at most 4000 characters, no fence line and no path on this machine;
#            dropped once sent
#   file     a file made in this work for someone to read or pass on: who it is for (you, or one or two words) and
#            where it is: a file of a folder of the references folder, an absolute path to a file elsewhere, or an
#            https URL; with a label of at most 60 characters, which a file without --say takes from its title, else
#            its name. One a goal gives as its ref (goals.sh --ref) is listed for you
#   page     a file topics.sh did not write is never lost: a topic's file from before pages becomes its notes, and
#            its "## Product changes" items the page's, the file as it was kept in <logs>/work/before-pages; a page
#            changed by hand since is copied beside the notes as <name>.by-hand-<day>-<time>.md, and a line says so
#   status   "<prefix> <YYYY-MM-DD>: <text>", 60 to 100 characters as shown, the prefix a link to the last thing
#            that moved the topic: PR or Open PR (a GitHub pull URL), ClickUp, Slack, Artifact (claude.ai), Doc (any
#            https URL) or Ref (a file in the references folder, its path there or its name). Dated the log's day
#            unless --date says earlier, and never older than the status it replaces. A PR or Open PR status records
#            its PR on the topic
#   ticket   an id, or the ticket's https URL, its id the last part of the path without a CU- prefix
#   pr       a GitHub pull URL
#   project  a name of at most 60 characters, no brackets and no "·", created only on the user's word; its file is
#            <refs>/projects/<day>-project-<slug>.md
#   release  its file is <refs>/releases/<its day>-release-<repo>-<tag>.md
set -fuo pipefail

TAB=$'\t'
TOPICS_HEADER="title${TAB}file${TAB}recorded${TAB}via${TAB}link${TAB}date${TAB}say${TAB}tickets${TAB}prs${TAB}projects"
TOPICS_HEADER+="${TAB}closed"
PROJECTS_HEADER="name${TAB}file${TAB}created${TAB}about"
RELEASES_HEADER_BEFORE_COMPARE="repo${TAB}tag${TAB}date${TAB}topics"
RELEASES_HEADER="$RELEASES_HEADER_BEFORE_COMPARE${TAB}compare"
RELEASE_PRS_HEADER="repo${TAB}tag${TAB}pr${TAB}title${TAB}author"
PAGES_HEADER="file${TAB}list${TAB}lead${TAB}link${TAB}text${TAB}answer"
WRITTEN_HEADER="file${TAB}sum"
NO_COMPARE=none
MAX_TITLE_CHARS=24
MAX_TITLE_WORDS=2
MAX_PROJECT_CHARS=60
NEXT_HEADING='## What you do next'
REPLY_HEADING='## Last reply'
DRAFTS_HEADING='## Drafts to send'
FILES_HEADING='## Files'
CHANGES_HEADING='## Product changes'
RESOURCES_HEADING='## Resources'
QUESTIONS_HEADING='## Open questions'
NEXT_KINDS='review, meeting, browser, send, release or other'
# Between the lines of a draft or a reply, which the pages' file keeps on one row.
LINE_BREAK=$'\037'
MAX_REPLY_CHARS=1500
MAX_DRAFT_CHARS=4000
MAX_ASKED_CHARS=100
WEB_URL='^https?://[^[:space:]()]+$'
ASKED='^([01][0-9]|2[0-3]):[0-5][0-9] (.+)$'
PULL_IN_TEXT='https://github\.com/[^/[:space:]]+/[^/[:space:]]+/pull/[0-9]+'
FENCE_LINE='^[[:space:]]*(```|~~~)'
KINDED_FILE='^[0-9]{4}-[0-9]{2}-[0-9]{2}-([a-z]+)-.+\.[[:alnum:]]+$'
# The section topics.sh wrote last in a topic's file while the coordinator wrote the rest of it.
BEFORE_PAGES_RECORD='## Tickets and PRs'
MAX_ITEM_CHARS=240
MAX_LABEL_CHARS=60
MAX_PERSON_CHARS=24
MAX_PERSON_WORDS=2
RESOURCE_VIAS='Slack, Artifact or Doc'
WORKER_ID='(^|[^[:alnum:]])W[0-9]{2,}([^[:alnum:]]|$)'
MACHINE_PATH='(^|[^[:alnum:]])(~|/Users|/private|/tmp|/home|/var)/|\.wt-'
COMMIT_ID='^[0-9a-f]{7,40}$'
MAX_SLUG_CHARS=50
MAX_ABOUT_CHARS=120
MIN_STATUS_CHARS=60
MAX_STATUS_CHARS=100
MAX_NEXT_CHARS=80
FIRST_RELEASE_DAYS=30
NOTES_PULL='^https://github\.com/[^/]+/[^/]+/pull/[0-9]+$'
NOTES_COMPARE='^\*\*Full Changelog\*\*: (https://[^[:space:]]+/compare/[^[:space:]]+)[[:space:]]*$'
VIAS='PR, Open PR, ClickUp, Slack, Artifact, Doc or Ref'
DAY='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
PULL='^https://github\.com/([^/]+/[^/]+)/pull/([0-9]+)$'
URL='^https://[^[:space:]()]+$'
TICKET_ID='^[A-Za-z0-9_-]+$'
REPO='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
KINDED_NAME='^[0-9]{4}-[0-9]{2}-[0-9]{2}-([a-z]+)-.+\.md$'
UTF8_CONTINUATION_BYTES='\200-\277'
MONTHS=(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }
die() { echo "topics.sh: $*" >&2; exit 1; }

log="${1-}"
command="${2-}"
[ -n "$log" ] && [ -n "$command" ] || { usage >&2; exit 1; }
case "$log" in
  *.md) ;;
  *) die "the first argument is the day's log, <logs>/YYYY-MM-DD.md, as open-log.sh prints it" ;;
esac
shift 2
day="$(basename "$log" .md)"
[[ $day =~ $DAY ]] || die "the first argument is a daily log, <logs>/YYYY-MM-DD.md"
here="$(dirname "$0")"
. "$here/dirs.sh"
. "$here/lock.sh"
. "$here/lane-scope.sh"
logs="$(dirname "$log")"
refs_folder="$(refs_dir "$logs")"
TOPICS_DIR="$(kind_dir topic)"
PROJECTS_DIR="$(kind_dir project)"
RELEASES_DIR="$REFS_RELEASES_DIR"
template="$logs/templates/topic.md"
[ -f "$template" ] || template="$here/../assets/ref-templates/topic.md"
topics_file="$logs/topics.tsv"
projects_file="$logs/projects.tsv"
releases_file="$logs/releases.tsv"
release_prs_file="$logs/release-prs.tsv"
pages_file="$logs/pages.tsv"
written_file="$logs/pages-written.tsv"
notes_folder="$(notes_dir "$logs")"
notes_from_page=""

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

char_count() { printf '%s' "$1" | LC_ALL=C tr -d "$UTF8_CONTINUATION_BYTES" | wc -c | tr -d ' '; }

trim() {
  local text="$1"
  text="${text#"${text%%[![:space:]]*}"}"
  printf '%s' "${text%"${text##*[![:space:]]}"}"
}

slug_of() {
  local slug
  slug="$(lower "$1" | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"
  slug="${slug:0:$MAX_SLUG_CHARS}"
  printf '%s' "${slug%-}"
}

# split_fields <line>: its tab-separated fields into the fields array, empty ones kept
split_fields() {
  local rest="$1$TAB"
  fields=()
  while [ -n "$rest" ]; do
    fields+=("${rest%%"$TAB"*}")
    rest="${rest#*"$TAB"}"
  done
}

check_header() {  # <file> <header> [<the header an earlier version wrote, read the same, its missing columns empty>]
  [ ! -f "$1" ] || [ "$(head -n 1 "$1")" = "$2" ] || [ "$(head -n 1 "$1")" = "${3-$2}" ] \
    || die "$1 does not start with the header topics.sh writes: it was edited by hand"
  [ ! -f "$1" ] || ! LC_ALL=C grep -q $'\r' "$1" \
    || die "$1 has a carriage return, which would break a list item over two lines: it was edited by hand"
}

# rows <file>: its rows, one per line; nothing when it does not exist. Run check_header on it first.
rows() {
  [ -f "$1" ] || return 0
  tail -n +2 "$1" | grep -v '^$' || true
}

load() {
  local line
  t_title=() t_file=() t_recorded=() t_via=() t_link=() t_date=() t_say=() t_tickets=() t_prs=() t_projects=()
  t_closed=() p_name=() p_file=() p_created=() p_about=() r_repo=() r_tag=() r_date=() r_topics=() r_compare=()
  n_repo=() n_tag=() n_pr=() n_title=() n_author=()
  g_file=() g_list=() g_lead=() g_link=() g_text=() g_answer=() w_file=() w_sum=()
  check_header "$topics_file" "$TOPICS_HEADER"
  check_header "$projects_file" "$PROJECTS_HEADER"
  check_header "$releases_file" "$RELEASES_HEADER" "$RELEASES_HEADER_BEFORE_COMPARE"
  check_header "$release_prs_file" "$RELEASE_PRS_HEADER"
  check_header "$pages_file" "$PAGES_HEADER"
  check_header "$written_file" "$WRITTEN_HEADER"
  while IFS= read -r line; do
    split_fields "$line"
    [ "${fields[1]-}/${fields[2]-}" != resource/Ref ] || fields[1]=file fields[2]=you
    g_file+=("${fields[0]-}") g_list+=("${fields[1]-}") g_lead+=("${fields[2]-}") g_link+=("${fields[3]-}")
    g_text+=("${fields[4]-}") g_answer+=("${fields[5]-}")
  done < <(rows "$pages_file")
  while IFS= read -r line; do
    split_fields "$line"
    w_file+=("${fields[0]-}") w_sum+=("${fields[1]-}")
  done < <(rows "$written_file")
  while IFS= read -r line; do
    split_fields "$line"
    t_title+=("${fields[0]-}") t_file+=("${fields[1]-}") t_recorded+=("${fields[2]-}") t_via+=("${fields[3]-}")
    t_link+=("${fields[4]-}") t_date+=("${fields[5]-}") t_say+=("${fields[6]-}") t_tickets+=("${fields[7]-}")
    t_prs+=("${fields[8]-}") t_projects+=("${fields[9]-}") t_closed+=("${fields[10]-}")
  done < <(rows "$topics_file")
  while IFS= read -r line; do
    split_fields "$line"
    p_name+=("${fields[0]-}") p_file+=("${fields[1]-}") p_created+=("${fields[2]-}") p_about+=("${fields[3]-}")
  done < <(rows "$projects_file")
  while IFS= read -r line; do
    split_fields "$line"
    r_repo+=("${fields[0]-}") r_tag+=("${fields[1]-}") r_date+=("${fields[2]-}") r_topics+=("${fields[3]-}")
    r_compare+=("${fields[4]-}")
  done < <(rows "$releases_file")
  while IFS= read -r line; do
    split_fields "$line"
    n_repo+=("${fields[0]-}") n_tag+=("${fields[1]-}") n_pr+=("${fields[2]-}") n_title+=("${fields[3]-}")
    n_author+=("${fields[4]-}")
  done < <(rows "$release_prs_file")
}

save() {
  local i tmp
  tmp="$topics_file.tmp.$$"
  {
    echo "$TOPICS_HEADER"
    for ((i = 0; i < ${#t_title[@]}; i++)); do
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${t_title[$i]}" "${t_file[$i]}" "${t_recorded[$i]}" \
        "${t_via[$i]}" "${t_link[$i]}" "${t_date[$i]}" "${t_say[$i]}" "${t_tickets[$i]}" "${t_prs[$i]}" \
        "${t_projects[$i]}" "${t_closed[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$topics_file"
  tmp="$projects_file.tmp.$$"
  {
    echo "$PROJECTS_HEADER"
    for ((i = 0; i < ${#p_name[@]}; i++)); do
      printf '%s\t%s\t%s\t%s\n' "${p_name[$i]}" "${p_file[$i]}" "${p_created[$i]}" "${p_about[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$projects_file"
  tmp="$releases_file.tmp.$$"
  {
    echo "$RELEASES_HEADER"
    for ((i = 0; i < ${#r_repo[@]}; i++)); do
      printf '%s\t%s\t%s\t%s\t%s\n' "${r_repo[$i]}" "${r_tag[$i]}" "${r_date[$i]}" "${r_topics[$i]}" \
        "${r_compare[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$releases_file"
  [ -f "$release_prs_file" ] || [ ${#n_repo[@]} != 0 ] || return 0
  tmp="$release_prs_file.tmp.$$"
  {
    echo "$RELEASE_PRS_HEADER"
    for ((i = 0; i < ${#n_repo[@]}; i++)); do
      printf '%s\t%s\t%s\t%s\t%s\n' "${n_repo[$i]}" "${n_tag[$i]}" "${n_pr[$i]}" "${n_title[$i]}" "${n_author[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$release_prs_file"
}

# save_pages: the pages' lists, and the sum of each page as topics.sh last wrote it
save_pages() {
  local i tmp
  tmp="$pages_file.tmp.$$"
  {
    echo "$PAGES_HEADER"
    for ((i = 0; i < ${#g_file[@]}; i++)); do
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "${g_file[$i]}" "${g_list[$i]}" "${g_lead[$i]}" "${g_link[$i]}" \
        "${g_text[$i]}" "${g_answer[$i]}"
    done
  } > "$tmp" && mv "$tmp" "$pages_file"
  tmp="$written_file.tmp.$$"
  {
    echo "$WRITTEN_HEADER"
    for ((i = 0; i < ${#w_file[@]}; i++)); do printf '%s\t%s\n' "${w_file[$i]}" "${w_sum[$i]}"; done
  } > "$tmp" && mv "$tmp" "$written_file"
}

# topic_at <title>: the index of the topic with that title, open or closed, any case
topic_at() {
  local i wanted
  wanted="$(lower "$(trim "$1")")"
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ "$(lower "${t_title[$i]}")" = "$wanted" ] && { echo "$i"; return 0; }
  done
  return 1
}

project_at() {
  local i wanted
  wanted="$(lower "$(trim "$1")")"
  for ((i = 0; i < ${#p_name[@]}; i++)); do
    [ "$(lower "${p_name[$i]}")" = "$wanted" ] && { echo "$i"; return 0; }
  done
  return 1
}

open_titles() {
  local i list=""
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ -n "${t_closed[$i]}" ] || list+="${list:+, }${t_title[$i]}"
  done
  echo "${list:-none}"
}

# the_topic <title>: its index, or a refusal naming the open ones
the_topic() {
  topic_at "$1" || die "no topic titled \"$1\"; open: $(open_titles)"
}

# check_name <what> <value> <most characters> [<most words>]: a title or a project name, as the shape says
check_name() {
  local chars words
  chars="$(char_count "$2")"
  read -r -a words <<< "$2"
  case "$2" in
    "") die "$1 is empty" ;;
    *"$TAB"* | *$'\n'* | *$'\r'*) die "$1 has a tab or a line break: one line" ;;
    *[][]*) die "$1 \"$2\" has a bracket: plain words" ;;
    *·*) die "$1 \"$2\" has \"·\", the lists' separator: rephrase it" ;;
    *"  "*) die "$1 \"$2\" has two spaces in a row" ;;
  esac
  [ "$chars" -le "$3" ] || die "$1 \"$2\" has $chars characters, at most $3"
  [ -z "${4-}" ] || [ "${#words[@]}" -le "$4" ] \
    || die "$1 \"$2\" has ${#words[@]} words, at most $4: the short name its goal shows on the band"
  [ -n "$(slug_of "$2")" ] || die "$1 \"$2\" has no letter or digit to name its file with"
}

# check_ticket <value>: ticket_id, its id
check_ticket() {
  local path="$1"
  if [[ $1 =~ $URL ]]; then
    path="${path%%[?#]*}"
    path="${path%/}"
    ticket_id="${path##*/}"
  elif [[ $1 =~ $TICKET_ID ]]; then
    ticket_id="$1"
  else
    die "ticket \"$1\" is not an id or an https:// URL"
  fi
  ticket_id="${ticket_id#CU-}"
  [[ $ticket_id =~ $TICKET_ID ]] || die "ticket \"$1\" has no id at the end of its URL"
}

check_pr() {
  [[ $1 =~ $PULL ]] || die "pr \"$1\" is not a GitHub pull URL, https://github.com/<owner>/<repo>/pull/<n>"
}

# with_word <list> <word>: the space-separated list with the word added once
with_word() {
  case " $1 " in
    *" $2 "*) printf '%s' "$1" ;;
    *) printf '%s' "${1:+$1 }$2" ;;
  esac
}

without_word() {
  local word out=""
  for word in $1; do [ "$word" = "$2" ] || out+="${out:+ }$word"; done
  printf '%s' "$out"
}

# check_link <via> <link> <what links: status or resource>: status_link, the link as stored
check_link() {
  local via="$1" link="$2" root real path
  [ "$via" = Ref ] || [[ $link =~ $URL ]] || die "a $via $3 links one https:// URL, no space or bracket in it"
  case "$via" in
    PR | "Open PR")
      [[ $link =~ $PULL ]] || die "a $via $3 links a GitHub pull URL, not \"$link\""
      ;;
    ClickUp) [[ $link =~ ^https://app\.clickup\.com/ ]] || die "a ClickUp $3 links https://app.clickup.com/…" ;;
    Slack) [[ $link =~ ^https://[a-z0-9-]+\.slack\.com/ ]] || die "a Slack $3 links https://<team>.slack.com/…" ;;
    Artifact) [[ $link =~ ^https://claude\.ai/ ]] || die "an Artifact $3 links https://claude.ai/…" ;;
    Doc) [[ $link =~ $URL ]] || die "a Doc $3 links an https:// URL" ;;
    Ref)
      path="$link"
      case "$path" in
        /*) ;;
        */*) path="$refs_folder/$path" ;;
        *)
          path="$refs_folder/$path"
          [ -f "$path" ] || ! [[ $link =~ $KINDED_NAME ]] || path="$refs_folder/$(kind_dir "${BASH_REMATCH[1]}")/$link"
          ;;
      esac
      root="$(realpath "$refs_folder" 2> /dev/null || true)"
      real=""
      [ ! -f "$path" ] || real="$(realpath "$path" 2> /dev/null || true)"
      [ -n "$root" ] && [ -n "$real" ] && [ "${real#"$root/"}" != "$real" ] \
        || die "a Ref $3 links a file in the references folder, $refs_folder; \"$link\" is none"
      link="${real#"$root/"}"
      ;;
    *) die "prefix \"$via\" is not $VIAS" ;;
  esac
  status_link="$link"
}

# check_status <via> <link> <say> <date> <date it replaces>: status_link, the link as stored
check_status() {
  local via="$1" say="$3" date="$4" chars
  check_link "$via" "$2" status
  case "$say" in
    "") die "--say is empty: what moved, in product words" ;;
    *"$TAB"* | *$'\n'* | *$'\r'*) die "--say has a tab or a line break: one line" ;;
    *[][]*) die "--say has a bracket: plain words; the prefix carries the link" ;;
    *http://* | *https://* | *www.*) die "--say has a URL: the prefix carries the link" ;;
  esac
  [[ $date =~ $DAY ]] || die "--date \"$date\" is not a day, YYYY-MM-DD"
  [[ ! $date > $day ]] || die "--date $date is after the log's day, $day"
  [ -z "$5" ] || [[ ! $date < $5 ]] || die "--date $date is older than the status it replaces, dated $5"
  chars="$(char_count "$via $date: $say")"
  [ "$chars" -ge "$MIN_STATUS_CHARS" ] && [ "$chars" -le "$MAX_STATUS_CHARS" ] \
    || die "status \"$via $date: $say\" shows $chars characters, $MIN_STATUS_CHARS to $MAX_STATUS_CHARS: say what moved"
}

# status_options <arguments>: --via, --link, --say, --date into the given_ variables
status_options() {
  given_via="" given_link="" given_say="" given_date=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --via | --link | --say | --date)
        [ $# -ge 2 ] || die "$1 needs a value"
        eval "given_${1#--}=\"\$(trim \"\$2\")\""
        shift 2
        ;;
      *) die "unknown argument \"$1\": use --via, --link, --say or --date" ;;
    esac
  done
}

# tracker_url: where a bare ticket id leads, with %s for the id: the URL of the first ticket recorded as one, its id
# swapped for %s, so a ticket recorded later changes no page; empty while none was
tracker_url() {
  local i word
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    for word in ${t_tickets[$i]}; do
      [[ $word =~ ^https://[^?#]+/[^/?#]+$ ]] || continue
      printf '%s' "${word%/*}/%s"
      return
    done
  done
}

# ticket_md <id|url>: the ticket's id, linked to its URL, or for a bare id to the tracker's (tracker_url)
ticket_md() {
  local url="$1"
  check_ticket "$1"
  if ! [[ $1 =~ $URL ]]; then
    url="$(tracker_url)"
    url="${url//%s/$ticket_id}"
  fi
  if [ -n "$url" ]; then printf '[%s](%s)' "$ticket_id" "$url"; else printf '%s' "$ticket_id"; fi
}

pr_md() {
  [[ $1 =~ $PULL ]] && printf '[%s#%s](%s)' "${BASH_REMATCH[1]#*/}" "${BASH_REMATCH[2]}" "$1"
}

joined() {  # <formatter> <space-separated list>
  local word out=""
  for word in $2; do out+="${out:+, }$($1 "$word")"; done
  printf '%s' "$out"
}

# short_date <YYYY-MM-DD>: "22 Oct", with the year when it is not the log's
short_date() {
  printf '%s %s' "$((10#${1:8:2}))" "${MONTHS[$((10#${1:5:2} - 1))]}"
  [ "${1:0:4}" = "${day:0:4}" ] || printf ' %s' "${1:0:4}"
}

status_md() {  # <index> <the way up to the references folder from the list's file: "" or "../">
  local link="${t_link[$1]}"
  [ "${t_via[$1]}" != Ref ] || link="$2$link"
  if [ -z "${t_via[$1]}" ]; then
    printf 'No status yet (recorded %s).' "$(short_date "${t_recorded[$1]}")"
  else
    printf '[%s](%s) %s: %s' "${t_via[$1]}" "$link" "$(short_date "${t_date[$1]}")" "${t_say[$1]}"
  fi
}

status_shown() {
  if [ -z "${t_via[$1]}" ]; then
    printf 'no status yet'
  else
    printf '%s %s: %s' "${t_via[$1]}" "${t_date[$1]}" "${t_say[$1]}"
  fi
}

project_name_of() {  # <project file>
  local i
  for ((i = 0; i < ${#p_name[@]}; i++)); do [ "${p_file[$i]}" != "$1" ] || { echo "${p_name[$i]}"; return; }; done
  echo "$1"
}

title_of_file() {
  local i
  for ((i = 0; i < ${#t_title[@]}; i++)); do [ "${t_file[$i]}" != "$1" ] || { echo "${t_title[$i]}"; return; }; done
  echo "$1"
}

topic_path() {  # <index>
  printf '%s/%s/%s' "$refs_folder" "$TOPICS_DIR" "${t_file[$1]}"
}

topic_header() {  # <index>
  local file
  for file in ${t_projects[$1]}; do echo "[Project: $(project_name_of "$file")](../$PROJECTS_DIR/$file)"; done
  [ -z "${t_projects[$1]}" ] || echo
  echo "# ${t_title[$1]}"
  echo
}

notes_path() {  # <index>
  printf '%s/%s' "$notes_folder" "${t_file[$1]}"
}

add_row() {  # <page file> <list> <lead> <link> <text> [<answer>]
  g_file+=("$1") g_list+=("$2") g_lead+=("$3") g_link+=("$4") g_text+=("$5") g_answer+=("${6-}")
}

drop_row() {  # <row>
  local list
  for list in g_file g_list g_lead g_link g_text g_answer; do
    eval "$list=(\"\${$list[@]:0:$1}\" \"\${$list[@]:$(($1 + 1))}\")"
  done
}

# page_items <index> <list>: the rows of the topic's page in that list (change, resource, question, answered), in
# the page's order
page_items() {
  local i
  for ((i = 0; i < ${#g_file[@]}; i++)); do
    [ "${g_file[$i]}" != "${t_file[$1]}" ] || [ "${g_list[$i]}" != "$2" ] || echo "$i"
  done
}

# next_label <kind>: what the page calls a kind of next step; nothing for other, whose line says it all
next_label() {
  case "$1" in
    review) printf 'Review the PR, then mark it ready' ;;
    meeting) printf "Bring back the meeting's outcome" ;;
    browser) printf 'Check in the browser' ;;
    send) printf 'Send the draft' ;;
    release) printf 'Release' ;;
  esac
}

# link_md <url>: a PR as its repository and number, any other link as "open"
link_md() { pr_md "$1" || printf '[open](%s)' "$1"; }

# where_md <url>: where a draft goes, by its host
where_md() {
  case "$1" in
    https://*.slack.com/*) printf '[in Slack](%s)' "$1" ;;
    https://app.clickup.com/*) printf '[in ClickUp](%s)' "$1" ;;
    https://github.com/*) printf '[on GitHub](%s)' "$1" ;;
    *) printf '[where it goes](%s)' "$1" ;;
  esac
}

# file_md <row>: a file of the page's Files: its label linked from the topics folder, its kind when its name has
# one, and who it is for
file_md() {
  local link="${g_link[$1]}" kind=""
  case "$link" in
    https://*) ;;
    /*) link="${link// /%20}" ;;
    *) link="../${link// /%20}" ;;
  esac
  if [[ ${g_link[$1]} != https://* ]] && [[ $(basename "${g_link[$1]}") =~ $KINDED_FILE ]]; then
    kind="${BASH_REMATCH[1]}"
    kind=" · $(printf '%s' "${kind:0:1}" | tr '[:lower:]' '[:upper:]')${kind:1}"
  fi
  printf '[%s](%s)%s · for %s' "${g_text[$1]}" "$link" "$kind" "${g_lead[$1]}"
}

# reply_md <row>: the last reply: its kind and day, the PR it built or what the user asked, then its lines, each its
# own paragraph as the reply printed it, a fenced block's lines together, a "📄 <path>" line linking its file
reply_md() {
  local kind="${g_lead[$1]%% *}" when
  when="$(short_date "${g_lead[$1]#* }")"
  if [ "$kind" = built ]; then
    printf '**Built**, %s · draft PR %s\n\n' "$when" "$(pr_md "${g_link[$1]}")"
  else
    printf '**You asked**, %s %s: %s\n\n' "$when" "${g_answer[$1]:0:5}" "${g_answer[$1]:6}"
  fi
  printf '%s\n' "${g_text[$1]}" | tr "$LINE_BREAK" '\n' | LC_ALL=C awk -v icon='📄 ' '
    fence { print; if ($0 ~ /^[[:space:]]*(```|~~~)/) fence = 0; next }
    !NF { next }
    {
      if (shown++) print ""
      if ($0 ~ /^[[:space:]]*(```|~~~)/) { fence = 1; print; next }
      path = substr($0, length(icon) + 1)
      if (index($0, icon) != 1 || path ~ /^\[/ || path !~ /[^[:space:]]/) { print; next }
      target = path
      gsub(/ /, "%20", target)
      name = path
      if (path ~ /^\//) { sub(/.*\//, "", name) } else { target = "../" target }
      print icon "[" name "](" target ")"
    }'
}

# render_page <index>: the topic's page, whole: what the user does next, the last reply they were given, the drafts
# they send, the files made for them or others, what changes for the people using the product, where it is written
# down (tickets, PRs, then the links of resource add) and what nobody has answered yet, then one line on who writes
# it, with the way to the coordinator's notes
render_page() {
  local i n=0 word label line="Recorded ${t_recorded[$1]}"
  topic_header "$1"
  printf '%s\n\n' "$NEXT_HEADING"
  for i in $(page_items "$1" next); do
    n=$((n + 1))
    label="$(next_label "${g_lead[$i]}")"
    printf '%s. %s%s%s\n' "$n" "${label:+**$label**: }" "${g_text[$i]}" \
      "${g_link[$i]:+ · $(link_md "${g_link[$i]}")}"
  done
  [ "$n" != 0 ] || echo 'Nothing right now.'
  printf '\n%s\n\n' "$REPLY_HEADING"
  n=0
  for i in $(page_items "$1" reply); do
    n=1
    reply_md "$i"
  done
  [ "$n" != 0 ] || echo 'None yet.'
  printf '\n%s\n\n' "$DRAFTS_HEADING"
  n=0
  for i in $(page_items "$1" draft); do
    [ "$n" = 0 ] || echo
    n=$((n + 1))
    printf '%s. **For %s**%s\n\n```text\n' "$n" "${g_lead[$i]}" "${g_link[$i]:+ · $(where_md "${g_link[$i]}")}"
    printf '%s\n' "${g_text[$i]}" | tr "$LINE_BREAK" '\n'
    echo '```'
  done
  [ "$n" != 0 ] || echo 'None.'
  printf '\n%s\n\n' "$FILES_HEADING"
  n=0
  for i in $(page_items "$1" file); do
    n=$((n + 1))
    printf '%s. %s\n' "$n" "$(file_md "$i")"
  done
  [ "$n" != 0 ] || echo 'None.'
  printf '\n%s\n\n' "$CHANGES_HEADING"
  n=0
  for i in $(page_items "$1" change); do
    n=$((n + 1))
    printf '%s. %s\n' "$n" "${g_text[$i]}"
  done
  [ "$n" != 0 ] || echo 'None recorded yet.'
  printf '\n%s\n\n' "$RESOURCES_HEADING"
  n=0
  for word in ${t_tickets[$1]}; do
    n=$((n + 1))
    printf '%s. Ticket: %s\n' "$n" "$(ticket_md "$word")"
  done
  for word in ${t_prs[$1]}; do
    n=$((n + 1))
    printf '%s. PR: %s\n' "$n" "$(pr_md "$word")"
  done
  for i in $(page_items "$1" resource); do
    n=$((n + 1))
    printf '%s. %s: [%s](%s)\n' "$n" "${g_lead[$i]}" "${g_text[$i]}" "${g_link[$i]}"
  done
  [ "$n" != 0 ] || echo 'None recorded yet.'
  printf '\n%s\n\n' "$QUESTIONS_HEADING"
  n=0
  for i in $(page_items "$1" question); do
    n=$((n + 1))
    printf '%s. **%s**: %s\n' "$n" "${g_lead[$i]}" "${g_text[$i]}"
  done
  [ "$n" != 0 ] || echo 'None.'
  [ -z "${t_closed[$1]}" ] || line+=" · closed ${t_closed[$1]}"
  printf '\n%s · written by topics.sh, only when a list above changes · [the coordinator'"'"'s notes](%s/%s)\n' \
    "$line" "${notes_from_page// /%20}" "${t_file[$1]}"
}

# sum_of <file>: what tells one text of a page from another
sum_of() { cksum < "$1" | awk '{ print $1 "-" $2 }'; }

# written_at <page file>: where pages-written.tsv holds its sum
written_at() {
  local i
  for ((i = 0; i < ${#w_file[@]}; i++)); do [ "${w_file[$i]}" != "$1" ] || { echo "$i"; return 0; }; done
  return 1
}

# is_as_written <index>: whether the page is the text topics.sh wrote last, by the sum it kept
is_as_written() {
  local at
  at="$(written_at "${t_file[$1]}")" && [ "$(sum_of "$(topic_path "$1")")" = "${w_sum[$at]}" ]
}

# label_of_file <path>: a file's title as a file's label: a Markdown file's first "# " line, links as their text, a
# URL left out, else its name less its extension. One too long keeps what stands before its first ": ", and is cut,
# at a word when it has one, if still so
label_of_file() {
  local title=""
  [[ $1 != *.md ]] || title="$(awk '/^# / { sub(/^# +/, ""); print; exit }' "$1" 2> /dev/null | sed -E \
    's/\[([^]]*)\]\([^)]*\)/\1/g; s#(https?://|www\.)[^[:space:]]*##g; s/[][]//g; s/[[:space:]]+/ /g')"
  title="$(trim "$title")"
  [ -n "$title" ] || { title="$(basename "$1")"; title="${title%.*}"; }
  [ "$(char_count "$title")" -le "$MAX_LABEL_CHARS" ] || title="${title%%: *}"
  if [ "$(char_count "$title")" -gt "$MAX_LABEL_CHARS" ]; then
    title="${title:0:$((MAX_LABEL_CHARS - 1))}"
    case "$title" in *" "*) title="${title% *}" ;; esac
    title+="…"
  fi
  printf '%s' "$title"
}

# tidy_blanks: stdin with each run of empty lines as one, and none at the end
tidy_blanks() { awk '!NF { blank = 1; next } { if (blank && shown) print ""; blank = 0; shown = 1; print }'; }

# start_notes <index>: the topic's notes from the template: its sections less the <placeholder> lines, each with the
# indented lines that continue it, the example fences and what they leave empty, save ## TODO
start_notes() {
  mkdir -p "$notes_folder"
  {
    printf '# %s\n\n' "${t_title[$1]}"
    awk -v own="$BEFORE_PAGES_RECORD" '
      function flush() { if (head == "## TODO" || text ~ /[^[:space:]]/) printf "%s\n%s", head, text }
      $0 == own { exit }
      /^## / { if (head != "") flush(); head = $0; text = ""; cut = 0; next }
      head == "" { next }
      /<[^>]+>/ || /^[[:space:]]*(```|~~~)/ { cut = 1; next }
      cut && /^[[:space:]]+[^[:space:]]/ { next }
      { cut = 0; text = text $0 "\n" }
      END { if (head != "") flush() }' "$template"
  } | tidy_blanks > "$(notes_path "$1")"
}

# links_from <folder>: stdin with each relative link outside a fenced block or inline code led from that folder, as a
# whole path: what a file's links need once its text moves out of the folder
links_from() {
  FROM="${1// /%20}" LC_ALL=C awk '
    function led(target) {
      if (target ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || target ~ /^[#\/~]/) return target
      if (target ~ /^<.*[.\/].*>$/) return "<" ENVIRON["FROM"] "/" substr(target, 2)
      return target ~ /^</ ? target : ENVIRON["FROM"] "/" target
    }
    fence != "" { if ($0 ~ "^[[:space:]]*" fence) fence = ""; print; next }
    /^[[:space:]]*(```|~~~)/ { match($0, /(```|~~~)/); fence = substr($0, RSTART, 3); print; next }
    {
      out = ""
      rest = $0
      while (match(rest, /\]\([^)]+\)/)) {
        target = substr(rest, RSTART + 2, RLENGTH - 3)
        out = out substr(rest, 1, RSTART + 1)
        ticks = out
        out = out (gsub(/`/, "", ticks) % 2 ? target : led(target)) ")"
        rest = substr(rest, RSTART + RLENGTH)
      }
      print out rest
    }'
}

# notes_from_file <index>: the topic's notes from a file topics.sh did not write, a topic's file from before pages:
# the title, then every line the file holds below its own title, its relative links still leading where they led,
# less the heading and the record line topics.sh wrote last. First the file is copied as it is to
# <logs>/work/before-pages. Refused, the file left as it is, when the copy fails or the notes would not hold every
# line. The items under its "## Product changes" become the page's while the page has none
notes_from_file() {
  local path notes kept body item
  path="$(topic_path "$1")"
  notes="$(notes_path "$1")"
  kept="$logs/work/before-pages/${t_file[$1]}"
  [ ! -e "$kept" ] || kept+=".$day-$(date +%H%M%S)"
  mkdir -p "$notes_folder" "$logs/work/before-pages" && cp "$path" "$kept" \
    || die "$TOPICS_DIR/${t_file[$1]} could not be copied to $kept: nothing is written"
  body="$(LC_ALL=C awk -v own="$BEFORE_PAGES_RECORD" '
    !started && (!NF || /^\[Project: /) { next }
    !started && /^# / { started = 1; next }
    { started = 1 }
    !shown && !NF { next }
    /^## / { mine = ($0 == own); if (mine) next }
    mine && /^Recorded / { next }
    { shown = 1; print }' "$path")" || die "$TOPICS_DIR/${t_file[$1]} could not be read: nothing is written"
  printf '# %s\n\n%s\n' "${t_title[$1]}" "$body" | links_from "$refs_folder/$TOPICS_DIR" > "$notes.tmp.$$" \
    && [ "$(wc -l < "$notes.tmp.$$")" -eq "$(($(printf '%s\n' "$body" | wc -l) + 2))" ] \
    && mv "$notes.tmp.$$" "$notes" || {
    rm -f "$notes.tmp.$$"
    die "$TOPICS_DIR/${t_file[$1]}: its notes, $notes, would not hold every line of it: nothing is written"
  }
  [ -n "$(page_items "$1" change)" ] || while IFS= read -r item; do
    [ -z "$item" ] || add_row "${t_file[$1]}" change "" "" "${item//$TAB/ }"
  done < <(LC_ALL=C awk '
    function flush() { if (item != "") print item; item = "" }
    fence != "" { if ($0 ~ "^[[:space:]]*" fence) fence = ""; next }
    /^[[:space:]]*(```|~~~)/ { flush(); match($0, /(```|~~~)/); fence = substr($0, RSTART, 3); next }
    /^## / { flush(); on = ($0 ~ /^## Product changes/); next }
    !on { next }
    /^ *[0-9]+[.)][[:space:]]/ { flush(); item = $0; sub(/^ *[0-9]+[.)][[:space:]]+/, "", item); next }
    item != "" && /^[[:space:]]+[^[:space:]]/ { line = $0; sub(/^[[:space:]]+/, "", line); item = item " " line; next }
    { flush() }
    END { flush() }' "$path")
  echo "split: ${t_title[$1]} · what its file held is now its notes, $notes; the file as it was: $kept"
}

# keep_by_hand <index>: the page as someone changed it, copied beside the notes before it is written again
keep_by_hand() {
  local copy
  mkdir -p "$notes_folder"
  copy="$notes_folder/$(basename "${t_file[$1]}" .md).by-hand-$day-$(date +%H%M%S).md"
  cp "$(topic_path "$1")" "$copy" || die "$TOPICS_DIR/${t_file[$1]} was changed by hand and could not be copied to" \
    "$copy: it is left as it is"
  echo "page: ${t_title[$1]} was changed by hand: that text is kept in $copy, and the page is written again from" \
    "its changes, resources and questions"
}

# write_page <index>: the topic's page, written when its text changed, its sum and lists saved with it, so a run cut
# short leaves no page without them. First, a file that is neither the text topics.sh wrote last nor the text it
# would write now holds someone else's words, which go where they are not lost ("page" in the shape above): the
# topic's notes while it has none, else a copy beside them. A topic without notes gets them
write_page() {
  local path at
  path="$(topic_path "$1")"
  [ -n "$notes_from_page" ] || notes_from_page="$(perl -MFile::Spec -e 'print File::Spec->abs2rel(@ARGV)' \
    "$notes_folder" "$refs_folder/$TOPICS_DIR" 2> /dev/null || echo "$notes_folder")"
  if [ -f "$path" ] && ! is_as_written "$1" && [ "$(render_page "$1")" != "$(cat "$path")" ]; then
    if [ -f "$(notes_path "$1")" ]; then keep_by_hand "$1"; else notes_from_file "$1"; fi
  fi
  [ -f "$(notes_path "$1")" ] || start_notes "$1"
  write_rendered "$TOPICS_DIR/${t_file[$1]}" render_page "$1"
  at="$(written_at "${t_file[$1]}")" || {
    at=${#w_file[@]}
    w_file+=("${t_file[$1]}") w_sum+=("")
  }
  [ "${w_sum[$at]}" != "$(sum_of "$path")" ] || return 0
  w_sum[$at]="$(sum_of "$path")"
  save_pages
}

numbered_topic() {  # <n> <index> <the way up to the references folder: "" or "../"> [<suffix>]
  printf '%s. [%s](%s%s/%s)%s · %s\n' "$1" "${t_title[$2]}" "$3" "$TOPICS_DIR" "${t_file[$2]}" "${4-}" \
    "$(status_md "$2" "$3")"
}

render_topics() {
  local i n=0
  echo '# Active topics'
  echo
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ -z "${t_closed[$i]}" ] || continue
    n=$((n + 1))
    numbered_topic "$n" "$i" ""
  done
  [ "$n" != 0 ] || echo 'None yet.'
  echo
  echo 'Written by topics.sh: a status changes only when its topic moved. Closed: [archive](topics-archive.md).'
}

render_archive() {
  local i n=0
  echo '# Closed topics'
  echo
  echo 'Written by topics.sh, the last closed first. Open: [active topics](topics.md).'
  echo
  for i in $(for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ -z "${t_closed[$i]}" ] || printf '%s\t%s\n' "${t_closed[$i]}" "$i"
  done | sort -t "$TAB" -k1,1r -k2,2n | cut -f2); do
    n=$((n + 1))
    numbered_topic "$n" "$i" "" " · closed $(short_date "${t_closed[$i]}")"
  done
  [ "$n" != 0 ] || echo 'None yet.'
}

render_project() {  # <index>
  local i n=0 file="${p_file[$1]}"
  echo "# ${p_name[$1]}"
  echo
  echo "${p_about[$1]}"
  echo
  echo "Created ${p_created[$1]} · written by topics.sh: change it with topics.sh, never here"
  echo
  echo '## Topics'
  echo
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    case " ${t_projects[$i]} " in *" $file "*) ;; *) continue ;; esac
    n=$((n + 1))
    numbered_topic "$n" "$i" ../ "${t_closed[$i]:+ · closed $(short_date "${t_closed[$i]}")}"
  done
  [ "$n" != 0 ] || echo 'None yet.'
}

# release_file <index>: the release's file name in the releases folder
release_file() {
  printf '%s-release-%s.md' "${r_date[$1]}" "$(slug_of "${r_repo[$1]#*/}-${r_tag[$1]}")"
}

render_releases() {
  local i n=0 file names
  echo '# Releases'
  echo
  echo 'Written by topics.sh from the GitHub releases you published, the last first, each with the topics it shipped.'
  echo
  for ((i = ${#r_repo[@]} - 1; i >= 0; i--)); do
    n=$((n + 1))
    names=""
    for file in ${r_topics[$i]}; do names+="${names:+, }[$(title_of_file "$file")]($TOPICS_DIR/$file)"; done
    printf '%s. [%s](%s/%s) · %s · %s · %s\n' "$n" "${r_tag[$i]}" "$RELEASES_DIR" "$(release_file "$i")" \
      "$(short_date "${r_date[$i]}")" "${r_repo[$i]}" "${names:-No topic shipped.}"
  done
  [ "$n" != 0 ] || echo 'None yet.'
}

# author_md <login>: "@login" linked to its GitHub profile; an app's ("x[bot]") unlinked
author_md() {
  case "$1" in
    *"[bot]") printf '@%s' "$1" ;;
    *) printf '[@%s](https://github.com/%s)' "$1" "$1" ;;
  esac
}

# render_release <index>: its file: GitHub's "What's Changed", a line per PR and the Full Changelog link, then the
# topics it shipped
render_release() {
  local i n=0 compare="${r_compare[$1]}" range file
  echo "# ${r_tag[$1]} · ${r_repo[$1]} · $(short_date "${r_date[$1]}")"
  echo
  echo "## What's Changed"
  echo
  for ((i = 0; i < ${#n_repo[@]}; i++)); do
    [ "${n_repo[$i]}" = "${r_repo[$1]}" ] && [ "${n_tag[$i]}" = "${r_tag[$1]}" ] || continue
    n=$((n + 1))
    printf -- '- %s by %s in [#%s](%s)\n' "${n_title[$i]}" "$(author_md "${n_author[$i]}")" "${n_pr[$i]##*/}" \
      "${n_pr[$i]}"
  done
  if [ "$n" = 0 ] && [ -z "$compare" ]; then
    echo 'Not read from GitHub yet.'
  elif [ "$n" = 0 ]; then
    echo 'Its release notes list no PR.'
  fi
  if [ -n "$compare" ] && [ "$compare" != "$NO_COMPARE" ]; then
    range="${compare##*/compare/}"
    echo
    printf '**Full Changelog**: [%s](%s)\n' "$range" "$compare"
  fi
  echo
  echo '## Topics shipped'
  echo
  n=0
  for file in ${r_topics[$1]}; do
    n=$((n + 1))
    printf '%s. [%s](../%s/%s)\n' "$n" "$(title_of_file "$file")" "$TOPICS_DIR" "$file"
  done
  [ "$n" != 0 ] || echo 'None.'
  echo
  echo '## On GitHub'
  echo
  printf '1. [%s](https://github.com/%s/releases/tag/%s), published %s · written by topics.sh, never by hand\n' \
    "${r_tag[$1]}" "${r_repo[$1]}" "${r_tag[$1]}" "$(short_date "${r_date[$1]}")"
}

# write_rendered <path in the references folder> <function> [<argument>]: the file, left alone when its text is the
# same, so the time it carries is the time its text last changed
write_rendered() {
  local path="$refs_folder/$1" tmp
  tmp="$path.tmp.$$"
  "$2" "${3-}" > "$tmp" || { rm -f "$tmp"; return 1; }
  if cmp -s "$tmp" "$path"; then rm -f "$tmp"; else mv "$tmp" "$path"; fi
}

# render_lists: every rendered file but the topics' pages
render_lists() {
  local i
  mkdir -p "$refs_folder/$TOPICS_DIR" "$refs_folder/$PROJECTS_DIR" "$refs_folder/$RELEASES_DIR"
  write_rendered topics.md render_topics
  write_rendered topics-archive.md render_archive
  write_rendered releases.md render_releases
  for ((i = 0; i < ${#p_name[@]}; i++)); do write_rendered "$PROJECTS_DIR/${p_file[$i]}" render_project "$i"; done
  for ((i = 0; i < ${#r_repo[@]}; i++)); do write_rendered "$RELEASES_DIR/$(release_file "$i")" render_release "$i"; done
}

render() {
  local i
  render_lists
  for ((i = 0; i < ${#t_title[@]}; i++)); do write_page "$i"; done
}

# commit <what happened> [<index>]: the tsv files and the lists written, and the page of the one topic it changed
commit() {
  save && render_lists
  [ -z "${2-}" ] || write_page "$2"
  save_pages
  echo "$1"
}

# open_topic <title>: its index; refused when it is closed, as a closed topic's page stays as it was
open_topic() {
  local i
  i="$(the_topic "$1")" || exit 1
  [ -z "${t_closed[$i]}" ] \
    || die "\"${t_title[$i]}\" was closed ${t_closed[$i]}: its page stays as it is; reopen it first, on the user's word"
  echo "$i"
}

# or_list <words>: "a, b or c"
or_list() {
  local words=($1) out="" k
  for ((k = 0; k < ${#words[@]}; k++)); do
    if [ "$k" = 0 ]; then
      out="${words[0]}"
    elif [ "$k" = $((${#words[@]} - 1)) ]; then
      out+=" or ${words[$k]}"
    else
      out+=", ${words[$k]}"
    fi
  done
  printf '%s' "$out"
}

# page_options <the options taken> <arguments>: each option taken, of --say, --for, --via, --link, --do, --kind and
# --re, into its given_ variable, trimmed
page_options() {
  local taken="$1"
  shift
  given_say="" given_for="" given_via="" given_link="" given_do="" given_kind="" given_re=""
  while [ $# -gt 0 ]; do
    [[ $1 =~ ^--[a-z]+$ ]] && [[ " $taken " == *" $1 "* ]] || die "unknown argument \"$1\": use $(or_list "$taken")"
    [ $# -ge 2 ] || die "$1 needs a value"
    eval "given_${1#--}=\"\$(trim \"\$2\")\""
    shift 2
  done
}

# lines_options <the options taken> <arguments>: page_options for each option taken but --say, whose values' lines,
# in order, go to given_lines, joined by LINE_BREAK, the empty ones at either end left out
lines_options() {
  local taken="$1" rest=() line lines=() first last k
  shift
  while [ $# -gt 0 ]; do
    if [ "$1" = --say ] && [[ " $taken " == *" --say "* ]]; then
      [ $# -ge 2 ] || die "--say needs a value"
      case "$2" in
        *"$TAB"* | *$'\r'* | *"$LINE_BREAK"*) die "--say has a tab or a control character: plain lines" ;;
      esac
      while IFS= read -r line; do lines+=("$line"); done <<< "$2"
      shift 2
    else
      rest+=("$1")
      shift
    fi
  done
  page_options "${taken/--say/}" ${rest[@]+"${rest[@]}"}
  first=0 last=$((${#lines[@]} - 1))
  while [ "$first" -le "$last" ] && [[ ! ${lines[$first]} =~ [^[:space:]] ]]; do first=$((first + 1)); done
  while [ "$last" -ge "$first" ] && [[ ! ${lines[$last]} =~ [^[:space:]] ]]; do last=$((last - 1)); done
  given_lines=""
  for ((k = first; k <= last; k++)); do given_lines+="${given_lines:+$LINE_BREAK}${lines[$k]}"; done
}

# check_line <what it is> <text> <most characters>: one line of a page
check_line() {
  local chars
  case "$2" in
    "") die "$1 is empty" ;;
    *"$TAB"* | *$'\n'* | *$'\r'*) die "$1 has a tab or a line break: one line" ;;
    *http://* | *https://* | *www.*) die "$1 has a URL: a link is a resource, topics.sh <log> resource add" ;;
  esac
  chars="$(char_count "$2")"
  [ "$chars" -le "$3" ] || die "$1 has $chars characters, at most $3"
}

# check_product_words <what it is> <text> <index>: refuses what tells how the work was done, which the notes hold
check_product_words() {
  local word found=""
  if [[ $2 =~ $WORKER_ID ]]; then
    found="a worker's id"
  elif [[ $2 =~ $MACHINE_PATH ]]; then
    found="a path on this machine"
  else
    for word in $(printf '%s' "$2" | tr -c '[:alnum:]' ' '); do
      [[ $word =~ $COMMIT_ID ]] && [[ $word == *[0-9]* ]] && [[ $word == *[a-f]* ]] || continue
      found="a commit, $word"
      break
    done
  fi
  [ -z "$found" ] || die "$1 holds $found: the page says what someone using the product sees; how it was built" \
    "goes in your notes, $(notes_path "$3")"
}

# check_asked <what it is> <question> | <what it is> --lines <a draft's lines>: refuses a question someone would have
# to untangle before answering it in one word (question-shape.sh)
check_asked() {
  local what="$1" wrong
  local -a asked=("$2")
  if [ "$2" = --lines ]; then
    IFS="$LINE_BREAK" read -r -a asked <<< "$3"
    asked=(--lines "${asked[@]}")
  fi
  wrong="$(bash "$here/question-shape.sh" "${asked[@]}")" \
    || die "$what asks in a shape the reader has to untangle:"$'\n'"$wrong"
}

check_person() {  # <value> [<who --for names: "answers the question" when not given>]
  local words who="${2:-answers the question}"
  read -r -a words <<< "$1"
  case "$1" in
    "") die "--for is empty: who $who, one or two words" ;;
    *"$TAB"* | *$'\n'* | *$'\r'*) die "--for has a tab or a line break: one line" ;;
    *[][*]*) die "--for \"$1\" has a bracket or a star: a plain name" ;;
  esac
  [ "${#words[@]}" -le "$MAX_PERSON_WORDS" ] && [ "$(char_count "$1")" -le "$MAX_PERSON_CHARS" ] \
    || die "--for \"$1\" is not one or two words of at most $MAX_PERSON_CHARS characters: who ${2:-answers it}"
}

# item_at <index> <list> <n> <what the page calls them>: the row of the page's nth item of that list
item_at() {
  local rows
  [[ $3 =~ ^[1-9][0-9]*$ ]] || die "\"$3\" is not a number as the page shows it"
  read -r -a rows <<< "$(page_items "$1" "$2" | tr '\n' ' ')"
  [ "$3" -le "${#rows[@]}" ] || die "\"${t_title[$1]}\" has ${#rows[@]} $4 on its page, no number $3"
  echo "${rows[$(($3 - 1))]}"
}

# not_said <index> <list> <text> [<row to leave out>]: refuses a line the page's list holds already
not_said() {
  local j n=0
  for j in $(page_items "$1" "$2"); do
    n=$((n + 1))
    [ "$j" = "${4-}" ] || [ "${g_text[$j]}" != "$3" ] || die "its page says so already, as number $n"
  done
}

change() {
  local usage_line='change takes add <title> --say <text>, set <title> <n> --say <text> or drop <title> <n>'
  local action="${1-}" i at="" n=""
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add) ;;
    set | drop)
      [ $# -ge 1 ] || die "$usage_line"
      at="$(item_at "$i" change "$1" "product changes")" || exit 1
      n="$1"
      shift
      ;;
    *) die "$usage_line" ;;
  esac
  if [ "$action" = drop ]; then
    [ $# -eq 0 ] || die "$usage_line"
    drop_row "$at"
    commit "change dropped: ${t_title[$i]} · number $n" "$i"
    return
  fi
  page_options --say "$@"
  check_line --say "$given_say" "$MAX_ITEM_CHARS"
  check_product_words --say "$given_say" "$i"
  not_said "$i" change "$given_say" "$at"
  if [ "$action" = set ]; then
    g_text[$at]="$given_say"
  else
    add_row "${t_file[$i]}" change "" "" "$given_say"
    n="$(page_items "$i" change | wc -l | tr -d ' ')"
  fi
  commit "change: ${t_title[$i]} · $n. $given_say" "$i"
}

resource() {
  local usage_line='resource takes add <title> --via <prefix> --link <target> [--say <label>] or drop <title> <n>'
  local action="${1-}" i j n listed rows
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add)
      page_options '--via --link --say' "$@"
      case "$given_via" in
        Slack | Artifact | Doc) ;;
        Ref)
          die "a file made in this work is recorded with: topics.sh <log> file add <title> --for <who> --link <path>"
          ;;
        PR | "Open PR") die "a PR is recorded with: topics.sh <log> pr <title> <url>" ;;
        ClickUp) die "a ticket is recorded with: topics.sh <log> ticket <title> <id|url>; any other page is a Doc" ;;
        *) die "--via \"$given_via\" is not $RESOURCE_VIAS" ;;
      esac
      check_link "$given_via" "$given_link" resource
      check_line --say "$given_say" "$MAX_LABEL_CHARS"
      case "$given_say" in *[][]*) die "--say has a bracket: plain words; the link carries it" ;; esac
      for j in $(page_items "$i" resource); do
        [ "${g_link[$j]}" != "$status_link" ] || { echo "resource: ${t_title[$i]} lists it already"; return 0; }
      done
      add_row "${t_file[$i]}" resource "$given_via" "$status_link" "$given_say"
      commit "resource: ${t_title[$i]} · $given_via: $given_say" "$i"
      ;;
    drop)
      [ $# -eq 1 ] || die "$usage_line"
      [[ $1 =~ ^[1-9][0-9]*$ ]] || die "\"$1\" is not a number as the page shows it"
      read -r -a listed <<< "${t_tickets[$i]} ${t_prs[$i]}"
      read -r -a rows <<< "$(page_items "$i" resource | tr '\n' ' ')"
      n=$(($1 - ${#listed[@]}))
      [ "$n" -ge 1 ] || die "number $1 is a ticket or a PR, which stays on the topic: drop takes a link of resource add"
      [ "$n" -le "${#rows[@]}" ] \
        || die "\"${t_title[$i]}\" lists $((${#listed[@]} + ${#rows[@]})) resources on its page, no number $1"
      drop_row "${rows[$((n - 1))]}"
      commit "resource dropped: ${t_title[$i]} · number $1" "$i"
      ;;
    *) die "$usage_line" ;;
  esac
}

question() {
  local usage_line='question takes add <title> --for <person> --say <question>, close <title> <n> --say <the answer>'
  usage_line+=' or drop <title> <n>'
  local action="${1-}" i at="" n=""
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add) ;;
    close | drop)
      [ $# -ge 1 ] || die "$usage_line"
      at="$(item_at "$i" question "$1" "open questions")" || exit 1
      n="$1"
      shift
      ;;
    *) die "$usage_line" ;;
  esac
  if [ "$action" = drop ]; then
    [ $# -eq 0 ] || die "$usage_line"
    drop_row "$at"
    commit "question dropped: ${t_title[$i]} · number $n" "$i"
    return
  fi
  page_options '--for --say' "$@"
  check_line --say "$given_say" "$MAX_ITEM_CHARS"
  check_product_words --say "$given_say" "$i"
  if [ "$action" = close ]; then
    g_list[$at]=answered g_answer[$at]="$given_say"
    commit "question closed: ${t_title[$i]} · ${g_lead[$at]}: ${g_text[$at]} → $given_say" "$i"
    return
  fi
  check_person "$given_for"
  [ "${given_say#*\?}" != "$given_say" ] || die "--say holds no \"?\": write it as a question"
  check_asked --say "$given_say"
  not_said "$i" question "$given_say"
  add_row "${t_file[$i]}" question "$given_for" "" "$given_say"
  commit "question: ${t_title[$i]} · $(page_items "$i" question | wc -l | tr -d ' '). $given_for: $given_say" "$i"
}

next_step() {
  local usage_line='next takes add <title> --do <kind> --say <text> [--link <url>], drop <title> <n> or clear <title>'
  local action="${1-}" i at j rows=()
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add)
      page_options '--do --say --link' "$@"
      case "$given_do" in
        review) [[ $given_link =~ $PULL ]] || die "a review step links the PR to review: --link its GitHub pull URL" ;;
        browser) [ -n "$given_link" ] || die "a browser step links the page to check: --link its URL" ;;
        send)
          [ -n "$(page_items "$i" draft)" ] || die "a send step sends a draft of the page, which has none: write it" \
            "first, topics.sh <log> draft add <title> --for <person> --say <line>..."
          ;;
        meeting | release | other) ;;
        "") die "--do is missing: $NEXT_KINDS" ;;
        *) die "--do \"$given_do\" is not $NEXT_KINDS" ;;
      esac
      [ -z "$given_link" ] || [[ $given_link =~ $WEB_URL ]] \
        || die "--link is one http:// or https:// URL, no space or bracket in it"
      check_line --say "$given_say" "$MAX_ITEM_CHARS"
      check_product_words --say "$given_say" "$i"
      not_said "$i" next "$given_say"
      add_row "${t_file[$i]}" next "$given_do" "$given_link" "$given_say"
      commit "next: ${t_title[$i]} · $(page_items "$i" next | wc -l | tr -d ' '). $given_do: $given_say" "$i"
      ;;
    drop)
      [ $# -eq 1 ] || die "$usage_line"
      at="$(item_at "$i" next "$1" "next steps")" || exit 1
      drop_row "$at"
      commit "next dropped: ${t_title[$i]} · number $1" "$i"
      ;;
    clear)
      [ $# -eq 0 ] || die "$usage_line"
      read -r -a rows <<< "$(page_items "$i" next | sort -rn | tr '\n' ' ')"
      [ ${#rows[@]} != 0 ] || return 0
      for j in "${rows[@]}"; do drop_row "$j"; done
      commit "next cleared: ${t_title[$i]} · ${#rows[@]} taken off" "$i"
      ;;
    *) die "$usage_line" ;;
  esac
}

# asked_line <HH:MM words>: the time, then the words cut at a word to MAX_ASKED_CHARS
asked_line() {
  local words="${1:6}" cut="" word
  if [ "$(char_count "$words")" -le "$MAX_ASKED_CHARS" ]; then
    cut="$words"
  else
    for word in $words; do
      [ "$(char_count "$cut${cut:+ }$word")" -le "$MAX_ASKED_CHARS" ] || break
      cut+="${cut:+ }$word"
    done
    cut="${cut:-${words:0:$MAX_ASKED_CHARS}}…"
  fi
  printf '%s %s' "${1:0:5}" "$cut"
}

# last_reply <title> <options>: the page's one reply, the one before it taken off
last_reply() {
  local usage_line='reply takes <title> --kind built|answered [--re "HH:MM <their words>"] --say <line>...'
  local i j pull="" asked="" rows=()
  [ $# -ge 1 ] || die "$usage_line"
  i="$(open_topic "$1")" || exit 1
  shift
  lines_options '--kind --re --say' "$@"
  case "$given_kind" in
    built)
      pull="$(printf '%s\n' "$given_lines" | tr "$LINE_BREAK" '\n' | grep -oE "$PULL_IN_TEXT" | head -n 1)"
      [ -n "$pull" ] || die "a built reply links the feature's draft PR: its lines hold no GitHub pull URL"
      ;;
    answered)
      given_re="$(printf '%s' "$given_re" | tr '\t\r\n' '   ' | tr -s ' ')"
      [[ $given_re =~ $ASKED ]] || die "an answered reply names what the user asked: --re \"HH:MM <their words>\""
      asked="$(asked_line "$given_re")"
      ;;
    "") die "--kind is missing: built (a feature built, its draft PR) or answered (the user's question, answered)" ;;
    *) die "--kind \"$given_kind\" is neither built nor answered" ;;
  esac
  [ -n "$given_lines" ] || die "--say is missing: the reply's lines, as the reply printed them"
  check_lines --say "$given_lines" "$MAX_REPLY_CHARS"
  read -r -a rows <<< "$(page_items "$i" reply | sort -rn | tr '\n' ' ')"
  for j in ${rows[@]+"${rows[@]}"}; do drop_row "$j"; done
  add_row "${t_file[$i]}" reply "$given_kind $day" "$pull" "$given_lines" "$asked"
  commit "reply: ${t_title[$i]} · $given_kind" "$i"
}

# check_lines <what it is> <lines, joined by LINE_BREAK> <most characters>: lines of a page, one at least not empty
check_lines() {
  local plain="${2//$LINE_BREAK/}" chars
  [[ $plain =~ [^[:space:]] ]] || die "$1 is empty"
  chars="$(char_count "$plain")"
  [ "$chars" -le "$3" ] || die "$1 has $chars characters, at most $3"
}

draft() {
  local usage_line='draft takes add <title> --for <person> [--link <url>] --say <line>... or drop <title> <n>'
  local action="${1-}" i at j
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add)
      lines_options '--for --link --say' "$@"
      check_person "$given_for" "gets the draft"
      [ -z "$given_link" ] || [[ $given_link =~ $URL ]] || die "--link is where the draft goes, one https:// URL"
      [ -n "$given_lines" ] || die "--say is missing: the draft's lines, as the user sends them"
      check_lines --say "$given_lines" "$MAX_DRAFT_CHARS"
      [[ ! ${given_lines//$LINE_BREAK/ } =~ $MACHINE_PATH ]] \
        || die "the draft holds a path on this machine, which means nothing to whoever gets it"
      ! printf '%s\n' "$given_lines" | tr "$LINE_BREAK" '\n' | grep -qE "$FENCE_LINE" \
        || die "a line of the draft is a fence: the page fences the draft itself"
      check_asked "the draft" --lines "$given_lines"
      for j in $(page_items "$i" draft); do
        [ "${g_text[$j]}" != "$given_lines" ] || die "its page holds that draft already"
      done
      add_row "${t_file[$i]}" draft "$given_for" "$given_link" "$given_lines"
      commit "draft: ${t_title[$i]} · $(page_items "$i" draft | wc -l | tr -d ' '). for $given_for" "$i"
      ;;
    drop)
      [ $# -eq 1 ] || die "$usage_line"
      at="$(item_at "$i" draft "$1" drafts)" || exit 1
      drop_row "$at"
      commit "draft dropped: ${t_title[$i]} · number $1" "$i"
      ;;
    *) die "$usage_line" ;;
  esac
}

# file_link <path|url>: status_link, a file as stored: an https URL as given; a file of a folder of the references
# folder as its path there, a bare name found in its kind's folder; any other file as its absolute path. Refused when
# no file is there
file_link() {
  local path="$1" root real=""
  case "$1" in
    "") die "--link is missing: the file's path, or its https:// URL" ;;
    *"$TAB"* | *$'\n'* | *$'\r'*) die "--link has a tab or a line break: one path" ;;
    https://*)
      [[ $1 =~ $URL ]] || die "--link \"$1\" is one https:// URL, no space or bracket in it"
      status_link="$1"
      return
      ;;
    http://*) die "--link \"$1\" is no file: give the file's path, or an https:// URL" ;;
    /*) ;;
    */*) path="$refs_folder/$1" ;;
    *)
      path="$refs_folder/$1"
      [ -f "$path" ] || ! [[ $1 =~ $KINDED_FILE ]] || path="$refs_folder/$(kind_dir "${BASH_REMATCH[1]}")/$1"
      ;;
  esac
  [ ! -f "$path" ] || real="$(realpath "$path" 2> /dev/null || true)"
  [ -n "$real" ] || die "--link \"$1\" is no file: a file of the references folder, $refs_folder, or an absolute path"
  root="$(realpath "$refs_folder" 2> /dev/null || true)"
  if [ -n "$root" ] && [ "${real#"$root/"}" != "$real" ]; then
    status_link="${real#"$root/"}"
    [ "${status_link#*/}" != "$status_link" ] \
      || die "a file at the top of the references folder is moved by the start: put it in its kind's folder first"
  else
    status_link="$real"
  fi
}

made_file() {
  local usage_line='file takes add <title> --for <person> --link <path|url> [--say <label>] or drop <title> <n>'
  local action="${1-}" i at j
  [ $# -ge 2 ] || die "$usage_line"
  i="$(open_topic "$2")" || exit 1
  shift 2
  case "$action" in
    add)
      page_options '--for --link --say' "$@"
      check_person "$given_for" "the file is for: you"
      file_link "$given_link"
      [ "$status_link" != "$TOPICS_DIR/${t_file[$i]}" ] || die "a page does not list itself"
      if [ -z "$given_say" ]; then
        case "$status_link" in
          https://*) die "--say is missing: what the link opens, at most $MAX_LABEL_CHARS characters" ;;
          /*) given_say="$(label_of_file "$status_link")" ;;
          *) given_say="$(label_of_file "$refs_folder/$status_link")" ;;
        esac
      fi
      check_line --say "$given_say" "$MAX_LABEL_CHARS"
      case "$given_say" in *[][]*) die "--say has a bracket: plain words; the link carries it" ;; esac
      for j in $(page_items "$i" file); do
        [ "${g_link[$j]}" != "$status_link" ] || { echo "file: ${t_title[$i]} lists it already"; return 0; }
      done
      add_row "${t_file[$i]}" file "$given_for" "$status_link" "$given_say"
      commit "file: ${t_title[$i]} · $given_say · for $given_for" "$i"
      ;;
    drop)
      [ $# -eq 1 ] || die "$usage_line"
      at="$(item_at "$i" file "$1" files)" || exit 1
      drop_row "$at"
      commit "file dropped: ${t_title[$i]} · number $1" "$i"
      ;;
    *) die "$usage_line" ;;
  esac
}

# page <title>: what a lane reads of its topic: where the page and the notes are, the page's lists as numbered there,
# and the questions answered, each with its answer
page() {
  [ $# -eq 1 ] || die "page takes one title"
  local i j
  i="$(the_topic "$1")" || exit 1
  echo "page: $(topic_path "$i") · the user's: only topics.sh next, reply, draft, file, change, resource and" \
    "question write it"
  echo "notes: $(notes_path "$i") · yours: steps, state, traps"
  render_page "$i" | awk '/^## / { on = 1 } /^Recorded / { on = 0 } on' | tidy_blanks
  [ -z "$(page_items "$i" answered)" ] || echo 'answered:'
  for j in $(page_items "$i" answered); do echo "- ${g_lead[$j]}: ${g_text[$j]} → ${g_answer[$j]}"; done
  [ -n "${t_closed[$i]}" ] || [ -n "$(page_items "$i" change)" ] \
    || echo "page: no product change recorded yet: say what changes for the people using the product, a line each," \
      "with topics.sh <log> change add \"${t_title[$i]}\" --say '<text>'"
}

add() {
  [ $# -ge 1 ] || die "add needs a title: add <title> [--ticket <id|url>]... [--pr <url>]..."
  local title tickets="" prs="" file path status=() i
  title="$(trim "$1")"
  shift
  check_name title "$title" "$MAX_TITLE_CHARS" "$MAX_TITLE_WORDS"
  i="$(topic_at "$title")" \
    && die "a topic titled \"${t_title[$i]}\" exists${t_closed[$i]:+, closed}: one title, one topic"
  while [ $# -gt 0 ]; do
    case "$1" in
      --ticket | --pr | --via | --link | --say) [ $# -ge 2 ] || die "$1 needs a value" ;;
      *) die "unknown argument \"$1\": use --ticket, --pr, --via, --link or --say" ;;
    esac
    case "$1" in
      --ticket) check_ticket "$2" && tickets="$(with_word "$tickets" "$2")" ;;
      --pr) check_pr "$2" && prs="$(with_word "$prs" "$2")" ;;
      *) status+=("$1" "$2") ;;
    esac
    shift 2
  done
  status_options ${status[@]+"${status[@]}"}
  if [ ${#status[@]} != 0 ]; then
    check_status "$given_via" "$given_link" "$given_say" "$day" ""
    case "$given_via" in PR | "Open PR") prs="$(with_word "$prs" "$status_link")" ;; esac
  fi
  file="$day-topic-$(slug_of "$title").md"
  path="$refs_folder/$TOPICS_DIR/$file"
  [ ! -e "$path" ] || die "$TOPICS_DIR/$file exists in the references folder: choose a title that names another file"
  [ ! -e "$notes_folder/$file" ] || die "$notes_folder/$file exists: choose a title that names another file"
  grep -q '^## ' "$template" || die "$template has no ## heading to start the topic's notes from"
  t_title+=("$title") t_file+=("$file") t_recorded+=("$day") t_via+=("${status[0]+$given_via}")
  t_link+=("${status[0]+$status_link}") t_date+=("${status[0]+$day}") t_say+=("${status[0]+$given_say}")
  t_tickets+=("$tickets") t_prs+=("$prs") t_projects+=("") t_closed+=("")
  commit "added: $title · $TOPICS_DIR/$file" "$((${#t_title[@]} - 1))"
}

rename_topic() {
  [ $# -eq 2 ] || die "rename takes a title and the new title"
  local i j title old notes
  i="$(the_topic "$1")" || exit 1
  title="$(trim "$2")"
  check_name title "$title" "$MAX_TITLE_CHARS" "$MAX_TITLE_WORDS"
  j="$(topic_at "$title")" && [ "$j" != "$i" ] \
    && die "a topic titled \"${t_title[$j]}\" exists${t_closed[$j]:+, closed}: one title, one topic"
  old="${t_title[$i]}"
  t_title[$i]="$title"
  commit "renamed: $old → $title · $TOPICS_DIR/${t_file[$i]}" "$i"
  notes="$(notes_path "$i")"
  TITLE="# $title" awk 'NR == 1 && /^# / { print ENVIRON["TITLE"]; next } { print }' "$notes" > "$notes.tmp.$$" \
    && mv "$notes.tmp.$$" "$notes"
}

set_status() {
  [ $# -ge 1 ] || die "status needs a title: status <title> --via <prefix> --link <target> --say <text>"
  local i
  i="$(the_topic "$1")" || exit 1
  shift
  status_options "$@"
  check_status "$given_via" "$given_link" "$given_say" "${given_date:-$day}" "${t_date[$i]}"
  case "$given_via" in PR | "Open PR") t_prs[$i]="$(with_word "${t_prs[$i]}" "$status_link")" ;; esac
  t_via[$i]="$given_via" t_link[$i]="$status_link" t_date[$i]="${given_date:-$day}" t_say[$i]="$given_say"
  commit "status: ${t_title[$i]} · $(status_shown "$i")" "$i"
}

add_ticket() {
  [ $# -eq 2 ] || die "ticket takes a title and an id or URL"
  local i
  i="$(the_topic "$1")" || exit 1
  check_ticket "$2"
  t_tickets[$i]="$(with_word "${t_tickets[$i]}" "$2")"
  commit "ticket: ${t_title[$i]} · $ticket_id" "$i"
}

add_pr() {
  [ $# -eq 2 ] || die "pr takes a title and a GitHub pull URL"
  local i
  i="$(the_topic "$1")" || exit 1
  check_pr "$2"
  t_prs[$i]="$(with_word "${t_prs[$i]}" "$2")"
  commit "pr: ${t_title[$i]} · $2" "$i"
}

close_topic() {
  [ $# -eq 1 ] || die "close takes one title"
  local i
  i="$(the_topic "$1")" || exit 1
  [ -z "${t_closed[$i]}" ] || die "\"${t_title[$i]}\" was closed ${t_closed[$i]}"
  t_closed[$i]="$day"
  commit "closed: ${t_title[$i]}" "$i"
}

reopen_topic() {
  [ $# -eq 1 ] || die "reopen takes one title"
  local i
  i="$(the_topic "$1")" || exit 1
  [ -n "${t_closed[$i]}" ] || die "\"${t_title[$i]}\" is open"
  t_closed[$i]=""
  commit "reopened: ${t_title[$i]}" "$i"
}

project() {
  local action="${1-}" name about="" i j file
  [ $# -ge 2 ] || die "project takes add <name> --about <line>, or link|unlink <name> <title>"
  name="$(trim "$2")"
  shift 2
  case "$action" in
    add)
      [ $# -eq 2 ] && [ "$1" = --about ] || die "project add takes <name> --about <line>"
      about="$(trim "$2")"
      check_name "project name" "$name" "$MAX_PROJECT_CHARS"
      i="$(project_at "$name")" && die "a project named \"${p_name[$i]}\" exists"
      case "$about" in
        "") die "--about is empty: one line on what the project is for" ;;
        *"$TAB"* | *$'\n'* | *$'\r'*) die "--about has a tab or a line break: one line" ;;
      esac
      [ "$(char_count "$about")" -le "$MAX_ABOUT_CHARS" ] || die "--about has more than $MAX_ABOUT_CHARS characters"
      file="$day-project-$(slug_of "$name").md"
      [ ! -e "$refs_folder/$PROJECTS_DIR/$file" ] \
        || die "$PROJECTS_DIR/$file exists in the references folder: choose another name"
      p_name+=("$name") p_file+=("$file") p_created+=("$day") p_about+=("$about")
      commit "project added: $name · $PROJECTS_DIR/$file"
      ;;
    link | unlink)
      [ $# -eq 1 ] || die "project $action takes <name> <title>"
      i="$(project_at "$name")" || die "no project named \"$name\""
      j="$(the_topic "$1")" || exit 1
      if [ "$action" = link ]; then
        t_projects[$j]="$(with_word "${t_projects[$j]}" "${p_file[$i]}")"
      else
        t_projects[$j]="$(without_word "${t_projects[$j]}" "${p_file[$i]}")"
      fi
      commit "project ${action}ed: ${p_name[$i]} · ${t_title[$j]}" "$j"
      ;;
    *) die "project takes add, link or unlink" ;;
  esac
}

list() {
  local i n=0 line
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ -z "${t_closed[$i]}" ] || continue
    n=$((n + 1))
    line="- ${t_title[$i]} · $(status_shown "$i")"
    [ -z "${t_tickets[$i]}" ] || line+=" · tickets $(joined ticket_id_of "${t_tickets[$i]}")"
    [ -z "${t_prs[$i]}" ] || line+=" · PRs $(joined pr_name "${t_prs[$i]}")"
    echo "$line · $TOPICS_DIR/${t_file[$i]}"
  done
  [ "$n" != 0 ] || echo '- none'
}

ticket_id_of() { check_ticket "$1" && printf '%s' "$ticket_id"; }

pr_name() { [[ $1 =~ $PULL ]] && printf '%s#%s' "${BASH_REMATCH[1]#*/}" "${BASH_REMATCH[2]}"; }

# next_of <index>: the text after the **Next:** label of the topic's notes
next_of() {
  awk '/^\*\*Next:\*\* / { sub(/^\*\*Next:\*\* /, ""); print; exit }' "$(notes_path "$1")" 2> /dev/null
}

check() {
  local i n=0 stale=0 ticket lines="" needs="" next
  for ((i = 0; i < ${#t_title[@]}; i++)); do
    [ -z "${t_closed[$i]}" ] || continue
    n=$((n + 1))
    if [ -f "$log" ] && { [ -z "${t_date[$i]}" ] || [[ ${t_date[$i]} < $day ]]; }; then
      for ticket in ${t_tickets[$i]}; do
        check_ticket "$ticket"
        grep -qwF -- "$ticket_id" "$log" || continue
        stale=$((stale + 1))
        lines+="- stale: ${t_title[$i]} · status ${t_date[$i]:-none}"$'\n'
        break
      done
    fi
    next="$(next_of "$i" | sed -E 's/\[([^]]*)\]\([^)]*\)/\1/g')"
    case "$(lower "$next")" in
      you | "you "* | "you,"* | "you:"* | "you —"*)
        next="${next#*— }"
        [ "$(char_count "$next")" -le "$MAX_NEXT_CHARS" ] || next="${next:0:$((MAX_NEXT_CHARS - 1))}…"
        needs+="- needs you: ${t_title[$i]} · \"$next\""$'\n'
        ;;
    esac
  done
  echo "topics: $n open · stale for tickets in the log: $stale · $refs_folder/topics.md"
  printf '%s%s' "$lines" "$needs"
}

days_before() {  # <day> <n>
  date -j -v-"$2"d -f %F "$1" +%F 2> /dev/null || date -d "$1 -$2 days" +%F
}

# contains <repo> <tag> <sha>: whether the tag's history holds the commit
contains() {
  local status
  status="$(gh api "repos/$1/compare/$2...$3" --jq .status 2> /dev/null)" || return 1
  [ "$status" = behind ] || [ "$status" = identical ]
}

# read_notes <repo> <tag> <the tag listed before it, or empty>: the release's rows in release-prs.tsv replaced by
# the PRs its notes list under "What's Changed", "* <title> by @<author> in <pull URL>", in their order; notes_count,
# how many; notes_compare, the notes' Full Changelog link, else the compare from the tag before, else none. When the
# notes cannot be read, notes_compare is empty and nothing is replaced.
read_notes() {
  local body prs line i
  local keep_repo=() keep_tag=() keep_pr=() keep_title=() keep_author=()
  notes_compare="" notes_count=0
  body="$(gh api "repos/$1/releases/tags/$2" --jq '.body // ""' 2> /dev/null)" || return 0
  body="$(printf '%s\n' "$body" | tr -d '\r')"
  prs="$(printf '%s\n' "$body" | awk -v pull="$NOTES_PULL" '
    /^#+ / { inside = ($0 ~ /^#+ What[^ ]*s Changed[[:space:]]*$/); next }
    !inside || !/^[*-] / || NF < 5 || $(NF - 1) != "in" || $(NF - 2) !~ /^@./ || $NF !~ pull { next }
    {
      title = substr($0, 3, length($0) - 2 - length(" by " $(NF - 2) " in " $NF))
      gsub(/\t/, " ", title)
      printf "%s\t%s\t%s\n", $NF, substr($(NF - 2), 2), title
    }')"
  notes_compare="$(printf '%s\n' "$body" | sed -nE "s|$NOTES_COMPARE|\1|p" | head -n 1)"
  [ -n "$notes_compare" ] || [ -z "$3" ] || notes_compare="https://github.com/$1/compare/$3...$2"
  notes_compare="${notes_compare:-$NO_COMPARE}"
  for ((i = 0; i < ${#n_repo[@]}; i++)); do
    [ "${n_repo[$i]}" != "$1" ] || [ "${n_tag[$i]}" != "$2" ] || continue
    keep_repo+=("${n_repo[$i]}") keep_tag+=("${n_tag[$i]}") keep_pr+=("${n_pr[$i]}") keep_title+=("${n_title[$i]}")
    keep_author+=("${n_author[$i]}")
  done
  n_repo=(${keep_repo[@]+"${keep_repo[@]}"}) n_tag=(${keep_tag[@]+"${keep_tag[@]}"})
  n_pr=(${keep_pr[@]+"${keep_pr[@]}"}) n_title=(${keep_title[@]+"${keep_title[@]}"})
  n_author=(${keep_author[@]+"${keep_author[@]}"})
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    split_fields "$line"
    n_repo+=("$1") n_tag+=("$2") n_pr+=("${fields[0]}") n_author+=("${fields[1]}") n_title+=("$(trim "${fields[2]}")")
    notes_count=$((notes_count + 1))
  done <<< "$prs"
}

releases() {
  [ $# -eq 1 ] || { [ $# -eq 3 ] && [ "$2" = --tag ] && [ -n "$3" ]; } && [[ $1 =~ $REPO ]] \
    || die "releases takes one <owner>/<repo>, and --tag <tag> to count one release again"
  local repo="$1" again="${3-}" at me listed since="" i k m tag date author prev shipped file pr sha line f
  local tags=() dates=() authors=() pr_urls=() pr_shas=() recorded=0 filled=0
  command -v gh > /dev/null || { echo "releases: gh not found, nothing recorded"; return 0; }
  me="$(gh api user --jq .login 2> /dev/null)" || { echo "releases: gh is not signed in, nothing recorded"; return 0; }
  listed="$(gh api "repos/$repo/releases?per_page=50" \
    --jq '.[] | select(.draft | not) | [.tag_name, .published_at[0:10], .author.login] | @tsv' 2> /dev/null)" \
    || { echo "releases: could not list $repo's releases, nothing recorded"; return 0; }
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    split_fields "$line"
    tags+=("${fields[0]-}") dates+=("${fields[1]-}") authors+=("${fields[2]-}")
  done <<< "$listed"
  for ((i = 0; i < ${#r_repo[@]}; i++)); do
    [ "${r_repo[$i]}" != "$repo" ] || [[ ! ${r_date[$i]} > $since ]] || since="${r_date[$i]}"
  done
  [ -n "$since" ] || since="$(days_before "$day" "$FIRST_RELEASE_DAYS")"
  for ((i = 0; i < ${#r_repo[@]}; i++)); do
    [ -z "$again" ] && [ "${r_repo[$i]}" = "$repo" ] && [ -z "${r_compare[$i]}" ] || continue
    prev=""
    for ((k = 0; k < ${#tags[@]}; k++)); do [ "${tags[$k]}" != "${r_tag[$i]}" ] || prev="${tags[$((k + 1))]-}"; done
    read_notes "$repo" "${r_tag[$i]}" "$prev"
    [ -n "$notes_compare" ] || continue
    r_compare[$i]="$notes_compare"
    filled=$((filled + 1))
    echo "releases: notes read for ${r_tag[$i]} · $notes_count PRs"
  done
  for ((k = ${#tags[@]} - 1; k >= 0; k--)); do
    tag="${tags[$k]}" date="${dates[$k]}" author="${authors[$k]}"
    [ "$author" = "$me" ] || continue
    if [ -n "$again" ]; then
      [ "$tag" = "$again" ] || continue
    else
      [[ ! $date < $since ]] || continue
    fi
    at=""
    for ((i = 0; i < ${#r_repo[@]}; i++)); do
      [ "${r_repo[$i]}" != "$repo" ] || [ "${r_tag[$i]}" != "$tag" ] || at="$i"
    done
    [ -z "$at" ] || [ -n "$again" ] || continue
    prev="${tags[$((k + 1))]-}"
    shipped=""
    for ((i = 0; i < ${#t_title[@]}; i++)); do
      for pr in ${t_prs[$i]}; do
        [[ $pr =~ $PULL ]] && [ "$(lower "${BASH_REMATCH[1]}")" = "$(lower "$repo")" ] || continue
        sha=""
        for ((m = 0; m < ${#pr_urls[@]}; m++)); do [ "${pr_urls[$m]}" != "$pr" ] || sha="${pr_shas[$m]}"; done
        if [ -z "$sha" ]; then
          sha="$(gh pr view "$pr" --json mergeCommit --jq '.mergeCommit.oid // empty' 2> /dev/null)" || sha=""
          pr_urls+=("$pr") pr_shas+=("${sha:--}")
        fi
        [ -n "$sha" ] && [ "$sha" != - ] || continue
        contains "$repo" "$tag" "$sha" || continue
        [ -z "$prev" ] || ! contains "$repo" "$prev" "$sha" || continue
        shipped="$(with_word "$shipped" "${t_file[$i]}")"
        break
      done
    done
    read_notes "$repo" "$tag" "$prev"
    if [ -n "$at" ]; then
      r_topics[$at]="$shipped"
      [ -z "$notes_compare" ] || r_compare[$at]="$notes_compare"
    else
      r_repo+=("$repo") r_tag+=("$tag") r_date+=("$date") r_topics+=("$shipped") r_compare+=("$notes_compare")
    fi
    recorded=$((recorded + 1))
    file=""
    for f in $shipped; do file+="${file:+, }$(title_of_file "$f")"; done
    line="$notes_count PRs"
    [ -n "$notes_compare" ] || line="notes not read"
    echo "releases: recorded $tag · $date · $line · ${file:-no topic shipped}"
  done
  [ "$recorded" != 0 ] || [ -z "$again" ] || die "no release $again by $me in $repo's last 50"
  [ "$recorded" != 0 ] || echo "releases: nothing new by $me in $repo since $since"
  [ "$recorded$filled" = 00 ] || { save && render_lists; }
}

case "$command" in
  add | rename | project | releases) general_only "topics.sh $command"
    [ "$command" != add ] || not_a_lane_name "${1-}"
    [ "$command" != rename ] || not_a_lane_name "${2-}" ;;
  status | ticket | pr | close | reopen) own_lane_only "${1-}" ;;
  change | resource | question | next | draft | file) own_lane_only "${2-}" ;;
  reply) own_lane_only "${1-}" ;;
esac
case "$command" in
  list | check | page) ;;
  *) take_write_lock "$logs" ;;
esac
load
case "$command" in
  add) add "$@" ;;
  rename) rename_topic "$@" ;;
  status) set_status "$@" ;;
  ticket) add_ticket "$@" ;;
  pr) add_pr "$@" ;;
  change) change "$@" ;;
  resource) resource "$@" ;;
  question) question "$@" ;;
  next) next_step "$@" ;;
  reply) last_reply "$@" ;;
  draft) draft "$@" ;;
  file) made_file "$@" ;;
  page) page "$@" ;;
  close) close_topic "$@" ;;
  reopen) reopen_topic "$@" ;;
  project) project "$@" ;;
  list) list ;;
  check) check ;;
  releases) releases "$@" ;;
  render) render && echo "rendered ${#t_title[@]} topics into $refs_folder" ;;
  *) usage >&2; die "unknown command \"$command\"" ;;
esac
