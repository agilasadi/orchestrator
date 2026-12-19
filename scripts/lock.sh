# Sourced by the scripts that write the logs folder's shared files: one lock for all of them, so coordinators
# running side by side never write over each other. A script holds it until it exits; a script it runs while
# holding it (goals.sh runs topics.sh) inherits it instead of waiting on itself.
#   take_write_lock <logs folder>         waits up to LOCK_WAIT_SECONDS, then fails naming the holder
LOCK_WAIT_SECONDS=30
# A lock is taken over when its holder's process is gone; this age only covers a holder that never wrote its pid.
LOCK_ABANDONED_SECONDS=600

lock_age() {  # <lock dir>: seconds since it was taken, 0 when it is gone
  local taken
  taken="$(stat -f %m "$1" 2>/dev/null || stat -c %Y "$1" 2>/dev/null)" || { echo 0; return; }
  echo $(($(date +%s) - taken))
}

is_abandoned() {  # <lock dir> <its pid, or empty>
  if [ -n "$2" ]; then ! ps -p "$2" > /dev/null 2>&1; else [ "$(lock_age "$1")" -gt "$LOCK_ABANDONED_SECONDS" ]; fi
}

# Moved aside first, so of two waiters only one takes it over; one that moved a live holder's lock puts it back.
take_over() {  # <lock dir> <the pid judged gone>
  local aside="$1.gone.$$"
  mv "$1" "$aside" 2> /dev/null || return 0
  if [ "$(cat "$aside/pid" 2> /dev/null)" = "$2" ]; then rm -rf "$aside"; else mv "$aside" "$1" 2> /dev/null; fi
}

release_write_lock() {
  [ "$(cat "$ORCHESTRATOR_WRITE_LOCK/pid" 2> /dev/null)" != "$$" ] || rm -rf "$ORCHESTRATOR_WRITE_LOCK"
}

take_write_lock() {
  [ -z "${ORCHESTRATOR_WRITE_LOCK:-}" ] && [ -d "$1" ] || return 0
  local dir="$1/.lanes/.write.lock" holder tries=0
  mkdir -p "$1/.lanes"
  until mkdir "$dir" 2> /dev/null; do
    holder="$(cat "$dir/pid" 2> /dev/null)"
    if is_abandoned "$dir" "$holder"; then
      take_over "$dir" "$holder"
      continue
    fi
    tries=$((tries + 1))
    [ "$tries" -le $((LOCK_WAIT_SECONDS * 20)) ] \
      || { echo "lock: $dir is held by process ${holder:-unknown}: nothing was written" >&2; exit 1; }
    sleep 0.05
  done
  echo $$ > "$dir/pid"
  export ORCHESTRATOR_WRITE_LOCK="$dir"
  trap release_write_lock EXIT
}
