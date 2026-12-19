#!/usr/bin/env bash
# Make a build the live local stack, park it, or say which build is live. A build is a named set of git worktrees,
# one per repo, recorded in <builds folder>/<name>.md (shape: assets/builds-README.md in this plugin). A monorepo
# (services.json at its root) counts as one repo per unit its branch changes, as CI's tools/ci/affected.py says.
#   switch-build.sh <workspace> <logs> <name> [--dry-run]
#       each repo with a compose container: it stops and <container>-<id> runs from the worktree with the same
#       image, env, mounts and network aliases; the repo with a dev script serves the dev-server port from its
#       worktree; then the manifest's personas are printed
#   switch-build.sh <workspace> <logs> --prepare <name>
#       worktree prep only (.env, vendor, caches, node_modules); nothing in Docker
#   switch-build.sh <workspace> <logs> --park [--dry-run]
#       remove every worktree container, start the compose ones, the dev-server port from the main checkout
#   switch-build.sh <workspace> <logs> --status [--short]
#       which build is live, derived from the machine only
#   switch-build.sh <workspace> <logs>
#       --status plus every manifest and its state
# <workspace> and <logs> may be empty: its environment variable, else the default, applies. Manifests live in
# $ORCHESTRATOR_BUILDS, else <logs>/builds. Knobs: SWITCH_BUILD_PORT (3000), SWITCH_BUILD_LOGIN_PATH (/login),
# SWITCH_BUILD_HEALTH_PATH (/health), SWITCH_BUILD_GATEWAY (a container that resolves the service aliases and
# reaches their health path; empty skips both checks), SWITCH_BUILD_WARM_PATHS ("/ <login path>": the pages a
# started dev server is warmed with, warm-dev-server.sh), <builds folder>/probe.sh <email> (one login verdict line).
# Main checkouts are only read. Only containers mounting a <repo>/.wt-* directory are ever created or removed.
# Migrations and seeders are never run: the manifest's "After switch" bullets are printed for the user's go-ahead.
# Exit 0 live/parked (status and dry-run always), 1 partial, 2 usage or manifest, 3 Docker or jq unavailable.
set -uo pipefail
exec 3>&1

. "$(dirname "$0")/dirs.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORKSPACE="$(resolve_dir "${1-}" "${ORCHESTRATOR_WORKSPACE:-}" "$PWD")"
LOGS="$(resolve_dir "${2-}" "${ORCHESTRATOR_LOGS:-}" "$HOME/.claude/orchestrator-logs")"
shift $(( $# < 2 ? $# : 2 ))
BUILDS="$(resolve_dir "${ORCHESTRATOR_BUILDS:-}" "" "$LOGS/builds")"
PORT="${SWITCH_BUILD_PORT:-3000}"
LOGIN_PATH="${SWITCH_BUILD_LOGIN_PATH:-/login}"
LOGIN_URL="http://localhost:$PORT$LOGIN_PATH"
WARM_PATHS="${SWITCH_BUILD_WARM_PATHS:-/ $LOGIN_PATH}"
HEALTH_PATH="${SWITCH_BUILD_HEALTH_PATH:-/health}"
GATEWAY="${SWITCH_BUILD_GATEWAY:-}"
MODE=switch NAME="" DRY=0 SHORT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --short) SHORT=1 ;;
    --prepare) MODE=prepare; NAME="${2:?--prepare needs a build name}"; shift ;;
    --park) MODE=park ;;
    --status) MODE=status ;;
    -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
    -*) echo "unknown flag: $1" >&2; exit 2 ;;
    *) NAME="$1" ;;
  esac
  shift
done
[ "$MODE" = switch ] && [ -z "$NAME" ] && MODE=list
if [ -n "$NAME" ] && ! printf '%s' "$NAME" | grep -qE '^[A-Za-z0-9._-]+$'; then
  echo "bad build name: $NAME" >&2; exit 2
fi
trap 'echo "interrupted — run switch-build.sh --status; --park restores" >&2' INT TERM

