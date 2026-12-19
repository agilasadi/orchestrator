# Installing the coordinator (for the agent doing it)

You are setting up the coordinator for the person you work for: the `coordinator` plugin, which brings the
`/coordinator:start` command, its `:handoff`, `:switch`, `:tell`, `:end` and `:causes` companions, and the goals
band above their prompt. Each check is safe to run again.

Rules for the whole setup:

- **Step 3 is the person's to type.** Installing a plugin changes what Claude Code runs, and auto mode is likely to
  refuse it from an agent as self-modification. The refusal is right. Show them the line, ask them to type it at
  their prompt, and wait until they say it ran. Never work around a refusal: no `claude plugin install` from your
  shell, no edit of their settings, no other tool that reaches the same result. The same holds for the blocks under
  the two Moving sections.
- **Stop at a failed check.** Tell the person what it printed and the fix this file gives; do not skip ahead.
- **Keep every command zsh-safe**, including the ones you fill in: no comment lines (an interactive zsh runs `#` as a
  command), and quote any word that starts with `=` (`echo "==="`; unquoted, zsh looks it up as a command).

## 0. Check Claude Code

The band is a mod and needs Claude Code 2.1.304 or later. An older build cannot load it: validating the plugin there
reports `plugin.json: root: Unrecognized key: "types"` and `hooks/hooks.json: hooks: Invalid input: expected record`.

```bash
"${CLAUDE_CODE_EXECPATH:-claude}" --version
claude --version
(cd "$(mktemp -d)" && "${CLAUDE_CODE_EXECPATH:-claude}" plugin test)
```

- The first line is the Claude Code running this session, the second the `claude` in the person's terminal. Each one
  they will run the coordinator in must be 2.1.304 or later; `command not found` on the second is fine when they use
  only the extension or the app.
- The last command must print `no hooks module to load`; it exits 1, and the message is what counts.
  `hooks modules are turned off here` means a setting or the person's organization blocks mods: tell them and stop.

Then check for the old linked setup, a clone at `~/.claude/orchestrator` with links and a plugin folder into it:

```bash
R="$HOME/.claude/orchestrator"
for n in orchestrator coordinator handoff end-orchestration end-coordination; do
  case "$(readlink "$HOME/.claude/skills/$n")" in "$R"/*) echo "old link: $n" ;; esac
done
python3 - "$R" <<'PY'
import json, os, sys
path = os.path.expanduser('~/.claude/settings.json')
env = json.load(open(path)).get('env', {}) if os.path.exists(path) else {}
dirs = env.get('CLAUDE_CODE_PLUGIN_DIRS', '').split(':')
if sys.argv[1] in [os.path.expanduser(d).rstrip('/') for d in dirs]:
    print('old plugin dir: ' + sys.argv[1])
PY
```

- Nothing printed: no old setup.
- Any `old link` or `old plugin dir` line: the person used the linked setup. Before the install in step 3 they run
  the block under Moving from the linked setup, at the end of this file.

Then check for the plugin under its earlier name:

```bash
"${CLAUDE_CODE_EXECPATH:-claude}" plugin list | grep -F 'coordinator-goals@'
```

- Nothing printed: go on.
- A line: the person has `coordinator-goals`. Instead of step 3 they follow Moving from coordinator-goals.

Ask the person where else they will run the coordinator. Each place carries its own copy, so `claude update` does not
update the other two:

| Where              | Its version                                       | Update                                     |
|--------------------|---------------------------------------------------|--------------------------------------------|
| Terminal           | `claude --version`                                | `claude update`, then open a new terminal  |
| VS Code or Cursor  | Extensions view, Claude Code                      | Update it there, then reload the window    |
| Desktop app        | `/status` in a Code tab session, Claude Code row  | Update the app, then restart it            |

After an update the person restarts Claude Code and pastes the setup prompt again.

## 1. Check access to the repository

The install clones `agilasadi/orchestrator` from GitHub with the person's own git credential and never asks for one.

```bash
GIT_TERMINAL_PROMPT=0 git ls-remote https://github.com/agilasadi/orchestrator.git HEAD \
  || GIT_SSH_COMMAND="ssh -o BatchMode=yes" git ls-remote git@github.com:agilasadi/orchestrator.git HEAD
```

