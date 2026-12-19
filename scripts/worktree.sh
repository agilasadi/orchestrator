#!/usr/bin/env bash
set -euo pipefail

if [ $# -ne 4 ]; then
  echo "usage: worktree.sh <repo> <ticketId> <base> <new-branch>" >&2
  exit 2
fi

repo=$1 id=$2 base=$3 new_branch=$4
own_plugin="$(cd "$(dirname "$0")/.." && pwd -P)"

# runs_plugin <dir>: true when <dir> is, or lies inside, a folder a plugin of this session runs from: this script's
# own plugin, CLAUDE_PLUGIN_ROOT, or an entry of CLAUDE_CODE_PLUGIN_DIRS (separated by `:` or `,`).
runs_plugin() {
  local dir="$1" p
  local IFS=$'\n'
  for p in $( { printf '%s\n' "$own_plugin" "${CLAUDE_PLUGIN_ROOT:-}"
      printf '%s\n' "${CLAUDE_CODE_PLUGIN_DIRS:-}" | tr ':,' '\n\n'; } 2>/dev/null); do
    [ -n "$p" ] && [ -d "$p" ] || continue
    p="$(cd "$p" && pwd -P)"
    case "$dir/" in "$p"/*) return 0 ;; esac
  done
  return 1
}

cd "$repo"

exclude="$(git rev-parse --git-common-dir)/info/exclude"
grep -qE '^/?\.wt-\*/?$' "$exclude" 2>/dev/null || echo '.wt-*/' >> "$exclude"

worktrees="$(git worktree list --porcelain | awk -v id="$id" '
  /^worktree / { path = substr($0, 10); n++ }
  /^branch / && index($2, id) { print n "\t" path "\t" substr($2, 12) }')"

if [ "$(printf '%s' "$worktrees" | grep -c .)" -gt 1 ]; then
  printf 'several worktrees carry %s:\n%s\n' "$id" "$worktrees" >&2
  exit 1
fi

if [ -n "$worktrees" ]; then
  IFS=$'\t' read -r position path branch <<< "$worktrees"
  if [ "$position" = 1 ]; then
    echo "the main checkout $path is on $branch; ask the user before working on this ticket" >&2
    exit 1
  fi
  echo "worktree: $path (existing)"
  echo "branch: $branch"
  exit 0
fi

git fetch --quiet origin
branches="$(git for-each-ref --format='%(refname:short)' refs/heads refs/remotes/origin \
  | sed 's|^origin/||' | grep -F "$id" | sort -u || true)"
path="$PWD/.wt-$id"
# Auto mode refuses every file edit inside the folder a plugin runs from, so a worktree of the running plugin's own
# repo goes next to it, in <repo>-wt/<id>; clean-worktrees.sh removes it like any other.
if runs_plugin "$(pwd -P)"; then
  path="$(dirname "$PWD")/$(basename "$PWD")-wt/$id"
  mkdir -p "$(dirname "$path")"
fi

case "$(printf '%s' "$branches" | grep -c .)" in
  0)
    git worktree add --quiet --detach "$path" "origin/$base"
    git -C "$path" switch --quiet -c "$new_branch"
    branch=$new_branch
    ;;
  1)
    git worktree add --quiet "$path" "$branches"
    branch=$branches
    ;;
  *)
    printf 'several branches carry %s:\n%s\n' "$id" "$branches" >&2
    exit 1
    ;;
esac

echo "worktree: $path (new)"
echo "branch: $branch"