# ---------- helpers ----------
shq() {
  local out="" a
  for a in "$@"; do
    case "$a" in
      ""|*[!A-Za-z0-9_./:=@%+,-]*) out="$out $(printf '%q' "$a")" ;;
      *) out="$out $a" ;;
    esac
  done
  printf '%s' "${out# }"
}
run() { if [ "$DRY" = 1 ]; then echo "would: $(shq "$@")" >&3; return 0; fi; "$@"; }
relpath() {  # a path under the workspace without that prefix; elsewhere with ~ for the home folder
  case "$1" in
    "$WORKSPACE"/*) printf '%s' "${1#"$WORKSPACE"/}" ;;
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *) printf '%s' "$1" ;;
  esac
}
git_at() {
  local b; b="$(git -C "$1" rev-parse --abbrev-ref HEAD 2>/dev/null)"; [ "$b" = HEAD ] && b=detached
  printf '%s (%s)' "$(git -C "$1" rev-parse --short HEAD 2>/dev/null)" "$b"
}
docker_ok() { docker info >/dev/null 2>&1; }
jq_ok() { command -v jq >/dev/null 2>&1; }

# One line per container: name, state, health, compose project, build label, compose file, bind mounts src=dst;...
index_containers() {
  local ids fmt
  ids="$(docker ps -aq 2>/dev/null)"; [ -n "$ids" ] || return 0
  fmt='{{.Name}}{{"\t"}}{{.State.Status}}{{"\t"}}{{if .State.Health}}{{.State.Health.Status}}{{else}}-{{end}}{{"\t"}}'
  fmt="$fmt"'{{index .Config.Labels "com.docker.compose.project"}}{{"\t"}}{{index .Config.Labels "build"}}{{"\t"}}'
  fmt="$fmt"'{{index .Config.Labels "com.docker.compose.project.config_files"}}{{"\t"}}'
  fmt="$fmt"'{{range .Mounts}}{{if eq .Type "bind"}}{{.Source}}={{.Destination}};{{end}}{{end}}'
  docker inspect $ids --format "$fmt" 2>/dev/null | sed 's|^/||'
}
# The container whose bind mount source is the repo's main checkout: "name state health dst"
compose_of() {
  awk -F'\t' -v src="$WORKSPACE/$1" '{
    n = split($7, m, ";")
    for (i = 1; i <= n; i++) {
      if (m[i] == "") continue
      split(m[i], kv, "="); s = kv[1]; sub(/^\/host_mnt/, "", s)
      if (s == src) { print $1, $2, $3, kv[2]; exit }
    } }' <<< "$INDEX"
}
# Only a container labelled build=<a manifest's name> is a build's: a worker's throwaway test container that
# mounts a worktree is never switched, parked or removed.
build_names() { printf ' %s ' "$(manifest_names | tr '\n' ' ')"; }
# Build containers whose bind mount source is a worktree of the repo (a unit: <repo>/.wt-*/<unit path>):
# "name state health src label"
swaps_of() {
  local rest=""; case "$1" in */*) rest="/${1#*/}" ;; esac
  awk -F'\t' -v pre="$WORKSPACE/${1%%/*}/.wt-" -v rest="$rest" -v builds="$(build_names)" '{
    if ($5 == "" || index(builds, " " $5 " ") == 0) next
    n = split($7, m, ";")
    for (i = 1; i <= n; i++) {
      if (m[i] == "") continue
      split(m[i], kv, "="); s = kv[1]; sub(/^\/host_mnt/, "", s)
      if (index(s, pre) != 1) continue
      t = substr(s, length(pre) + 1); j = index(t, "/")
      if ((rest == "" && j == 0) || (rest != "" && j > 0 && substr(t, j) == rest)) { print $1, $2, $3, s, $5; break }
    } }' <<< "$INDEX"
}
# Every build container whose bind mount source is some <repo>/.wt-*, or a unit <repo>/.wt-*/<unit path>, under
# the workspace (a monorepo's packages/ mount is not a unit): "name state health src repo wt label"
all_swaps() {
  awk -F'\t' -v ws="$WORKSPACE/" -v builds="$(build_names)" '{
    if ($5 == "" || index(builds, " " $5 " ") == 0) next
    n = split($7, m, ";")
    for (i = 1; i <= n; i++) {
      if (m[i] == "") continue
      split(m[i], kv, "="); s = kv[1]; sub(/^\/host_mnt/, "", s)
      if (index(s, ws) != 1) continue
      k = split(substr(s, length(ws) + 1), p, "/")
      if (k == 2 && p[2] ~ /^\.wt-/) { print $1, $2, $3, s, p[1], p[2], $5; break }
      if (k > 2 && p[2] ~ /^\.wt-/ && p[3] != "packages") {
        r = p[1]; for (x = 3; x <= k; x++) r = r "/" p[x]
        print $1, $2, $3, s, r, p[2], $5; break
      }
    } }' <<< "$INDEX"
}
compose_alias() {  # an alias the network knows the container by, besides its name and id; else its name
  local a filter
  filter='[.[] | .Aliases // [] | .[]] | map(select(. != $n and (test("^[0-9a-f]{12}$") | not))) | .[0] // empty'
  a="$(docker inspect "$1" --format '{{json .NetworkSettings.Networks}}' 2>/dev/null | jq -r --arg n "$1" "$filter")"
  printf '%s' "${a:-$1}"
}
compose_hint() {  # how to start a compose service by hand: from the stack file other containers carry, if any
  local f; f="$(awk -F'\t' '$6 != "" { print $6; exit }' <<< "$INDEX")"
  if [ -n "$f" ]; then printf 'docker compose -f %s up -d --no-deps <service>' "${f%%,*}"
  else printf "docker compose up -d --no-deps <service> (from the stack's folder)"; fi
}
gateway_resolve() {  # alias → the address the gateway container resolves it to, else empty
  local ip
  ip="$(docker exec "$GATEWAY" getent hosts "$1" 2>/dev/null | awk '{ print $1; exit }')"
  [ -n "$ip" ] || ip="$(docker exec "$GATEWAY" nslookup "$1" 2>/dev/null \
    | awk '/^Name:/ { f = 1 } f && /^Address/ { sub(/.*: */, ""); sub(/[#:][0-9]+$/, ""); print; exit }')"
  printf '%s' "$ip"
}
health_via_gateway() {  # alias → the HTTP code of its health path from inside the gateway, else empty
  docker exec "$GATEWAY" sh -c "curl -s -o /dev/null -m 5 -w '%{http_code}' 'http://$1$HEALTH_PATH'" 2>/dev/null
}
listener() {  # the dev-server port's listener → "pid\tcwd\tppid\tparent args"
  local pid cwd ppid pargs
  pid="$(lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t 2>/dev/null | head -1)"; [ -n "$pid" ] || return 1
  cwd="$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -1)"
  ppid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
  pargs="$(ps -o args= -p "${ppid:-0}" 2>/dev/null)"
  printf '%s\t%s\t%s\t%s\n' "$pid" "$cwd" "$ppid" "$pargs"
}
login_code() { curl -s -o /dev/null -m 5 -w '%{http_code}' "$LOGIN_URL" 2>/dev/null; }
wait_login() {
  local i
  for i in $(seq 1 $(( $1 / 3 ))); do LOGIN_CODE="$(login_code)"; [ "$LOGIN_CODE" = 200 ] && return 0; sleep 3; done
  return 1
}
wait_port_free() {
  local i
  for i in $(seq 1 "$1"); do lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t >/dev/null 2>&1 || return 0; sleep 1; done
  return 1
}