- A line with a commit hash: go on.
- No hash: the person needs read access to the repository (its owner grants it) and a git credential for github.com,
  either `gh auth login` then `gh auth setup-git`, or an SSH key on their GitHub account. Check again once they have
  both.

## 2. Ask for the folders and the mode

Ask which folder holds their repositories, as an absolute path: the coordinator makes worktrees and checks git state
there. Check that it exists with `[ -d "<folder>" ] && echo found`. The daily logs go to `~/.claude/orchestrator-logs`
unless they want another folder. Both are plugin options, and either may stay empty:

| Option           | Key         | Left empty                                                      |
|------------------|-------------|-----------------------------------------------------------------|
| Workspace folder | `workspace` | `ORCHESTRATOR_WORKSPACE`, else the folder the session starts in |
| Logs folder      | `logs`      | `ORCHESTRATOR_LOGS`, else `~/.claude/orchestrator-logs`         |
| Mode             | `mode`      | `relay`                                                         |

Ask which mode they want, in these words, and take their answer:

- **relay**: one session takes every task for the day; the band hands each to a coordinator per goal and shows only
  what comes back. Other sessions do not show the band.
- **shared**: every session shows the band and does its own work; each adds to the same goals, topics, releases and
  daily log. The day's first prompt, in any session, picks the day up.

They can change it later with `/plugin configure coordinator@orchestrator`, then a restart.

The files a goal asks them to read or answer go to `refs/` under the logs folder, each in its kind's folder there
(`topics/`, `findings/`, `releases/`). For another folder, they set `ORCHESTRATOR_REFS` to it in the `env` block of
their `~/.claude/settings.json`. A references folder written before those folders existed is moved into them once,
by the next start (`scripts/refs-folders.sh`), which keeps every link to each file.
The start also makes `templates/` (the ref-file templates, which they may edit) and `work/` under the logs
folder.

## 3. Install (the person types this)

At the prompt of a Claude Code session in a terminal:

```text
/plugin install coordinator --marketplace agilasadi/orchestrator
```

They answer `y` to `Add marketplace?` (it names `github:agilasadi/orchestrator`), press Enter for the user scope, and
enter the folders and the mode from step 2 on the options screen. `Marketplace file not found at …` or `Plugin "coordinator" not
found in marketplace …` means the repository's main branch does not carry the plugin: tell the person and stop.

- **Desktop app**, where `/plugin` does not run: click + next to the prompt box, then Plugins, Add marketplace with
  `agilasadi/orchestrator`, then Add plugin. A plugin installed from a terminal at the user scope loads in the app too.
