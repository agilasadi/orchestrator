#!/usr/bin/env bash
# Moves the files of a references folder written before its kind folders into them, once, and keeps every link to
# them: each topic's file to topics/ and each project's to projects/ (topics.tsv, projects.tsv), a file named
# YYYY-MM-DD-<kind>-<slug>.md whose kind has a template in <logs>/templates, other than draft and steps, and whose day
# is not before --kinds-since to its kind's folder (dirs.sh kind_dir), and every other dated file or folder there to
# older/, as it is. --kinds-since is the day the first topic was recorded unless given: files named before then were
# not named by kind. The relative links in the folder's .md files are rewritten to where their targets are now; so are
# the Ref statuses in topics.tsv, the refs of every <logs>/*.goals.tsv and the files templates/new-kinds.md names.
# Then topics.sh renders, and reads the release notes of each repo releases.tsv lists. Nothing moves when a
# destination exists; a second run moves nothing. open-log.sh runs it while a dated file sits at the folder's top.
#   refs-folders.sh <log> [--kinds-since YYYY-MM-DD] [--dry-run]
#                                         --dry-run prints the moves and counts and writes nothing
set -euo pipefail

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }
die() { echo "refs-folders.sh: $*" >&2; exit 1; }

log="${1-}"
[ -n "$log" ] || { usage >&2; exit 1; }
shift
[[ $(basename "$log") =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\.md$ ]] \
  || die "the first argument is the day's log, <logs>/YYYY-MM-DD.md"
since="" dry=""
while [ $# -gt 0 ]; do
  case "$1" in
    --kinds-since)
      [ $# -ge 2 ] && [[ $2 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "--kinds-since takes a day, YYYY-MM-DD"
      since="$2"
      shift 2
      ;;
    --dry-run) dry=1 && shift ;;
    *) die "unknown argument \"$1\": use --kinds-since <day> or --dry-run" ;;
  esac