# ---------- manifests ----------
manifest_path() { printf '%s/%s.md' "$BUILDS" "$1"; }
manifest_names() { ls "$BUILDS"/*.md 2>/dev/null | grep -v '/README\.md$' | sed 's|.*/||; s|\.md$||'; }
manifest_block() {
  awk -v tag="$2" '/^```/ { if (inb) exit; inb = ($0 == "```" tag); next } inb && !/^[[:space:]]*(#|$)/' "$1"
}
build_entries() { manifest_block "$1" build | awk 'NF >= 2 { print $1 "\t" $2 }'; }
wt_root() { printf '%s/%s/%s' "$WORKSPACE" "${1%%/*}" "$2"; }  # repo-or-unit .wt-<id> → the worktree root
wt_path() {  # repo-or-unit .wt-<id> → the folder the worktree has for it
  case "$1" in */*) printf '%s/%s' "$(wt_root "$1" "$2")" "${1#*/}" ;; *) wt_root "$1" "$2" ;; esac
}
expand_entries() {  # "repo<TAB>wt" lines; a monorepo repo becomes "repo/<unit path><TAB>wt" per unit it changes
  local repo wt root head base units u
  while IFS=$'\t' read -r repo wt; do
    [ -n "$repo" ] || continue
    root="$WORKSPACE/$repo/$wt"; units=""
    if [ -f "$WORKSPACE/$repo/services.json" ] && [ -f "$root/tools/ci/affected.py" ]; then
      head="$(git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)"
      base="$(git -C "$root" merge-base HEAD "$head" 2>/dev/null)"
      [ -n "$base" ] && units="$(cd "$root" && python3 tools/ci/affected.py --release "$base" HEAD 2>/dev/null \
        | python3 -c 'import json, sys; print("\n".join(u["path"] for u in json.load(sys.stdin)))' 2>/dev/null)"
    fi
    if [ -z "$units" ]; then printf '%s\t%s\n' "$repo" "$wt"; continue; fi
    for u in $units; do printf '%s/%s\t%s\n' "$repo" "$u" "$wt"; done
  done <<< "$1"
}
persona_entries() {
  manifest_block "$1" personas | awk 'BEGIN { FS = "[[:space:]][[:space:]]+|\t"; OFS = "\t" } { $1 = $1; print }'
}
after_switch() { awk '/^## After switch/ { s = 1; next } /^## / { s = 0 } s && (/^- / || /^  /)' "$1"; }
has_dev_script() {
  local pkg="$WORKSPACE/$1/package.json"; [ -f "$pkg" ] || return 1
  if jq_ok; then jq -e '.scripts.dev' "$pkg" >/dev/null 2>&1; else grep -qE '"dev"[[:space:]]*:' "$pkg"; fi
}
repo_kind() {  # container | front | none
  if [ -n "$(compose_of "$1")" ] || [ -n "$(swaps_of "$1")" ]; then echo container
  elif has_dev_script "$1"; then echo front
  else echo none; fi
}

