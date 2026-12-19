#!/usr/bin/env bash
# What waits on someone else, from a daily log's Current state.
# `waiting` lines: each goal waiting on a person, and since when: walks back through the earlier daily logs while
# each still has that goal waiting on the same person; a log without such a Goals line stops the walk. `· ping`
# marks a wait of ORCHESTRATOR_PING_DAYS working days (Mon-Fri, default 2) or more.
# `deploy` lines: each PR the Current state links that is merged and whose body has a "Deploy steps" heading,
# until a line of the log names that PR (its URL or #number) with the word "ran". Needs gh; says so without it.
# Read-only.
#   waiting.sh <log>
set -uo pipefail

LOG="${1:?usage: waiting.sh <log>}"
logs="$(dirname "$LOG")"
ping_days="${ORCHESTRATOR_PING_DAYS:-2}"
today="${ORCHESTRATOR_DATE:-$(date +%F)}"
MAX_STEPS=5

next_day() { date -j -v+1d -f %F "$1" +%F 2>/dev/null || date -d "$1 + 1 day" +%F; }
weekday() { date -j -f %F "$1" +%u 2>/dev/null || date -d "$1" +%u; }

current_state() { awk '/^## /{ cs = ($0 ~ /^## Current state/) } cs' "$1"; }

goals() {
  current_state "$1" | awk '/^\*\*/ { g = ($0 ~ /^\*\*Goals\*\*/); next } g && /^- /'
}

waiting_lines() {
  goals "$1" | awk -F ' · ' '$2 ~ /^waiting on [^:]+: / {
    who = $2; sub(/^waiting on /, "", who); sub(/: .*/, "", who)
    why = $2; sub(/^waiting on [^:]+: /, "", why)
    printf "%s\t%s\t%s\t%s\n", substr($1, 3), who, why, $3 }'
}

working_days() {
  local d="$1" n=0
  while [ "$d" \< "$today" ]; do
    d="$(next_day "$d")"
    [ "$(weekday "$d")" -le 5 ] && n=$((n+1))
  done
  echo "$n"
}

start="$(basename "$LOG" .md)"
earlier="$(ls "$logs"/????-??-??.md 2>/dev/null | sort -r | awk -v s="$start" '{ d = $0; sub(/.*\//, "", d) }
  substr(d, 1, 10) < s')"
lines="$(waiting_lines "$LOG")"

echo "waiting: $(printf '%s' "$lines" | grep -c .) goals on others · ping from $ping_days working days"
while IFS=$'\t' read -r name who why link; do
  [ -n "$name" ] || continue
  since="$start"
  while read -r day; do
    [ -n "$day" ] || continue
    waiting_lines "$day" | awk -F '\t' -v n="$name" -v w="$who" '$1 == n && $2 == w { f = 1 } END { exit !f }' \
      || break
    since="$(basename "$day" .md)"
  done <<< "$earlier"
  n="$(working_days "$since")"
  line="- $name · waiting on $who since $since · $n working days · $why${link:+ · $link}"
  [ "$n" -ge "$ping_days" ] && line+=" · ping"
  echo "$line"
done <<< "$lines"

confirmed() {  # <owner/repo> <number>: a line of the log names the PR with the word "ran"
  local url="github.com/$1/pull/$2"
  grep -iE "(^|[^[:alnum:]])ran([^[:alnum:]]|$)" "$LOG" \
    | grep -qE "$url([^0-9]|$)|#$2([^0-9]|$)"
}

prs="$(current_state "$LOG" | grep -oE 'https://github\.com/[^/ )]+/[^/ )]+/pull/[0-9]+' | sort -u)"
if [ -z "$prs" ]; then
  echo "deploy: no PR linked in Current state"
  exit 0
fi
if ! command -v gh >/dev/null 2>&1; then
  echo "deploy: gh not found, so $(printf '%s\n' "$prs" | grep -c .) linked PRs were not checked for deploy steps"
  exit 0
fi

found="" failed=0
while read -r url; do
  slug="$(printf '%s' "$url" | sed -E 's#^https://github\.com/##; s#/pull/[0-9]+$##')"
  number="${url##*/}"
  view="$(gh pr view "$url" --json state,mergedAt,body --jq '"\(.state)\t\(.mergedAt // "")\n\(.body)"' 2>/dev/null)" \
    || { failed=$((failed+1)); continue; }
  state="$(printf '%s\n' "$view" | head -1 | cut -f1)"
  merged="$(printf '%s\n' "$view" | head -1 | cut -f2 | cut -c1-10)"
  [ "$state" = MERGED ] || continue
  steps="$(printf '%s\n' "$view" | tail -n +2 | tr -d '\r' | awk '
    /^#+[[:space:]]*[Dd]eploy steps/ { s = 1; next }
    s && /^#+[[:space:]]/ { exit }
    s && NF' )"
  [ -n "$steps" ] || continue
  confirmed "$slug" "$number" && continue
  found+="- $slug#$number merged $merged · $(printf '%s\n' "$steps" | grep -c .) steps · $url"$'\n'
  found+="$(printf '%s\n' "$steps" | head -n "$MAX_STEPS" | cut -c1-200 | sed 's/^/  /')"$'\n'
done <<< "$prs"

count="$(printf '%s' "$found" | grep -c '^- ')"
echo "deploy: $count merged PRs with deploy steps nobody confirmed ran" \
  "(a log line naming the PR with \"ran\" clears one)"
printf '%s' "$found"
[ "$failed" = 0 ] || echo "deploy: $failed linked PRs not checked (gh failed)"
exit 0
