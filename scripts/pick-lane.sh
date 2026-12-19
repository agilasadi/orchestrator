#!/usr/bin/env bash
# Pick lane: the goals a user's message is about when it names none, read by a small model from each open goal's
# latest reply (lanes.sh latest). The band runs it only after lanes.sh route found no goal, ticket or PR in the words.
#   pick-lane.sh <log> --text <words>
#     prints "<sure|unsure>\t<lane>...": the lanes the message goes to, one or more; when the model is unsure, a
#     second line "<option>..." of the lanes to ask the user about: the goals, its picks first, then always general.
#     A lane is an open goal's name or general; general is picked only alone. Fails, the reason on stderr, when the
#     model does not answer in time or names no open goal; the band then routes as before.
# The goal picked on the band is not told: given it, the model sent there what answered another goal's reply, the
# fault that made the model route at all (2 Dec). ORCHESTRATOR_CLAUDE (the claude binary), ORCHESTRATOR_ROUTER_MODEL
# (haiku) and ORCHESTRATOR_ROUTER_SECONDS (20) override the defaults.
set -fuo pipefail

GENERAL=general
MAX_OPTIONS=3
SYSTEM="You route one message to the goals it is about. The user runs several goals at once; each goal below shows \
the latest reply the user was shown from it and when. The user mostly answers the reply they read last without \
naming its goal, but may go back to an older goal, speak to several goals in one message, or start something new. \
In goals, list every goal the message speaks to by its exact name from the headings, most likely first; usually \
that is one. Answer \"general\" alone for something no goal covers or a remark about the assistant itself. Set \
sure to true only when the message plainly belongs to exactly those goals. When you cannot tell, set sure to false \
and list in options the names it might be about, most likely first, at most $MAX_OPTIONS."

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }
die() { echo "pick-lane.sh: $*" >&2; exit 1; }

log="${1-}"
case "$log" in
  *.md) shift ;;
  *) usage >&2; die "the first argument is the day's log, <logs>/YYYY-MM-DD.md" ;;
esac
text=""
while [ $# -gt 0 ]; do
  case "$1" in
    --text) text="${2-}"; shift 2 ;;
    *) die "takes --text <words>, not $1" ;;
  esac
done
[ -n "$text" ] || die "--text is empty"

here="$(dirname "$0")"
latest="$(bash "$here/lanes.sh" "$log" latest)" || die "lanes.sh latest failed"
[ -n "$latest" ] || { printf 'sure\t%s\n' "$GENERAL"; exit 0; }
lanes="$({ printf '%s\n' "$latest" | awk -F ' · ' '/^## / { sub(/^## /, "", $1); print $1 }'; echo "$GENERAL"; } |
  jq -R . | jq -sc .)"
# The lanes as an enum: free text let the model answer with a goal's why ("Re-approve PR; you merge").
schema="$(jq -nc --argjson lanes "$lanes" '{type: "object", additionalProperties: false,
  required: ["goals", "sure", "options"], properties: {goals: {type: "array", minItems: 1, items: {enum: $lanes}},
  sure: {type: "boolean"}, options: {type: "array", items: {enum: $lanes}}}}')"

claude="${ORCHESTRATOR_CLAUDE:-$(command -v claude || printf '%s' "$HOME/.local/bin/claude")}"
[ -x "$claude" ] || die "no claude binary at $claude"
# An empty folder and only project settings: the call loads no plugin, hook or memory of the user's, so it never
# reaches this band again and reads about two thousand tokens.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
{
  printf '%s\n\n' "$latest"
  printf 'The message:\n%s\n' "$text"
} > "$work/prompt"
answer="$(cd "$work" && perl -e 'alarm shift; exec @ARGV' "${ORCHESTRATOR_ROUTER_SECONDS:-20}" \
  "$claude" -p --model "${ORCHESTRATOR_ROUTER_MODEL:-haiku}" --setting-sources project --strict-mcp-config \
  --tools "" --no-session-persistence --output-format json --json-schema "$schema" --system-prompt "$SYSTEM" \
  < "$work/prompt" 2> "$work/err")" || die "the model did not answer: $(tail -1 "$work/err")"

choice="$(printf '%s' "$answer" | jq -c '.structured_output // empty' 2> /dev/null)"
[ -n "$choice" ] || die "the model's answer has no structured output: $(printf '%s' "$answer" | head -c 200)"
# Its picks, each once, general only when no goal is among them. Unsure: then the picks and its options that are
# goals, each once, the first MAX_OPTIONS; then always general.
lines="$(printf '%s' "$choice" | jq -r --argjson lanes "$lanes" --argjson max "$MAX_OPTIONS" --arg general "$GENERAL" '
  def lane: . as $name | $lanes | index([$name]) != null;
  def once: reduce .[] as $name ([]; if index([$name]) then . else . + [$name] end);
  select((.goals | length) > 0 and all(.goals[]; lane))
  | (.goals | once | map(select(. != $general))) as $goals
  | (if $goals == [] then [$general] else $goals end) as $picks
  | if .sure then "sure\t\($picks | join("\t"))"
    else "unsure\t\($picks | join("\t"))\n\($goals + [.options[] | select(lane and . != $general)] | once
      | .[:$max] + [$general] | join("\t"))" end')"
[ -n "$lines" ] || die "the model named \"$(printf '%s' "$choice" | jq -r '.goals // [] | join(", ")')\", no open goal"
printf '%s\n' "$lines"