# ---------- status ----------
listener_fields() {
  LPID=""; LCWD=""; LPPID=""; LPARGS=""
  [ -n "$LISTENER" ] && IFS=$'\t' read -r LPID LCWD LPPID LPARGS <<< "$LISTENER"
  return 0
}
repo_live_from() {  # repo wtdir → live | compose | main | off | other
  local path sw comp
  path="$(wt_path "$1" "$2")"
  if [ "$(repo_kind "$1")" = front ]; then
    listener_fields
    [ -n "$LPID" ] || { echo off; return; }
    [ "$LCWD" = "$path" ] && { echo live; return; }
    [ "$LCWD" = "$WORKSPACE/$1" ] && { echo main; return; }
    echo other; return
  fi
  sw="$(swaps_of "$1" | awk -v p="$path" '$4 == p && $2 == "running" { print; exit }')"
  [ -n "$sw" ] && { echo live; return; }
  comp="$(compose_of "$1")"; set -- $comp
  [ "${2:-}" = running ] && { echo compose; return; }
  echo off
}
repo_detail() {
  local repo="$1" sw comp where sname sstate shealth ssrc slabel cname cstate chealth dst h
  if [ "$(repo_kind "$repo")" = front ]; then
    listener_fields
    [ -n "$LPID" ] || { echo "- $repo · :$PORT not listening"; return; }
    case "$LCWD" in
      "$WORKSPACE/$repo") where="main checkout" ;;
      "$WORKSPACE/$repo"/*) where="${LCWD#"$WORKSPACE/$repo"/}" ;;
      "$WORKSPACE/${repo%%/*}"/.wt-*) where="${LCWD#"$WORKSPACE/${repo%%/*}"/}" ;;
      *) echo "- $repo · :$PORT held by pid $LPID from ${LCWD:-?} (outside the workspace)"; return ;;
    esac
    echo "- $repo · dev server $LPID on :$PORT · $where @ $(git_at "$LCWD") · $LOGIN_PATH $(login_code)"; return
  fi
  sw="$(swaps_of "$repo" | awk '$2 == "running" { print; exit }')"
  if [ -n "$sw" ]; then
    read -r sname sstate shealth ssrc slabel <<< "$sw"; h="${shealth#-}"
    echo "- $repo · $sname · ${ssrc#"$WORKSPACE/${repo%%/*}"/} @ $(git_at "$ssrc") · ${h:-$sstate}" \
      "· build ${slabel:-(no label)}"; return
  fi
  comp="$(compose_of "$repo")"
  if [ -n "$comp" ]; then
    read -r cname cstate chealth dst <<< "$comp"; h="${chealth#-}"
    echo "- $repo · $cname (compose) · main checkout @ $(git_at "$WORKSPACE/$repo") · $cstate${h:+ $h}"; return
  fi
  echo "- $repo · nothing running"
}
compute_status() {
  INDEX="$(index_containers)"; LISTENER="$(listener || true)"
  local live="" partial="" conflict="" unlisted="" repos="" listed="" name m entries repo wt total n notes missing
  local state sname sstate shealth ssrc srepo swt slabel comp part fe first=""
  MANIFEST_STATES=""
  for name in $(manifest_names); do
    m="$(manifest_path "$name")"; entries="$(expand_entries "$(build_entries "$m")")"; total=0; n=0; notes=""
    missing=""
    while IFS=$'\t' read -r repo wt; do
      [ -n "$repo" ] || continue
      case "$repo" in */*) [ "$(repo_kind "$repo")" = none ] && continue ;; esac
      total=$((total + 1)); listed="$listed$repo/$wt"$'\n'; repos="$repos$repo"$'\n'
      [ -d "$(wt_path "$repo" "$wt")" ] || missing="$missing${missing:+, }$repo/$wt"
      case "$(repo_live_from "$repo" "$wt")" in
        live) n=$((n + 1)) ;;
        compose) notes="$notes${notes:+, }$repo on compose" ;;
        main) notes="$notes${notes:+, }$repo from the main checkout" ;;
        off) notes="$notes${notes:+, }$repo not running" ;;
        other) notes="$notes${notes:+, }$repo on :$PORT from outside the workspace" ;;
      esac
    done <<< "$entries"
    if [ "$total" = 0 ]; then state="empty build block"
    elif [ "$n" = "$total" ]; then state=live; live="$live${live:+ · }$name live"
    elif [ "$n" -gt 0 ]; then state="partial $n/$total"; partial="$partial${partial:+ · }$name partial — $notes"
    elif [ -n "$missing" ]; then state="not ready (worktree missing: $missing)"
    else state=parked; fi
    MANIFEST_STATES="$MANIFEST_STATES$name"$'\t'"$state"$'\t'"$total"$'\t'"$(relpath "$m")"$'\n'
  done
  while read -r sname sstate shealth ssrc srepo swt slabel; do
    [ -n "$sname" ] && [ "$sstate" = running ] || continue
    repos="$repos$srepo"$'\n'
    printf '%s' "$listed" | grep -qxF "$srepo/$swt" \
      || unlisted="$unlisted${unlisted:+ · }unlisted — $sname mounts $srepo/$swt"
    comp="$(compose_of "$srepo")"; set -- $comp
    [ "${2:-}" = running ] && conflict="$conflict${conflict:+ · }CONFLICT $srepo: $1 (compose) and $sname both running"
  done <<< "$(all_swaps)"
  for part in "$live" "$partial" "$unlisted" "$conflict"; do [ -n "$part" ] && first="$first${first:+ · }$part"; done
  if [ -z "$first" ]; then
    listener_fields
    if [ -z "$LPID" ]; then fe=":$PORT not listening"
    else case "$LCWD" in
      "$WORKSPACE"/*/.wt-*) fe=":$PORT from $(relpath "$LCWD")" ;;
      "$WORKSPACE"/*) fe=":$PORT from the main checkout" ;;
      *) fe=":$PORT from ${LCWD:-?} outside the workspace" ;;
    esac; fi
    first="none (compose stack, $fe)"
  fi
  STATUS_FIRST="build: $first"
  STATUS_LINES=""
  for repo in $(printf '%s' "$repos" | sort -u); do STATUS_LINES="$STATUS_LINES$(repo_detail "$repo")"$'\n'; done
}
print_status() { compute_status; echo "$STATUS_FIRST"; [ "$SHORT" = 1 ] || printf '%s' "$STATUS_LINES"; }
print_list() {
  print_status; echo
  if [ ! -d "$BUILDS" ]; then echo "manifests: none ($(relpath "$BUILDS") missing)"; return; fi
  echo "manifests: $(printf '%s' "$MANIFEST_STATES" | grep -c .) in $(relpath "$BUILDS")"
  printf '%s' "$MANIFEST_STATES" | awk -F'\t' '{ printf "- %s · %s · %s repos · %s\n", $1, $2, $3, $4 }'
}

# ---------- prepare ----------
clone_dir() {  # src dst: an APFS clone when cp supports -c and the volume allows it, else a plain copy
  if [ "$DRY" = 1 ]; then echo "would: cp -Rc $(shq "$1" "$2")" >&3; return 0; fi
  cp -Rc "$1" "$2" 2>/dev/null && return 0
  rm -rf "$2" && cp -R "$1" "$2"
}
vendor_matches() {
  command -v composer >/dev/null 2>&1 || return 0
  (cd "$1" && composer install --dry-run --no-interaction --ignore-platform-reqs 2>&1 \
    | grep -q 'Nothing to install, update or remove')
}
composer_install() {  # worktree → 0 installed, 1 skipped (SKIP set)
  local wt="$1" by_hand auth
  by_hand="vendor must be installed by hand: composer install -d $(relpath "$wt")"
  command -v composer >/dev/null 2>&1 || { SKIP="$by_hand (no composer on the host)"; return 1; }
  command -v gh >/dev/null 2>&1 || { SKIP="$by_hand (no gh for a GitHub token)"; return 1; }
  auth="$(gh auth token 2>/dev/null)" \
    || { SKIP="vendor needs a host composer install and gh has no token (gh auth login)"; return 1; }
  auth="$(printf '{"github-oauth":{"github.com":"%s"}}' "$auth")"
  echo "installing vendor for $(relpath "$wt") (~2 min)…" >&2
  if [ "$DRY" = 1 ]; then
    echo "would: composer install --no-interaction --prefer-dist --ignore-platform-reqs -d $wt" \
      "(COMPOSER_AUTH from gh)" >&3
    return 0
  fi
  COMPOSER_AUTH="$auth" composer install --no-interaction --prefer-dist --ignore-platform-reqs --no-progress \
    -d "$wt" >/dev/null 2>&1 || { SKIP="composer install failed in $(relpath "$wt")"; return 1; }
  NOTES+=("vendor installed on the host")
}
prepare_env() {  # repo worktree: a missing .env is copied from the main checkout, its missing keys listed
  local wt="$2" main="$WORKSPACE/$1" missing
  [ ! -f "$wt/.env" ] && [ -f "$main/.env" ] || return 0
  run cp -p "$main/.env" "$wt/.env" && NOTES+=(".env copied from the main checkout")
  [ -f "$wt/.env.example" ] || return 0
  missing="$(comm -23 <(grep -oE '^[A-Z_0-9]+=' "$wt/.env.example" | sort -u) \
    <(grep -oE '^[A-Z_0-9]+=' "$main/.env" | sort -u) | tr -d '=' | tr '\n' ' ' | sed 's/ $//')"
  [ -n "$missing" ] && NOTES+=(".env.example keys the copied .env lacks: $missing")
  return 0
}
prepare_repo() {  # repo worktree → 0 ready, 1 skipped (SKIP set); NOTES appended
  local repo="$1" wt="$2" main="$WORKSPACE/$1" f
  prepare_env "$repo" "$wt"
  [ -f "$wt/composer.json" ] || return 0
  if [ -L "$wt/vendor" ]; then
    run rm "$wt/vendor"; NOTES+=("symlinked vendor removed (it would run the main checkout's code)")
  fi
  if [ ! -d "$wt/vendor" ]; then
    if cmp -s "$wt/composer.lock" "$main/composer.lock" && [ -d "$main/vendor" ]; then
      clone_dir "$main/vendor" "$wt/vendor" && NOTES+=("vendor cloned from the main checkout (same lock)")
    else
      composer_install "$wt" || return 1
    fi
  fi
  if [ -d "$wt/vendor" ] && ! vendor_matches "$wt"; then composer_install "$wt" || return 1; fi
  for f in "$wt"/bootstrap/cache/*.php; do
    [ -f "$f" ] || continue
    run rm -f "$f"; NOTES+=("bootstrap/cache/$(basename "$f") removed")
  done
  return 0
}
prepare_frontend() {  # repo worktree → 0 ready, 1 skipped
  local wt="$2" main="$WORKSPACE/$1" same=0
  prepare_env "$1" "$wt"
  cmp -s "$wt/package-lock.json" "$main/package-lock.json" && same=1
  if [ -L "$wt/node_modules" ]; then
    if [ "$same" = 1 ]; then NOTES+=("node_modules is a symlink to the main checkout's (same lock, kept)")
    else
      run rm "$wt/node_modules"; clone_dir "$main/node_modules" "$wt/node_modules"
      NOTES+=("node_modules symlink replaced by a copy (locks differ)")
    fi
  elif [ ! -d "$wt/node_modules" ]; then
    [ -d "$main/node_modules" ] || { SKIP="no node_modules in the main checkout to clone"; return 1; }
    clone_dir "$main/node_modules" "$wt/node_modules" && NOTES+=("node_modules cloned from the main checkout")
  fi
  if [ ! -L "$wt/node_modules" ] && [ -d "$wt/node_modules" ] \
    && { [ "$same" = 0 ] || [ "$wt/package-lock.json" -nt "$wt/node_modules/.package-lock.json" ]; }; then
    echo "npm install in $(relpath "$wt")…" >&2
    run bash -c "cd '$wt' && npm install --no-audit --no-fund --no-progress >/dev/null 2>&1" \
      || { SKIP="npm install failed in $(relpath "$wt")"; return 1; }
    NOTES+=("npm install run (lock differs from the main checkout's)")
  fi
  return 0
}

# ---------- containers ----------
build_run_cmd() {  # compose-name new-name repo worktree build-name → RUN_CMD
  local cname="$1" new="$2" repo="$3" wt="$4" bname="$5" main="$WORKSPACE/$3" spec image imgenv ep net aliases a b
  local mono="" wtroot=""
  case "$repo" in */*) mono="$WORKSPACE/${repo%%/*}"; wtroot="${wt%/"${repo#*/}"}" ;; esac
  spec="$(docker inspect "$cname" 2>/dev/null)" || return 1
  image="$(jq -r '.[0].Config.Image' <<< "$spec")"
  imgenv="$(docker inspect "$image" --format '{{json .Config.Env}}' 2>/dev/null)"; [ -n "$imgenv" ] || imgenv='[]'
  RUN_CMD=(docker run -d --name "$new" --label "build=$bname" --label "switch-build.repo=$repo"
    --label "switch-build.compose=$cname" --label "switch-build.worktree=$wt"
    --label "com.docker.compose.project=switch-build" --restart unless-stopped)
  while IFS=$'\t' read -r net aliases; do
    [ -n "$net" ] || continue
    RUN_CMD+=(--network "$net")
    for a in $aliases; do printf '%s' "$a" | grep -qE '^[0-9a-f]{12}$' || RUN_CMD+=(--network-alias "$a"); done
  done < <(jq -r '.[0].NetworkSettings.Networks | to_entries[] | "\(.key)\t\((.value.Aliases // []) | join(" "))"' \
    <<< "$spec")
  while IFS= read -r a; do [ -n "$a" ] && RUN_CMD+=(-p "$a"); done < <(jq -r '.[0].HostConfig.PortBindings // {}
    | to_entries[]
    | "\((.value[0].HostIp // "") | if . == "" or . == "0.0.0.0" then "" else . + ":" end)\(.value[0].HostPort):\(.key
    | split("/")[0])"' <<< "$spec")
  [ "$(jq -r '.[0].Config.Tty' <<< "$spec")" = true ] && RUN_CMD+=(-t)
  a="$(jq -r '.[0].Config.WorkingDir // empty' <<< "$spec")"; [ -n "$a" ] && RUN_CMD+=(-w "$a")
  while IFS= read -r a; do
    case "$a" in ""|PATH=*) continue ;; esac
    RUN_CMD+=(-e "$a")
  done < <(jq -r --argjson img "$imgenv" '(.[0].Config.Env // []) - $img | .[]' <<< "$spec")
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    b="${b#/host_mnt}"
    case "$b" in "$main:"*) b="$wt:${b#"$main:"}" ;; esac
    if [ -n "$mono" ]; then  # a unit runs its worktree's shared packages, not the main checkout's
      case "$b" in "$mono/packages:"*|"$mono/packages/"*) b="$wtroot/${b#"$mono/"}" ;; esac
    fi
    RUN_CMD+=(-v "$b")
  done < <(jq -r '.[0].HostConfig.Binds // [] | .[]' <<< "$spec")
  ep="$(jq -r '(.[0].Config.Entrypoint // []) | .[0] // empty' <<< "$spec")"
  [ -n "$ep" ] && RUN_CMD+=(--entrypoint "$ep")
  RUN_CMD+=("$image")
  while IFS= read -r a; do RUN_CMD+=("$a"); done \
    < <(jq -r '((.[0].Config.Entrypoint // [])[1:]) + (.[0].Config.Cmd // []) | .[]' <<< "$spec")
  return 0
}
verify_container() {  # name alias baseline-health code-dst → VERDICT, 0 ok / 1 failed
  local name="$1" alias="$2" base="$3" dst="$4" i st="" app="" ip rip dns hc hnote
  for i in $(seq 1 20); do
    st="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$name" \
      2>/dev/null)"
    case "$st" in healthy|running) break ;; esac
    sleep 3
  done
  case "$st" in
    healthy|running) ;;
    *) VERDICT="failed: $name is '$st' after 60 s — docker logs $name; --park restores"; return 1 ;;
  esac
  if [ -n "$dst" ] && docker exec "$name" test -f "$dst/artisan" 2>/dev/null; then
    docker exec "$name" composer dump-autoload --no-interaction --quiet >/dev/null 2>&1
    docker exec "$name" php artisan --version >/dev/null 2>&1 \
      || { VERDICT="failed: php artisan --version fails in $name — docker logs $name; --park restores"; return 1; }
    app=", artisan ok"
  fi
  if [ -z "$GATEWAY" ]; then
    VERDICT="$st in $((i * 3)) s$app, gateway checks skipped (SWITCH_BUILD_GATEWAY unset)"; return 0
  fi
  ip="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$name" 2>/dev/null)"
  rip="$(gateway_resolve "$alias")"
  if [ "$rip" = "$ip" ]; then dns="gateway → $alias ok"
  else dns="gateway resolves $alias to ${rip:-nothing}, container is $ip"; fi
  hc="$(health_via_gateway "$alias")"; hnote="$HEALTH_PATH ${hc:-no answer}"
  [ -n "$base" ] && [ "$hc" != "$base" ] && hnote="$hnote (compose gave $base)"
  VERDICT="$st in $((i * 3)) s$app, $hnote, $dns"
}

