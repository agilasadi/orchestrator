#!/usr/bin/env bash
# Remove worktrees whose pull request is merged, or, with no PR, whose branch got commits that are all in origin's
# default branch (work pushed straight to main); print "ask" lines for the ones that need the user's decision.
#   clean-worktrees.sh [--dry-run] [--workspace <dir>]
# Never removed: the main checkout, anything dirty, unpushed, mounted by a container, in use as a cwd,
# with an open PR, a closed PR, or no PR and no commit of its own in the default branch (a fresh one included).
# Branches are never deleted. A <repo>-wt folder (worktree.sh's place for the running plugin's repo) left empty goes.
set -uo pipefail

WORKSPACE="${ORCHESTRATOR_WORKSPACE:-$PWD}"; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    --workspace) WORKSPACE="${2:?--workspace needs a directory}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

ids="$(docker ps -aq 2>/dev/null || true)"
mounted=""
[ -n "$ids" ] && mounted="$(docker inspect -f '{{range .Mounts}}{{.Source}}{{"\n"}}{{end}}' $ids 2>/dev/null || true)"
cwds="$(lsof -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | sort -u || true)"
now="$(date +%s)"

removed=0 ask=0

# landed <repo> <worktree> <branch>: the branch moved since it was made, and its tip is in origin's default branch.
landed() {
  local default tip made
  default="$(git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || return 1
  tip="$(git -C "$2" rev-parse HEAD 2>/dev/null)" || return 1
  made="$(git -C "$1" reflog show --format=%H "refs/heads/$3" -- 2>/dev/null | tail -1)"
  [ -n "$made" ] && [ "$made" != "$tip" ] && git -C "$1" merge-base --is-ancestor "$tip" "$default" 2>/dev/null
}

# remove <repo> <worktree> <short> <reason>
remove() {
  local out
  if [ "$DRY" = 1 ]; then echo "would remove $3 ($4)"; removed=$((removed+1)); return; fi
  if out="$(git -C "$1" worktree remove "$2" 2>&1)"; then
    echo "removed  $3 ($4)"; removed=$((removed+1))
    case "$(dirname "$2")" in *-wt) rmdir "$(dirname "$2")" 2>/dev/null ;; esac
  else
    echo "ask      $3: git refused: $(echo "$out" | head -1)"; ask=$((ask+1))
  fi
}

for repo in "$WORKSPACE" "$WORKSPACE"/*/; do
  repo="${repo%/}"; [ -e "$repo/.git" ] || continue
  git -C "$repo" worktree prune 2>/dev/null
  slug="$(git -C "$repo" remote get-url origin 2>/dev/null \
    | sed -E 's#^(git@[^:]+:|ssh://[^/]+/|https?://[^/]+/)##; s#\.git$##')"
  while read -r wt; do
    [ -n "$wt" ] && [ -d "$wt" ] || continue
    short="${wt#"$WORKSPACE"/}"
    [ -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ] && continue
    printf '%s\n' "$mounted" | grep -qF "$wt" && continue
    printf '%s\n' "$cwds" | grep -qF "$wt" && continue
    branch="$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null)"
    last="$(git -C "$wt" log -1 --format=%ct 2>/dev/null || echo "$now")"
    age=$(( (now - last) / 86400 ))
    unpushed="$(git -C "$wt" log --oneline HEAD --not --remotes 2>/dev/null | wc -l | tr -d ' ')"
    if [ "$unpushed" != 0 ]; then
      if [ "$age" -ge 7 ]; then
        echo "ask      $short: $unpushed unpushed commit(s), last commit $age days ago"; ask=$((ask+1))
      fi
      continue
    fi
    if [ "$branch" = HEAD ]; then
      [ "$age" -ge 7 ] && { echo "ask      $short: detached, last commit $age days ago"; ask=$((ask+1)); }
      continue
    fi
    state="$(gh pr list --repo "$slug" --head "$branch" --state all --limit 1 \
      --json state --jq '.[0].state' 2>/dev/null || true)"
    case "$state" in
      MERGED) remove "$repo" "$wt" "$short" "PR merged" ;;
      CLOSED) echo "ask      $short: PR closed without merge"; ask=$((ask+1)) ;;
      *)
        if [ -z "$state" ] && landed "$repo" "$wt" "$branch"; then
          remove "$repo" "$wt" "$short" "no PR, its commits are in the default branch"
        elif [ -z "$state" ] && [ "$age" -ge 7 ]; then
          echo "ask      $short: no PR, last commit $age days ago"; ask=$((ask+1))
        fi ;;
    esac
  done < <(git -C "$repo" worktree list --porcelain | awk '/^worktree /{print substr($0, 10)}' | tail -n +2)
done
[ "$DRY" = 1 ] && verb="would remove" || verb="removed"
echo "worktrees: $verb $removed, need a decision: $ask"
