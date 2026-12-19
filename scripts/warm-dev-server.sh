#!/usr/bin/env bash
# Warms a dev server that just started: requests each page once, then every module those pages import, statically
# or by dynamic import(), on the same origin, so a bundler's first-visit work (compiling, pre-bundling the
# dependencies it finds, the full-page reload that follows) is over before anyone clicks. GET requests only.
#   warm-dev-server.sh <base url> <path>...    prints one line: warmed <n> pages and <m> modules in <s> s
# Bounded by WARM_MAX_MODULES (2000) and WARM_SECONDS (60); WARM_PARALLEL (8) requests at a time. Exits 0.
set -uo pipefail
export LC_ALL=C

base="${1:?usage: warm-dev-server.sh <base url> <path>...}"
base="${base%/}"
shift
max_modules="${WARM_MAX_MODULES:-2000}"
seconds="${WARM_SECONDS:-60}"
parallel="${WARM_PARALLEL:-8}"
MODULE='^/(_nuxt/|@|src/|node_modules/)|\.(m?[jt]sx?|vue|svelte|css)(\?|$)'

work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
started=$SECONDS

# fetch <list file>: requests every path in it, each body saved as <work>/body/<line number>
fetch() {
  rm -rf "$work/body" && mkdir "$work/body"
  awk '{ print $0; print NR }' "$1" | tr '\n' '\0' \
    | xargs -0 -n 2 -P "$parallel" sh -c 'curl -sL -m 60 -o "$2/body/$4" "$1$3" >/dev/null 2>&1 || true' \
      sh "$base" "$work"
}

# found: the same-origin module paths the fetched bodies name that were not requested yet
found() {
  cat "$work"/body/* 2>/dev/null \
    | grep -oE "[\"'\`]/[^\"'\` <>]+[\"'\`]" | sed -E 's/^.(.*).$/\1/' \
    | grep -vE '^//' | grep -E "$MODULE" | sort -u \
    | comm -23 - "$work/seen"
}

printf '%s\n' "$@" > "$work/batch"
sort -u "$work/batch" -o "$work/seen"
pages="$#" modules=0 stop=""
fetch "$work/batch"
while found > "$work/queue" && [ -s "$work/queue" ]; do
  left=$((max_modules - modules))
  [ "$left" -gt 0 ] || { stop=" (stopped at $max_modules modules)"; break; }
  [ $((SECONDS - started)) -lt "$seconds" ] || { stop=" (stopped after $seconds s)"; break; }
  head -n "$left" "$work/queue" > "$work/batch"
  modules=$((modules + $(grep -c . "$work/batch")))
  sort -u "$work/seen" "$work/batch" -o "$work/seen"
  fetch "$work/batch"
done
echo "warmed $pages pages and $modules modules in $((SECONDS - started)) s$stop"
exit 0