# ---------- frontend ----------
stop_listener() {  # pid ppid parent-args
  run kill "$1"; case "$3" in *npm*) run kill "$2" ;; esac
  [ "$DRY" = 1 ] && return 0
  wait_port_free 10 && return 0
  kill -9 "$1" 2>/dev/null; wait_port_free 5 && return 0
  ROW="failed: :$PORT still held by pid $1"; return 1
}
start_frontend() {  # dir log-name → ROW
  local dir="$1" log="$LOGS/dev-server-$2.log" pid t
  if [ "$DRY" = 1 ]; then
    echo "would: cd $dir && nohup npm run dev >>$log 2>&1 &" >&3
    ROW="would start the dev server from $(relpath "$dir")"; return 0
  fi
  mkdir -p "$LOGS"; printf '=== %s start from %s\n' "$(date '+%F %H:%M')" "$dir" >> "$log"
  ( cd "$dir" && nohup npm run dev >>"$log" 2>&1 </dev/null & )
  t=$SECONDS
  if wait_login 90; then
    pid="$(lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t 2>/dev/null | head -1)"
    ROW="dev server pid $pid on :$PORT, $LOGIN_PATH 200 after $((SECONDS - t)) s · log $(relpath "$log")"
    ROW="$ROW · $(bash "$HERE/warm-dev-server.sh" "http://localhost:$PORT" $WARM_PATHS)"; return 0
  fi
  ROW="starting: $LOGIN_PATH not 200 after 90 s — tail -20 $log (server left running)"; return 1
}
switch_frontend() {  # repo worktree → ROW, 0/1
  local wt="$2" replaced=""
  listener_fields
  if [ -n "$LPID" ]; then
    if [ "$LCWD" = "$wt" ]; then
      if wait_login 30; then ROW="already live: dev server $LPID on :$PORT, $LOGIN_PATH 200"; return 0; fi
      ROW="already live but $LOGIN_PATH $LOGIN_CODE — tail -20 $LOGS/dev-server-$NAME.log"; return 1
    fi
    case "$LCWD" in
      "$WORKSPACE"/*)
        stop_listener "$LPID" "$LPPID" "$LPARGS" || return 1
        replaced=" · replaced pid $LPID ($(relpath "$LCWD"))" ;;
      *) ROW="blocked: :$PORT held by pid $LPID (cwd ${LCWD:-?}) outside the workspace — not touched"; return 1 ;;
    esac
  fi
  start_frontend "$wt" "$NAME" || return 1
  ROW="$ROW$replaced"; return 0
}

# ---------- reports ----------
persona_verdict() {  # email → the last line of <builds folder>/probe.sh <email>, else unchecked
  local probe="$BUILDS/probe.sh" v=""
  [ -x "$probe" ] && v="$("$probe" "$1" 2>/dev/null | tail -1)"
  printf '%s' "${v:-unchecked}"
}
print_personas() {
  local manifest="$1" role email pw note
  echo; echo "## Log in"
  while IFS=$'\t' read -r role email pw note; do
    [ -n "$email" ] || continue
    echo; echo "**$role** · ${note:-} · login: $(persona_verdict "$email")"
    echo; echo '```'; echo "$LOGIN_URL"; echo '```'
    echo '```'; echo "$email"; echo '```'
    echo '```'; if [ "$pw" = "-" ] || [ -z "$pw" ]; then echo "${note:-no password}"; else echo "$pw"; fi; echo '```'
  done <<< "$(persona_entries "$manifest")"
}
print_rows_table() {
  local i at
  echo; echo "| Repo | Live from | How |"; echo "|---|---|---|"
  for i in "${!REPOS[@]}"; do
    at=""; [ -e "${ROOTS[$i]}/.git" ] && at=" @ $(git_at "${ROOTS[$i]}")"
    echo "| ${REPOS[$i]} | ${WTS[$i]#"$WORKSPACE/${REPOS[$i]%%/*}"/}$at | ${ROWS[$i]:-ready} |"
  done
  if [ "${#NOTE_LINES[@]}" -gt 0 ]; then echo; echo "Notes:"; printf '%s\n' ${NOTE_LINES[@]+"${NOTE_LINES[@]}"}; fi
}
print_switch_report() {
  local manifest="$1" start="$2" i cl="" bullets history
  print_rows_table
  echo; echo "## Needs your go-ahead (not run)"
  for i in "${!REPOS[@]}"; do [ -n "${NEWS[$i]}" ] && cl="$cl${cl:+ · }${COMPS[$i]} → ${NEWS[$i]}"; done
  [ -n "$cl" ] && echo "containers: $cl"
  bullets="$(after_switch "$manifest" | awk '/^- / { keep = ($0 !~ /^- ran /) } keep')"
  if [ -n "$bullets" ]; then printf '%s\n' "$bullets"; else echo "- nothing listed in the manifest"; fi
  history="$(after_switch "$manifest" | awk '/^- / { keep = ($0 ~ /^- ran /) } keep')"
  [ -n "$history" ] && { echo; echo "Already ran (shared database):"; printf '%s\n' "$history"; }
  print_personas "$manifest"
  echo; compute_status; echo "$STATUS_FIRST · $((SECONDS - start)) s"
}

# ---------- switch ----------
switch_build() {
  local manifest entries start=$SECONDS fail=0 front_count=0 i repo wt kind n comp cname cstate chealth dst new
  local sw_found sname sstate shealth ssrc slabel make stops=()
  manifest="$(manifest_path "$NAME")"
  if [ ! -f "$manifest" ]; then
    echo "no manifest for '$NAME' at $manifest · builds: $(manifest_names | tr '\n' ' ')" >&2; exit 2
  fi
  entries="$(build_entries "$manifest")"
  [ -n "$entries" ] || { echo "manifest $manifest has no build block" >&2; exit 2; }
  if printf '%s\n' "$entries" | grep -q 'TODO'; then
    echo "manifest $manifest: TODO inside the build block" >&2; exit 2
  fi
  docker_ok || { echo "Docker is not running" >&2; exit 3; }
  jq_ok || { echo "jq is needed to switch (brew install jq / apt install jq)" >&2; exit 3; }
  INDEX="$(index_containers)"; LISTENER="$(listener || true)"
  entries="$(expand_entries "$entries")"
  if [ "$MODE" = prepare ]; then echo "# Prepare $NAME · $(date +%H:%M)"
  else echo "# Build $NAME · $(date +%H:%M)"; fi
  [ "$DRY" = 1 ] && echo "(dry run: nothing changed; each mutation is printed as would:)"
  REPOS=(); WTS=(); ROOTS=(); KINDS=(); ROWS=(); NEWS=(); ALIASES=(); BASES=(); COMPS=(); DSTS=(); LIVES=()
  NOTE_LINES=()
  while IFS=$'\t' read -r repo wt; do
    [ -n "$repo" ] || continue
    case "$wt" in
      .wt-*) ;;
      *) echo "manifest $manifest: worktree '$wt' for $repo must start with .wt-" >&2; exit 2 ;;
    esac
    kind="$(repo_kind "$repo")"; [ "$kind" = front ] && front_count=$((front_count + 1))
    REPOS+=("$repo"); WTS+=("$(wt_path "$repo" "$wt")"); ROOTS+=("$(wt_root "$repo" "$wt")"); KINDS+=("$kind")
    ROWS+=(""); NEWS+=(""); ALIASES+=("")
    BASES+=(""); COMPS+=(""); DSTS+=("")
    LIVES+=("$([ "$kind" = container ] && [ "$(repo_live_from "$repo" "$wt")" = live ] && echo 1 || echo 0)")
  done <<< "$entries"
  [ "$front_count" -le 1 ] || { echo "manifest $manifest: more than one dev-server repo" >&2; exit 2; }
  # A. prepare every worktree on the host; nothing in Docker changes
  for i in "${!REPOS[@]}"; do
    repo="${REPOS[$i]}"; wt="${WTS[$i]}"; NOTES=(); SKIP=""
    if [ ! -e "${ROOTS[$i]}/.git" ]; then
      make="bash $HERE/worktree.sh $WORKSPACE/${repo%%/*} ${ROOTS[$i]##*/.wt-} <base> <branch>"
      ROWS[$i]="skipped: worktree $(relpath "${ROOTS[$i]}") missing — $make"; fail=1; continue
    fi
    case "${KINDS[$i]}" in
      container) [ "${LIVES[$i]}" = 1 ] || prepare_repo "$repo" "$wt" || { ROWS[$i]="skipped: $SKIP"; fail=1; } ;;
      front) prepare_frontend "$repo" "$wt" || { ROWS[$i]="skipped: $SKIP"; fail=1; } ;;
      *) case "$repo" in
           */*) ROWS[$i]="not swapped: no local container runs this unit" ;;
           *) ROWS[$i]="unsupported: no compose container mounts $repo and it has no dev script"; fail=1 ;;
         esac ;;
    esac
    for n in ${NOTES[@]+"${NOTES[@]}"}; do NOTE_LINES+=("- $repo: $n"); done
  done
  if [ "$MODE" = prepare ]; then print_rows_table; exit $fail; fi
  # B. stop the compose containers, run the worktree containers
  for i in "${!REPOS[@]}"; do
    [ -z "${ROWS[$i]}" ] && [ "${KINDS[$i]}" = container ] || continue
    repo="${REPOS[$i]}"; wt="${WTS[$i]}"
    comp="$(compose_of "$repo")"; cname=""; read -r cname cstate chealth dst <<< "$comp"
    if [ -z "$cname" ]; then
      ROWS[$i]="skipped: no compose container mounts $repo — $(compose_hint)"; fail=1; continue
    fi
    COMPS[$i]="$cname"; DSTS[$i]="$dst"; ALIASES[$i]="$(compose_alias "$cname")"
    new="$cname-${ROOTS[$i]##*/.wt-}"; NEWS[$i]="$new"; sw_found=0
    while read -r sname sstate shealth ssrc slabel; do
      [ -n "$sname" ] || continue
      if [ "$ssrc" = "$wt" ] && [ "$sname" = "$new" ]; then
        sw_found=1
        if [ "$sstate" = running ]; then ROWS[$i]="already live"
        else run docker start "$sname" >/dev/null && ROWS[$i]="restarted (was $sstate)"; fi
      else
        run docker rm -f "$sname" >/dev/null; NOTE_LINES+=("- $repo: $sname removed (mounted $(relpath "$ssrc"))")
      fi
    done <<< "$(swaps_of "$repo")"
    [ "$sw_found" = 1 ] && continue
    if [ "$cstate" = running ]; then
      [ -n "$GATEWAY" ] && BASES[$i]="$(health_via_gateway "${ALIASES[$i]}")"
      stops+=("$cname")
    fi
  done
  [ "${#stops[@]}" -gt 0 ] && run docker stop "${stops[@]}" >/dev/null
  for i in "${!REPOS[@]}"; do
    [ -z "${ROWS[$i]}" ] && [ "${KINDS[$i]}" = container ] || continue
    build_run_cmd "${COMPS[$i]}" "${NEWS[$i]}" "${REPOS[$i]}" "${WTS[$i]}" "$NAME" \
      || { ROWS[$i]="failed: could not inspect ${COMPS[$i]}"; fail=1; continue; }
    if ! run "${RUN_CMD[@]}" >/dev/null; then
      run docker start "${COMPS[$i]}" >/dev/null
      ROWS[$i]="failed: docker run ${NEWS[$i]} (compose ${COMPS[$i]} restarted)"; fail=1; continue
    fi
    ROWS[$i]="switched"
  done
  # C. verify each worktree container
  for i in "${!REPOS[@]}"; do
    [ "${KINDS[$i]}" = container ] || continue
    case "${ROWS[$i]}" in switched|"already live"|restarted*) ;; *) continue ;; esac
    if [ "$DRY" = 1 ]; then
      [ "${ROWS[$i]}" = "already live" ] || ROWS[$i]="would run ${NEWS[$i]} from $(relpath "${WTS[$i]}")"
      continue
    fi
    if verify_container "${NEWS[$i]}" "${ALIASES[$i]}" "${BASES[$i]}" "${DSTS[$i]}"; then
      ROWS[$i]="${ROWS[$i]}: $VERDICT"
    else ROWS[$i]="$VERDICT"; fail=1; fi
  done
  # D. the dev server, last: it is the only step that stops something the user may be using
  for i in "${!REPOS[@]}"; do
    [ "${KINDS[$i]}" = front ] && [ -z "${ROWS[$i]}" ] || continue
    switch_frontend "${REPOS[$i]}" "${WTS[$i]}" || fail=1
    ROWS[$i]="$ROW"
  done
  print_switch_report "$manifest" "$start"
  exit $fail
}