- **From a shell**, the person's too: `claude plugin install coordinator --marketplace agilasadi/orchestrator
  --config workspace=<folder> --config mode=<relay or shared>`. It never asks for the options: each goes in a
  `--config`.
- **Later changes**: `/plugin configure coordinator@orchestrator` at their prompt, or the plugin's rows in
  `/config`.

## 4. Restart

Options and skills load when a session starts: the person restarts Claude Code. In VS Code or Cursor, reload the
window; in the desktop app, restart it.

## 5. Verify

```bash
"${CLAUDE_CODE_EXECPATH:-claude}" plugin list
"${CLAUDE_CODE_EXECPATH:-claude}" plugin configure coordinator@orchestrator
ls -la "$HOME/.claude/skills" | grep -E "orchestrat|coordinat|handoff|switch-build"
```

- `coordinator@orchestrator` is listed with `Status: ✔ enabled`, and `coordinator-goals` is not.
- The options show the folders from step 2. Unset ones fall back as its table says.
- The last command prints nothing: good. Links into `~/.claude/orchestrator/`: the person used the linked setup, so
  go to Moving from the linked setup. Any other skill with one of these names is the person's own; the plugin's
  commands are `/coordinator:<name>`, so nothing clashes. A copy of the earlier coordinator skills: Moving from
  coordinator-goals says what to do with it.

## 6. Hand over

Shared mode: tell the person, in a few lines:

- The first prompt of the day, in any session, picks the day up there and names that session `Day <date> <time>`:
  keep it open for status questions and close the day there with `/coordinator:end`.
- The goals band shows in a session once it works on a goal or they send a ticket or PR link there;
  `/coordinator:list` opens it anywhere and lists the goals. `/coordinator:off` turns it off in every session.
- Each session does its own work and keeps the goals, topics and daily log as it goes. Nothing needs relaying.
- `/coordinator:causes`, `:switch` and the additions folder work as in relay mode (docs/how-it-works.md, Shared mode).

Relay mode: tell the person, in a few lines:

- Open a session in their workspace, accept the trust prompt if it asks, and run `/coordinator:start`. It runs the
  day's pickup in the background and the session is free at once; the first reply comes when the log is read.
  From then on the session only relays: each message goes to the coordinator of the goal it is about, their
  replies come back, and the chat shows nothing else. The goals band appears there once the day's log has goals. In a
  terminal, `/plugin` shows `coordinator` on its `mods active` line.
- `/coordinator:handoff` moves the relay to a new session when this one gets slow; `/coordinator:end` closes
  the day.
- `/coordinator:tell`, in any other session, reports what that session did to the coordinator.
- The coordinator logs each turn they spend for nothing, never asking; `/coordinator:end` prints the day's count,
  and `/coordinator:causes` ranks the causes that recur, each with a proposed rule change.
- `/coordinator:switch <build>` makes a build's worktrees the live local stack from its manifest in the logs folder's
  `builds/`; `--park` restores the compose stack (docs/builds.md).
- Rules of their own for a command go in the additions folder, one file per command (docs/configuration.md).
- With `gh` signed in (`gh auth status`), the coordinator removes worktrees whose PR is merged; without it, none.
- To update: `claude plugin marketplace update orchestrator`, then
  `claude plugin update coordinator@orchestrator`, then restart. A new release can need a newer Claude Code:
  step 0 says how to check.

## Moving to pages with next steps, replies, drafts and files

Before 2026-12-15 a page held product changes, resources and open questions, and drafts sat in the notes. Now it
also holds what you do next, the last reply, the drafts to send and the files made for you or others
(docs/records.md, The page and the notes). Nothing to run: update, restart Claude Code, then `/coordinator:start`.
Each page is written again on its topic's next change, or by `topics.sh <log> render`: a file listed as a `Ref`
resource moves under Files, for you. Drafts already in notes stay there until the coordinator next writes one. A
goal that needs you is refused until its page lists what you do next, so a coordinator's first `set` on one may be
refused once, with the command that fixes it.

## Moving to pages and notes

Before 2026-12-10 a topic had one file in the references folder, which the coordinator wrote from `## TODO` on. Now
that file is your page, written by topics.sh from its lists, and the coordinator
keeps its steps and state in `notes/` under the logs folder (docs/records.md, The page and the notes). Nothing to
run: close or hand off the day (`/coordinator:end` or `/coordinator:handoff`), update, restart Claude Code, then
`/coordinator:start`. The start prints a `split:` line per topic whose file became its notes, each file first copied
as it was to `work/before-pages/`. The items under a file's `## Product changes` become its page's; every other page
starts with its tickets and PRs and "None recorded yet", until its goal's coordinator records what changes.
`pages.tsv`, `pages-written.tsv` and `notes/` are new in the logs folder. A `topic.md` template you edited keeps
starting the notes.

## Moving to lanes

Before 2026-11-11 one coordinator agent took every message for the whole day. Now each open goal has its own lane
and coordinator, started fresh per burst of messages (docs/how-it-works.md, Lanes). Close or hand off a day begun before
(`/coordinator:end` or `/coordinator:handoff`), update, restart Claude Code, then `/coordinator:start`. Workers still
running from before report as `W<n> <goal>` and find their lane. Nothing in the logs folder moves; `.lanes/` is
new.

## Moving to the reply threads

Before 2026-11-04 the coordinator wrote each reply whole from `--say` lines, and a reply reprinted the earlier ones
you had not seen. Now a reply is built from a file of threads, one per topic (docs/records.md, The reply). Nothing to
run: update, restart Claude Code, and `/coordinator:start` resumes the day from its log. A day begun before keeps its
`YYYY-MM-DD.replies.tsv`, from which nothing reprints; its threads file starts with the first reply after the
update, and every reply still ends with every goal that needs you. A goal whose why moves to a new step now takes
that step's `--link` or `--ref`, or `--keep`.

## Moving from the proxy session

