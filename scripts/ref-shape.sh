# ref_shape <file> <what to call it>: one line saying what breaks the shape every file the user opens keeps, or
# nothing when it keeps it: no text between the title (the first "# " line) and the first heading after it, and no
# numbered item over two lines. Fenced blocks are not counted. goals.sh sources this file; a topic's page needs no
# check, as topics.sh writes it whole.
ref_shape() {
  awk -v name="$2" '
    function close_item(  under) {
      if (lines > 2) {
        under = (heading == "") ? "" : " under \"" heading "\""
        printf "%s: item %s (line %d)%s runs %d lines, at most two: cut it or split it; fenced blocks are not counted\n",
          name, number, start, under, lines
        failed = 1
        exit
      }
      lines = 0
    }
    fence != "" { if ($0 ~ "^[[:space:]]*" fence) fence = ""; gap = 1; next }
    /^[[:space:]]*(```|~~~)/ { match($0, /(```|~~~)/); fence = substr($0, RSTART, 3); gap = 1; next }
    /^#+ / {
      close_item()
      if (!titled && !headed && /^# /) { titled = 1; next }
      headed = 1
      heading = $0
      next
    }
    !NF { gap = 1; next }
    titled && !headed {
      text = $0
      sub(/^[[:space:]]+/, "", text)
      if (length(text) > 40) text = substr(text, 1, 40) "…"
      printf "%s: line %d, \"%s\", sits between the title and the first heading: cut it, or move it under a heading\n",
        name, NR, text
      failed = 1
      exit
    }
    /^ *[0-9]+[.)][[:space:]]/ {
      close_item()
      number = $0
      sub(/^ +/, "", number)
      sub(/[.)].*/, "", number)
      start = NR
      lines = 1
      gap = 0
      next
    }
    lines && (/^[[:space:]]/ || (!gap && !/^[-*+][[:space:]]/)) { lines++; gap = 0; next }
    { close_item() }
    END { if (!failed) close_item() }
  ' "$1"
}

# ref_links <file> <what to call it>: one line naming the first relative link of the file, outside fenced blocks,
# that leads to no file from the file's own folder, or nothing when each leads to one. A link to another kind's file
# goes up out of the folder, ../<kind folder>/<name>, which the line suggests when that file exists. Needs dirs.sh.
ref_links() {
  local dir number target path base kind
  dir="$(dirname "$1")"
  while IFS="$(printf '\t')" read -r number target; do
    path="${target%%#*}"
    path="${path//%20/ }"
    [ -n "$path" ] || continue
    case "$path" in /*) ;; *) path="$dir/$path" ;; esac
    [ ! -e "$path" ] || continue
    base="$(basename "${target%%#*}")"
    if [[ $base =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-([a-z]+)-.+\.md$ ]]; then
      kind="$(kind_dir "${BASH_REMATCH[1]}")"
      [ ! -e "$dir/../$kind/$base" ] || {
        printf '%s: line %s links "%s", no file from its folder: link it as ../%s/%s\n' "$2" "$number" "$target" \
          "$kind" "$base"
        return 0
      }
    fi
    printf '%s: line %s links "%s", which leads to no file: fix the link or take it out\n' "$2" "$number" "$target"
    return 0
  done < <(awk '
    fence != "" { if ($0 ~ "^[[:space:]]*" fence) fence = ""; next }
    /^[[:space:]]*(```|~~~)/ { match($0, /(```|~~~)/); fence = substr($0, RSTART, 3); next }
    {
      rest = $0
      while (match(rest, /\]\([^)]+\)/)) {
        target = substr(rest, RSTART + 2, RLENGTH - 3)
        rest = substr(rest, RSTART + RLENGTH)
        sub(/[[:space:]]+".*$/, "", target)
        if (target ~ /^<.*>$/) target = substr(target, 2, length(target) - 2)
        if (target ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || target ~ /^#/) continue
        printf "%d\t%s\n", NR, target
      }
    }' "$1")
}