done
here="$(dirname "$0")"
. "$here/dirs.sh"
logs="$(dirname "$log")"
refs="$(refs_dir "$logs")"
[ -d "$refs" ] || die "no references folder at $refs"
first_topic() { tail -n +2 "$logs/topics.tsv" 2> /dev/null | cut -f3 | grep -E '^[0-9-]{10}$' | sort | head -n 1; }
[ -n "$since" ] || since="$(first_topic || true)"
since="${since:-0000-00-00}"
kinds=()
for template in "$logs"/templates/*.md "$here"/../assets/ref-templates/*.md; do
  [ -f "$template" ] || continue
  kind="$(basename "$template" .md)"
  case "$kind" in README | new-kinds | draft | steps) continue ;; esac
  kinds+=("$kind=$(kind_dir "$kind")")
done

python3 -I - "$refs" "$logs" "$since" "${dry:-0}" "$(kind_dir topic)" "$(kind_dir project)" "$REFS_OLDER_DIR" \
  "${kinds[@]}" <<'PY'
import os, re, sys
from urllib.parse import quote, unquote

refs, logs, since, dry, topics_dir, projects_dir, older = sys.argv[1:8]
kind_dirs = dict(pair.split('=', 1) for pair in sys.argv[8:])
dry = dry == '1'
refs = os.path.realpath(refs)
DATED = re.compile(r'^\d{4}-\d{2}-\d{2}-')
KINDED = re.compile(r'^(\d{4}-\d{2}-\d{2})-([a-z]+)-.+\.md$')
LINK = re.compile(r'(\]\()(<[^>]+>|[^)\s]+)((?:\s+"[^"]*")?\))')
writes = {}


def read(path):
    return open(path, encoding='utf-8', errors='surrogateescape').read()


def column(path, name):
    if not os.path.isfile(path):
        return set()
    lines = read(path).split('\n')
    header = lines[0].split('\t')
    at = header.index(name) if name in header else None
    return {row.split('\t')[at] for row in lines[1:] if at is not None and len(row.split('\t')) > at}


topic_files = column(os.path.join(logs, 'topics.tsv'), 'file')
project_files = column(os.path.join(logs, 'projects.tsv'), 'file')
moves = {}
for name in sorted(os.listdir(refs)):
    if not DATED.match(name):
        continue
    is_file = os.path.isfile(os.path.join(refs, name))
    kinded = KINDED.match(name) if is_file else None
    if is_file and name in topic_files:
        folder = topics_dir
    elif is_file and name in project_files:
        folder = projects_dir
    elif kinded and kinded.group(2) in kind_dirs and kinded.group(1) >= since:
        folder = kind_dirs[kinded.group(2)]
    else:
        folder = older
    moves[name] = f'{folder}/{name}'

taken = [new for new in moves.values() if os.path.lexists(os.path.join(refs, new))]
if taken:
    sys.exit('refs-folders.sh: nothing moved: these exist already, move them away first: ' + ', '.join(taken))


def moved(rel):
    first, slash, rest = rel.partition('/')
    return moves[first] + slash + rest if first in moves else rel


def relink(target, old_dir, new_dir):
    """The link target as seen from new_dir, for one written from old_dir; None when it stays."""
    bracketed = target.startswith('<')
    raw = target[1:-1] if bracketed else target
    base, hash_, anchor = raw.partition('#')
    if not base or re.match(r'^[a-z][a-z0-9+.-]*:', base):
        return None
    path = unquote(base) if '%' in base else base
    if os.path.isabs(path):
        old_abs = os.path.normpath(path)
    else:
        old_abs = os.path.normpath(os.path.join(refs, old_dir, path))
    inside = os.path.relpath(old_abs, refs)
    new_abs = old_abs if inside.startswith('..') else os.path.join(refs, moved(inside))
    if os.path.isabs(path):
        new = new_abs
    else:
        new = os.path.relpath(new_abs, os.path.join(refs, new_dir))
    if base.endswith('/') and not new.endswith('/'):
        new += '/'
    if '%' in base:
        new = quote(new)
    if new == base:
        return None
    new += hash_ + anchor
    return f'<{new}>' if bracketed else new


rewritten = files_changed = 0
for root, dirs, names in os.walk(refs):
    dirs.sort()
    for name in sorted(names):
        if not name.endswith('.md'):
            continue
        rel = os.path.relpath(os.path.join(root, name), refs)
        old_dir, new_dir = os.path.dirname(rel), os.path.dirname(moved(rel))
        text = read(os.path.join(root, name))
        count = 0

        def swap(match):
            global count
            new = relink(match.group(2), old_dir, new_dir)
            if new is None:
                return match.group(0)
            count += 1
            return match.group(1) + new + match.group(3)

        changed = LINK.sub(swap, text)
        if count:
            rewritten += count
            files_changed += 1
            writes[os.path.join(root, name)] = changed


def rewrite_tsv(path, column_name, only=None):
    """Maps the column's refs-relative paths through the moves; the number changed."""
    if not os.path.isfile(path):
        return 0
    lines = read(path).split('\n')
    header = lines[0].split('\t')
    if column_name not in header:
        return 0
    at, changed = header.index(column_name), 0
    for i, row in enumerate(lines[1:], start=1):
        cells = row.split('\t')
        if len(cells) <= at or not cells[at] or (only and not only(header, cells)):
            continue
        new = moved(cells[at])
        if new != cells[at]:
            cells[at], changed = new, changed + 1
            lines[i] = '\t'.join(cells)
    if changed:
        writes[path] = '\n'.join(lines)
    return changed


is_ref = lambda header, cells: cells[header.index('via')] == 'Ref'
statuses = rewrite_tsv(os.path.join(logs, 'topics.tsv'), 'link', is_ref)
goal_refs = sum(rewrite_tsv(os.path.join(logs, name), 'ref')
                for name in sorted(os.listdir(logs)) if name.endswith('.goals.tsv'))
new_kinds, tracked = os.path.join(logs, 'templates', 'new-kinds.md'), 0
if os.path.isfile(new_kinds):
    lines = read(new_kinds).split('\n')
    for i, line in enumerate(lines):
        parts = line.split(' · ')
        if len(parts) == 3 and moved(parts[1]) != parts[1]:
            parts[1], tracked = moved(parts[1]), tracked + 1
            lines[i] = ' · '.join(parts)
    if tracked:
        writes[new_kinds] = '\n'.join(lines)

if not dry:
    for path, text in writes.items():
        open(path, 'w', encoding='utf-8', errors='surrogateescape').write(text)
    for name, new in moves.items():
        os.makedirs(os.path.join(refs, os.path.dirname(new)), exist_ok=True)
        os.rename(os.path.join(refs, name), os.path.join(refs, new))
for name, new in moves.items():
    print(f'moved: {name} → {new}')
print(f'links: {rewritten} rewritten in {files_changed} files · Ref statuses: {statuses} · goal refs: {goal_refs}'
      f' · new-kinds.md: {tracked} · kinds since {since}{" · dry run, nothing written" if dry else ""}')
PY
[ -z "$dry" ] || exit 0
bash "$here/topics.sh" "$log" render
for repo in $(tail -n +2 "$logs/releases.tsv" 2> /dev/null | cut -f1 | sort -u); do
  bash "$here/topics.sh" "$log" releases "$repo" || true
done