Before 2026-10-27 the coordinator ran in the session itself. A day open in that session is closed or handed off
there first (`/coordinator:end` or `/coordinator:handoff`), then the plugin is updated and Claude Code restarted;
the next `/coordinator:start` launches the coordinator agent from the log. `ORCHESTRATOR_OWN_CALLS`,
`ORCHESTRATOR_OWN_TOOLS` and `ORCHESTRATOR_OWN_COMMANDS` in the `env` of `~/.claude/settings.json` are no longer
read and can go; `ORCHESTRATOR_OWN_PATHS` stays. In the additions folder, a line that says to ask with
AskUserQuestion now means the coordinator's ASK message, and one that names ListAgents its `.agents.tsv`.

## Moving from the linked setup

Earlier versions linked five skills into `~/.claude/skills/` and loaded the band from a clone at
`~/.claude/orchestrator` through `CLAUDE_CODE_PLUGIN_DIRS`. Both get in the way of the plugin: the links hold the short
commands, and point at nothing once a `git pull` in the clone removes `coordinator-skill/`; the clone's folder
replaces the installed band without a word. The person runs this block in a terminal. It removes only the links that
point into the clone and only the clone's entry in `CLAUDE_CODE_PLUGIN_DIRS`, keeps every other entry and setting,
saves the previous settings as `settings.json.bak`, and prints what it changed. It is safe to run again.

```bash
R="$HOME/.claude/orchestrator"
for n in orchestrator coordinator handoff end-orchestration end-coordination; do
  case "$(readlink "$HOME/.claude/skills/$n")" in
    "$R"/*) rm "$HOME/.claude/skills/$n" && echo "removed link: $n" ;;
  esac
done
python3 - "$R" <<'PY'
import json, os, shutil, sys
repo = sys.argv[1]
path = os.path.expanduser('~/.claude/settings.json')
settings = {}
if os.path.exists(path):
    with open(path) as f:
        settings = json.load(f)
env = settings.get('env', {})
dirs = [d for d in env.get('CLAUDE_CODE_PLUGIN_DIRS', '').split(':') if d]
kept = [d for d in dirs if os.path.expanduser(d).rstrip('/') != repo]
if kept != dirs:
    shutil.copy(path, path + '.bak')
    if kept:
        env['CLAUDE_CODE_PLUGIN_DIRS'] = ':'.join(kept)
    else:
        del env['CLAUDE_CODE_PLUGIN_DIRS']
    with open(path, 'w') as f:
        json.dump(settings, f, indent=2)
        f.write('\n')
print(json.dumps({'CLAUDE_CODE_PLUGIN_DIRS': env.get('CLAUDE_CODE_PLUGIN_DIRS')}))
PY
```

Then the person types the install line from step 3 at the prompt of a terminal session, and restarts Claude Code:

```text
/plugin install coordinator --marketplace agilasadi/orchestrator
```

`ORCHESTRATOR_WORKSPACE` and `ORCHESTRATOR_LOGS` can stay: they are the fallback for empty options. The clone itself
can go once nothing points at it; that deletion is the person's too.

## Moving from coordinator-goals

The plugin was `coordinator-goals`, with `/coordinator`, `/orchestrator`, `/handoff`, `/switch-build`,
`/end-coordination` and `/end-orchestration`. It is now `coordinator`, each command under one name:
`/coordinator:start`, `:handoff`, `:switch`, `:tell` and `:end`. The person runs this in a terminal, then restarts
Claude Code; the options do not carry over, so each goes in a `--config` again:

```bash
claude plugin uninstall coordinator-goals@orchestrator
claude plugin marketplace update orchestrator
claude plugin install coordinator@orchestrator --config workspace=<folder> --config logs=<folder>
```

Logs, goals, references, builds and the `ORCHESTRATOR_*` variables stay as they are. A log closed by
`/end-orchestration` still reads as closed, and the band's first fault carries its old fault log over.

Copies of the skills in `~/.claude/skills/` (`coordinator`, `orchestrator`, `handoff`, `end-coordination`,
`end-orchestration`, `switch-build`, `tell-coordinator`) are no longer needed: the plugin's commands carry the
plugin's text. Move each copy's own sections into the additions folder, one file per command
(docs/configuration.md); `/coordinator:start` prints its file last. Then the person removes the copy's link.
