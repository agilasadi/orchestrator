# Sourced by the scripts a coordinator writes through; the sourcing script defines die and has $log. The band
# runs each coordinator with ORCHESTRATOR_LANE set to its lane: a goal's name, general or day. A goal's lane writes
# that goal and its topic only; general also starts new ones; day, or no lane at all (a shell), writes anything.

lane_key() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

lane_now() { lane_key "${ORCHESTRATOR_LANE:-}"; }

in_lane() { [ -n "$(lane_now)" ] && [ "$(lane_now)" != day ]; }

own_lane_only() {  # <goal or topic name>
  in_lane || return 0
  [ "$(lane_key "$1")" != "$(lane_key "$ORCHESTRATOR_LANE")" ] || return 0
  die "\"$1\" is the $1 lane's, not yours ($ORCHESTRATOR_LANE): send it there with" \
    "bash $(dirname "$0")/lanes.sh $log send \"$1\" '<what it should do>'"
}

general_only() {  # <what is refused>
  in_lane || return 0
  [ "$(lane_now)" != general ] || return 0
  die "$1 runs in the general lane: bash $(dirname "$0")/lanes.sh $log send general '<the user's words>'"
}

day_only() {  # <what is refused>
  in_lane || return 0
  die "$1 runs in the day lane only (/coordinator:start, :end, :handoff, :switch)"
}

no_lane() {  # <what is refused>
  [ -z "${ORCHESTRATOR_LANE:-}" ] || die "$1"
}

not_a_lane_name() {  # <goal or topic title>: general and day name lanes, so no goal may take them
  case "$(lane_key "$1")" in
    general | day) die "\"$1\" is a lane's name (general, day): give the work another name" ;;
  esac
}
