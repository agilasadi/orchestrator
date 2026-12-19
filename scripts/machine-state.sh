#!/usr/bin/env bash
# Machine facts for a coordinator close or start: the log's closed stamp and last write, worktrees with unpushed
# or uncommitted work, ticket containers, the live build, dev servers running from the workspace and the open topics
# (topics.sh check). Read-only: no fetch, no prune, no writes, no network.
# Exits 0 even when a tool is missing.
#   machine-state.sh <workspace> <logs> [--log <path> | --log today]
# --log today is the newest daily log: a day that ran past midnight is still open on its own date.
# <workspace> and <logs> may be empty: its environment variable, else the default, applies.
set -uo pipefail

. "$(dirname "$0")/dirs.sh"
WORKSPACE="$(resolve_dir "${1-}" "${ORCHESTRATOR_WORKSPACE:-}" "$PWD")"
LOGS="$(resolve_dir "${2-}" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
shift $(( $# < 2 ? $# : 2 )); LOG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --log) LOG="${2:?--log needs a path}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
today="$(date +%F)"
if [ "$LOG" = today ]; then
  LOG="$(ls "$LOGS"/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md 2>/dev/null | tail -n 1)"
  LOG="${LOG:-$LOGS/$today.md}"
fi
logday="$today"
echo "time: $(date +%H:%M)"

if [ -n "$LOG" ]; then
  shown="$(printf '%s' "$LOG" | sed "s|^$HOME|~|")"
  if [ -f "$LOG" ]; then
    written="$(date -r "$LOG" '+%Y-%m-%d %H:%M')"
    closed="$(grep -m1 -E '^Updated [0-9:]+ · closed by /(coordinator:end|end-orchestration)' "$LOG" \
      | grep -oE '[0-9]{2}:[0-9]{2}' | head -1)"
    closed_state="no"; [ -n "$closed" ] && closed_state="yes at $closed"
    echo "log: $shown · last written $written · closed: $closed_state"
    day="$(basename "$LOG" .md)"
    printf '%s' "$day" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' && logday="$day"
  else
    echo "log: $shown · no log"
  fi
fi

total=0 unpushed_n=0 dirty_n=0 lines=""
for repo in "$WORKSPACE" "$WORKSPACE"/*/; do
  repo="${repo%/}"; [ -e "$repo/.git" ] || continue
  while read -r wt; do
    [ -n "$wt" ] && [ -d "$wt" ] || continue
    total=$((total+1))
    short="${wt#"$WORKSPACE"/}"
    branch="$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null)"
    dirty="$(git -C "$wt" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
    unpushed="$(git -C "$wt" log --oneline HEAD --not --remotes 2>/dev/null | wc -l | tr -d ' ')"
    [ "$dirty" = 0 ] && [ "$unpushed" = 0 ] && continue
    [ "$dirty" != 0 ] && dirty_n=$((dirty_n+1))
    [ "$unpushed" != 0 ] && unpushed_n=$((unpushed_n+1))
    state="clean"; [ "$dirty" != 0 ] && state="$dirty uncommitted"
    last="$(git -C "$wt" log -1 --format='%h %ar' 2>/dev/null)"
    lines+="- $short · $branch · $unpushed unpushed · $state · $last"$'\n'
  done < <(git -C "$repo" worktree list --porcelain 2>/dev/null | awk '/^worktree /{print substr($0, 10)}' | tail -n +2)
done
echo "worktrees: $total · unpushed $unpushed_n · uncommitted $dirty_n"
printf '%s' "$lines"

if docker info >/dev/null 2>&1; then
  all="$(docker ps -a --format '{{.Names}}\t{{.Status}}' 2>/dev/null)"
  ticket="$(printf '%s\n' "$all" | awk -F'\t' '{ n = split($1, p, "-"); s = p[n] }
    length(s) >= 9 && s ~ /^[0-9a-z]+$/ && s ~ /[0-9]/')"
  echo "containers: ticket containers $(printf '%s\n' "$ticket" | grep -c .)"
  printf '%s\n' "$ticket" | while IFS=$'\t' read -r name status; do
    [ -n "$name" ] || continue
    service="${name%-*}"
    compose="$(printf '%s\n' "$all" | awk -F'\t' -v s="$service" '$1 == s { print $2 }')"
    line="- $name · $status"
    [ -n "$compose" ] && line+=" · compose \`$service\` $compose"
    echo "$line"
  done
else
  echo "containers: docker not running"
fi

switch="$(dirname "$0")/switch-build.sh"
if [ -f "$switch" ]; then
  bstatus="$(bash "$switch" "$WORKSPACE" "$LOGS" --status 2>/dev/null)"; bfirst="${bstatus%%$'\n'*}"
  echo "${bfirst:-build: unknown}"
  case "$bfirst" in *partial*|*CONFLICT*) printf '%s\n' "$bstatus" | sed -n '2,$p' ;; esac
else
  echo "build: unknown (switch-build.sh missing)"
fi

servers=""
while read -r pid port; do
  [ -n "$pid" ] || continue
  cwd="$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -1)"
  case "$cwd" in "$WORKSPACE"/*) ;; *) continue ;; esac
  short="${cwd#"$WORKSPACE"/}"
  who=""; case "$short" in *.wt-*|*-wt/*) ;; *) who=" (main checkout: the user's)" ;; esac
  since="$(ps -o lstart= -p "$pid" 2>/dev/null | awk '{ print $2, $3, substr($4, 1, 5) }')"
  servers+="- :$port · $(basename "$(ps -o comm= -p "$pid")") $pid · $short$who · since $since"$'\n'
done < <(lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null \
  | awk 'NR > 1 && $1 ~ /^(node|php|python|nuxt|vite)/ { sub(/.*:/, "", $9); print $2, $9 }' \
  | sort -k1,1n -k2,2n | awk '!seen[$1]++')
echo "dev servers: $(printf '%s' "$servers" | grep -c .)"
printf '%s' "$servers"

topics_log="${LOG:-$LOGS/$today.md}"
[ -f "$LOGS/topics.tsv" ] && bash "$(dirname "$0")/topics.sh" "$topics_log" check 2>&1

exit 0
