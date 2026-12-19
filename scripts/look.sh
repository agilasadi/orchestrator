#!/usr/bin/env bash
# Look at a page the way the user would, without a window or a Dock icon: one screenshot, then open it with Read.
#   look.sh <url> [--dark | --light] [--size <width>x<height>] [--out <png>]
# --dark / --light set the page's prefers-color-scheme (a theme kept in the page's own storage is not changed).
# --size defaults to 1280x900, a laptop window; 390x844 is a phone. The page gets 5 s of its own time to render.
# Uses chrome-headless-shell only: ORCHESTRATOR_HEADLESS, else the newest under ~/.cache/puppeteer. Never full
# Chrome, which shows on the Dock. Prints `screenshot: <png>`.
set -uo pipefail

url="" scheme="" size="1280x900" out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dark) scheme=0; shift ;;
    --light) scheme=1; shift ;;
    --size) size="${2:?--size needs <width>x<height>}"; shift 2 ;;
    --out) out="${2:?--out needs a file}"; shift 2 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) [ -z "$url" ] || { echo "one url only" >&2; exit 2; }; url="$1"; shift ;;
  esac
done
[ -n "$url" ] || { echo "usage: look.sh <url> [--dark | --light] [--size <width>x<height>] [--out <png>]" >&2; exit 2; }
[[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || { echo "--size wants <width>x<height>, like 1280x900" >&2; exit 2; }

shell="${ORCHESTRATOR_HEADLESS:-}"
if [ -z "$shell" ]; then
  shell="$(ls -d "$HOME"/.cache/puppeteer/chrome-headless-shell/*/chrome-headless-shell-*/chrome-headless-shell \
    2>/dev/null | sort -V | tail -1)"
fi
if [ -z "$shell" ] || [ ! -x "$shell" ]; then
  echo "no chrome-headless-shell found; install it once with:" >&2
  echo "  npx @puppeteer/browsers install chrome-headless-shell@stable --path ~/.cache/puppeteer" >&2
  exit 1
fi

[ -n "$out" ] || out="${TMPDIR:-/tmp}/look-$(date +%Y%m%d-%H%M%S)-$$.png"
mkdir -p "$(dirname "$out")"
out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
rm -f "$out"
profile="$(mktemp -d)"
trap 'rm -rf "$profile"' EXIT

args=(--screenshot="$out" --window-size="${size/x/,}" --hide-scrollbars --ignore-certificate-errors
  --virtual-time-budget=5000 --user-data-dir="$profile" --no-first-run)
[ -z "$scheme" ] || args+=(--blink-settings=preferredColorScheme="$scheme")

"$shell" "${args[@]}" "$url" > "$profile/log" 2>&1 &
pid=$!
for _ in $(seq 1 60); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
if kill -0 "$pid" 2>/dev/null; then
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  echo "the page did not finish in 30 s: $url" >&2; exit 1
fi
wait "$pid" 2>/dev/null
if [ ! -s "$out" ]; then
  echo "no screenshot of $url:" >&2; grep -v 'CVDisplayLink' "$profile/log" | tail -3 >&2; exit 1
fi
echo "screenshot: $out"
