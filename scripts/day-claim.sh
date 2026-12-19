#!/usr/bin/env bash
# Shared mode's day session: the one session that picks the day up, its first prompt of the day, and that the user
# may keep open as the day's reference. One claim a day, in <logs>/.day-session, taken under the write lock so two
# sessions sending their first prompt at once never both pick up.
#   day-claim.sh <logs> claim <session>   takes today's claim when nobody holds it, or when its holder took it more
#                                         than CLAIM_STALE_SECONDS ago and today's log is still missing (that session
#                                         died mid-pickup)
#   day-claim.sh <logs> show              today's claim, nothing taken
#   day-claim.sh <logs> close <session>   /coordinator:end: the day is closed; the claim stays with its holder
#   day-claim.sh <logs> reopen <session>  /coordinator:start after a close: the claim goes to that session, open
# Prints `day: claimed` (yours now: pick up first), `day: mine` (yours already), `day: held` (another session's) or
# `day: none` (show, nobody holds it); then `session: <holder>`, `log: open|missing` and, once closed, `closed: HH:MM`.
# <logs> may be empty: ORCHESTRATOR_LOGS, else the default, applies. ORCHESTRATOR_DATE sets today.
set -euo pipefail

here="$(dirname "$0")"
. "$here/dirs.sh"
. "$here/lock.sh"
usage='usage: day-claim.sh <logs> claim|close|reopen <session> | day-claim.sh <logs> show'
CLAIM_STALE_SECONDS=600
[ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }
logs="$(resolve_dir "$1" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
action="$2"
session="${3-}"
case "$action" in
  claim | close | reopen) [ -n "$session" ] || { echo "$usage" >&2; exit 2; } ;;
  show) ;;
  *) echo "$usage" >&2; exit 2 ;;
esac
today="${ORCHESTRATOR_DATE:-$(date +%F)}"
file="$logs/.day-session"
log="$logs/$today.md"

mkdir -p "$logs"
take_write_lock "$logs"

holder='' claimed_at=0 closed=''
if [ -f "$file" ]; then
  IFS=$'\t' read -r day id at shut < "$file" || true
  if [ "${day-}" = "$today" ]; then
    holder="${id-}"
    claimed_at="${at:-0}"
    closed="${shut-}"
  fi
fi

write() {  # <holder> <closed HH:MM or empty>
  printf '%s\t%s\t%s\t%s\n' "$today" "$1" "$(date +%s)" "$2" > "$file.tmp.$$"
  mv "$file.tmp.$$" "$file"
}

result=''
case "$action" in
  show) result="$([ -n "$holder" ] && echo held || echo none)" ;;
  claim)
    is_stale=0
    [ -n "$holder" ] && [ ! -f "$log" ] && [ $(($(date +%s) - claimed_at)) -gt "$CLAIM_STALE_SECONDS" ] && is_stale=1
    if [ "$holder" = "$session" ]; then
      result=mine
    elif [ -z "$holder" ] || [ "$is_stale" = 1 ]; then
      holder="$session" closed=''
      write "$holder" ''
      result=claimed
    else
      result=held
    fi
    ;;
  close)
    [ -n "$holder" ] || holder="$session"
    closed="$(date +%H:%M)"
    write "$holder" "$closed"
    result="$([ "$holder" = "$session" ] && echo mine || echo held)"
    ;;
  reopen)
    holder="$session" closed=''
    write "$holder" ''
    result=mine
    ;;
esac

echo "day: $result"
[ -z "$holder" ] || echo "session: $holder"
echo "log: $([ -f "$log" ] && echo open || echo missing)"
[ -z "$closed" ] || echo "closed: $closed"