# ---------- park ----------
park() {
  local fail=0 start=$SECONDS any=0 sname sstate shealth ssrc srepo swt slabel comp cname cstate chealth dst main rest
  docker_ok || { echo "Docker is not running" >&2; exit 3; }
  jq_ok || { echo "jq is needed to park (brew install jq / apt install jq)" >&2; exit 3; }
  INDEX="$(index_containers)"; LISTENER="$(listener || true)"
  echo "# Park · $(date +%H:%M)"
  [ "$DRY" = 1 ] && echo "(dry run: nothing changed; each mutation is printed as would:)"
  echo; echo "| Repo | Was | Now |"; echo "|---|---|---|"
  while read -r sname sstate shealth ssrc srepo swt slabel; do
    [ -n "$sname" ] || continue; any=1
    comp="$(compose_of "$srepo")"; cname=""; read -r cname cstate chealth dst <<< "$comp"
    run docker rm -f "$sname" >/dev/null
    if [ -z "$cname" ]; then
      echo "| $srepo | $sname ($swt, $sstate) | removed; no compose container to start — $(compose_hint) |"
      fail=1; continue
    fi
    if [ "$DRY" = 1 ]; then
      run docker start "$cname" >/dev/null; echo "| $srepo | $sname ($swt, $sstate) | would start $cname (compose) |"
      continue
    fi
    docker start "$cname" >/dev/null 2>&1
    verify_container "$cname" "$(compose_alias "$cname")" "" "$dst" || fail=1
    echo "| $srepo | $sname ($swt, $sstate) | $cname (compose): $VERDICT |"
  done <<< "$(all_swaps)"
  listener_fields
  if [ -z "$LPID" ]; then echo "| :$PORT | not listening | not started — cd <dev-server repo> && npm run dev |"
  else
    case "$LCWD" in
      "$WORKSPACE"/*/.wt-*)
        main="${LCWD%%/.wt-*}"; rest="${LCWD#"$main"/.wt-}"; any=1
        case "$rest" in */*) main="$main/${rest#*/}" ;; esac
        if stop_listener "$LPID" "$LPPID" "$LPARGS" && start_frontend "$main" main; then :; else fail=1; fi
        echo "| $(relpath "$main") | dev server $LPID from $(relpath "$LCWD") | $ROW |" ;;
      "$WORKSPACE"/*) echo "| $(relpath "$LCWD") | dev server $LPID from the main checkout | unchanged |" ;;
      *) echo "| :$PORT | pid $LPID from ${LCWD:-?} outside the workspace | not touched |"; fail=1 ;;
    esac
  fi
  [ "$any" = 1 ] || echo "| — | no worktree container running | nothing to park |"
  echo; compute_status; echo "$STATUS_FIRST · $((SECONDS - start)) s"
  echo "Parking does not roll the local database back: a build's migrations and seeders stay applied."
  exit $fail
}

case "$MODE" in
  status) if docker_ok; then print_status; else echo "build: unknown (Docker not running)"; fi; exit 0 ;;
  list) if docker_ok; then print_list; else echo "build: unknown (Docker not running)"; fi; exit 0 ;;
  park) park ;;
  prepare|switch) switch_build ;;
esac
