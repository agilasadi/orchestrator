# resolve_dir <plugin setting> <environment variable> <default>: the first that is not empty; a leading ~ is home.
# hooks/dirs.ts is the band's copy of this rule.
resolve_dir() {
  local dir="${1:-${2:-$3}}"
  case "$dir" in
    "~") dir="$HOME" ;;
    "~/"*) dir="$HOME/${dir#"~/"}" ;;
  esac
  printf '%s\n' "$dir"
}

# absolute_dir <environment variable> <default>: the first that is not empty; absolute, no trailing /.
absolute_dir() {
  local dir
  dir="$(resolve_dir "$1" "" "$2")"
  case "$dir" in
    /*) ;;
    *) dir="$PWD/$dir" ;;
  esac
  printf '%s\n' "${dir%/}"
}

# refs_dir <logs>: the folder of the files a goal links, ORCHESTRATOR_REFS else <logs>/refs.
refs_dir() { absolute_dir "${ORCHESTRATOR_REFS:-}" "$1/refs"; }

# The references folder's subfolders that hold no kind: the files written before kinds, and topics.sh's file per
# GitHub release.
REFS_OLDER_DIR=older
REFS_RELEASES_DIR=releases

# kind_dir <kind>: the references folder's subfolder for files of that kind, its plural: topic → topics, findings →
# findings. A release plan goes to release-plans: releases/ is topics.sh's alone.
kind_dir() {
  case "$1" in
    release) printf 'release-plans\n' ;;
    *s) printf '%s\n' "$1" ;;
    *) printf '%ss\n' "$1" ;;
  esac
}

# notes_dir <logs>: the coordinator's own file per topic, named as the topic's page in the references folder: what
# it reads to pick the work up, and nothing the user has to read.
notes_dir() { absolute_dir "" "$1/notes"; }

# additions_dir <logs>: the user's own parts of the commands, ORCHESTRATOR_ADDITIONS else <logs>/additions.
additions_dir() { absolute_dir "${ORCHESTRATOR_ADDITIONS:-}" "$1/additions"; }

# product_decisions_file <logs>: the product decisions the user made, ORCHESTRATOR_PRODUCT_DECISIONS else
# <logs>/product-decisions.md.
product_decisions_file() { absolute_dir "${ORCHESTRATOR_PRODUCT_DECISIONS:-}" "$1/product-decisions.md"; }
