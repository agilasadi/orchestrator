# Configuration

Two folders, each the plugin's option, else its environment variable, else the default, and the mode:

| Option      | Variable                 | Default                          | Holds                                |
|-------------|--------------------------|----------------------------------|--------------------------------------|
| `workspace` | `ORCHESTRATOR_WORKSPACE` | the folder the session starts in | your repositories                    |
| `logs`      | `ORCHESTRATOR_LOGS`      | `~/.claude/orchestrator-logs`    | the daily logs, which the band reads |
| `mode`      |                          | `relay`                          | `relay` or `shared` ([Shared mode](how-it-works.md#shared-mode)) |

Change the mode at a day's end: close the day with `/coordinator:end`, change the option, restart, and the next day
starts in the new mode. Relay's `/coordinator:start`, or shared mode's first prompt, picks the day up from the same
log.

The install asks for the options; `/plugin configure coordinator@orchestrator` or `/config` changes them, and a
restart applies the change. An empty option falls back to the variable, set in the `env` block of
`~/.claude/settings.json`. Use absolute paths; a leading `~` is read as your home folder.

The references folder holds the files a goal asks you to read or answer, such as questions copied from a design
doc: `ORCHESTRATOR_REFS`, else `refs/` under the logs folder. The start makes it and prints it as `refs:`. Only the
three lists sit at its top; every other file sits in its kind's folder:

```text
topics.md, topics-archive.md, releases.md   the lists topics.sh writes, which the band's last two rows open
topics/      projects/      releases/       each topic's page, each project's and GitHub release's file
release-plans/                              each release plan, the `release` kind
findings/    decisions/     questions/ ...  every other ref, by kind: the kind's plural
older/                                      files from before kinds, moved there once by refs-folders.sh
```

## Ref files

Each file in the references folder starts from a template for its kind, and its name says the kind:
`YYYY-MM-DD-<kind>-<topic>.md`, in the kind's folder. The templates live in `templates/` under the logs folder,
which the start makes, fills from `assets/ref-templates/` and prints as `templates:`. It copies a template only when
it is missing, so your edits stay. [assets/ref-templates/README.md](../assets/ref-templates/README.md) lists the kinds.

`goals.sh --ref` takes the file's name, its path in the folder or an absolute one. It refuses a name without a kind,
a file outside its kind's folder (one in `older/` or `releases/` is taken as it is), and a file with text between its
title and its first heading, a numbered item over two lines, fenced blocks not counted, or a relative link that leads
to no file: one line says which line to fix, and for a link to another kind's file, the link to write
(`../findings/<file>`). A topic's page needs no check: topics.sh writes it whole. A kind with no template
is taken the first time and written to `templates/new-kinds.md`; a second file of it is refused until the
coordinator writes `templates/<kind>.md` from the first. A ref carried from before kinds existed is kept.

A references folder written before the kind folders is moved into them once, by the start, before it carries the
goals, while a dated file sits at the folder's top. It prints a `refs:` line with the counts and keeps the moves in
`work/<day>-refs-folders.txt`, each old path beside its new one:

```bash
bash scripts/refs-folders.sh <log> [--kinds-since <day>] [--dry-run]
```

It moves each topic's and project's file by its record, each file named by a kind that has a template (draft and
steps aside, which live in the TODO of a topic's notes) and dated on or after `--kinds-since` to that kind's
folder, and every other dated file or folder to `older/`. `--kinds-since` is the day the first topic was recorded unless given: a file
named before then was not named by kind. It rewrites the relative links in the folder's files, the `Ref` statuses,
the goals' refs and `new-kinds.md` to match, renders the lists and reads the release notes of each repository
`releases.tsv` lists. `--dry-run` prints the moves and writes nothing; a destination that exists stops it before
any move.

Versions, reviews and evidence the coordinator keeps for itself go in `work/` under the logs folder, printed as
`work:`, and its notes on each topic in `notes/`, printed as `notes:`, never in the references folder.

Rules of your own for a command go in its file in the additions folder, `start.md`, `end.md`, `handoff.md`,
`switch.md`, `tell.md` or `causes.md`: `ORCHESTRATOR_ADDITIONS`, else `additions/` under the logs folder. The
coordinator agent prints the file (the start through `open-log.sh`, the others with `additions.sh` as their first
step) and follows it as part of its rules, so no copy of a skill needs keeping in step.

`ORCHESTRATOR_RELEASE_REPO`, as `<owner>/<repo>`, is the repository whose releases the start records in
`releases.md` ([Topics](records.md#topics)); unset, none are recorded.

The coordinator's scripts look for repositories in the workspace and its direct subfolders, and for dev servers
running under it. The logs folder also holds `.coordinator-session`, the id of the coordinator session, the band's
fault log, `extra-turns.md` with `extra-turn-causes.md` ([Extra turns](records.md#extra-turns)),
`product-decisions.md` unless `ORCHESTRATOR_PRODUCT_DECISIONS` names another file
([Product decisions](records.md#product-decisions)), `topics.tsv`, `pages.tsv`, `pages-written.tsv`, `projects.tsv`
and `releases.tsv` ([Topics](records.md#topics)), `notes/`
([the page and the notes](records.md#the-page-and-the-notes)), and `templates/` and `work/` ([Ref files](#ref-files)).
