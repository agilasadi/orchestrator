# orchestrator

**coordinator** is a Claude Code plugin that keeps track of your open work until it's done.

This repository is its plugin marketplace. The plugin installs as `coordinator@orchestrator`, and its commands are
`/coordinator:<name>`.

```text
merge #41; QA seeder  Release 1 · 2 need you · 1 waiting                   ▴
◉ Release 1, merge #41; QA seeder  ⿻ open
○ Order export, approve the CSV columns  ⿻                  agent
○ Code review, re-review of #26  ⿻ open                      Waiting on Ivan
```

## About

You give one Claude Code session your tasks for the day, and the plugin takes it from there:

- **One coordinator per goal.** Each message goes to the goal it is about. Every open goal has its own background
  agent, so goals run side by side and never mix.
- **Workers build, a fresh agent reviews.** Each ticket gets its own git worktree. A change that is not mechanical
  is reviewed before anything is called done.
- **Nothing goes out unasked.** Pushes, PRs, comments, messages and deploys wait for your yes.
- **Nothing is forgotten.** Each day has a Markdown log and each piece of work a page, so a restart, a compaction
  or the next morning picks up where you left off.
- **The band.** A strip above your prompt lists the open goals: what needs you, what waits on someone, what runs.
- **Two logs for you.** Every turn you spent for nothing, and every product decision you made, in your own words.

## Requirements

- **Claude Code 2.1.304 or later.** The band is a mod, and older builds refuse it. Run the latest: the plugin is in
  daily use on 2.1.326, and the mod API is in early access, so a new plugin release can need a newer Claude Code.
  The terminal, the VS Code or Cursor extension and the desktop app each have their own copy; update the one you use.
- **Mods allowed.** An organization setting can turn them off, and then the plugin does not load.
- **Terminal or VS Code for the full band.** The desktop app works too, but there a goal is copied by clicking its
  reason, so a goal without one cannot be copied.
- **An account with these models**, which the plugin's agents run on: Opus (coordinators, and workers that plan or
  look into code), Sonnet (workers that build, look-ups, approved pushes and merges), Fable 5.2 (reviews, and plans
  for changes across units) and Haiku (picking the goal a message is about).
- **git and bash.** Optional: `gh` signed in, to remove worktrees whose PR is merged; `docker`, `lsof` and `jq`,
  for `/coordinator:switch`.
- **Read access to this repository**, which is private: its owner grants it. Your git credential for github.com
  does the rest (`gh auth setup-git`, or an SSH key).

## Install

At the prompt of a Claude Code session in a terminal:

```text
/plugin install coordinator --marketplace agilasadi/orchestrator
```

Answer `y` to add the marketplace, press Enter for the user scope, and fill in the options. Each may stay empty:

- **Workspace folder**: the folder that holds your repositories. Empty: the folder the session starts in.
- **Logs folder**: where the daily logs go. Empty: `~/.claude/orchestrator-logs`.
- **Mode**: `relay` (the default) or `shared`, see [Usage](#usage).

Then restart Claude Code; in VS Code or Cursor, reload the window.

In the **desktop app**, where `/plugin` does not run: click **+** next to the prompt box, then **Plugins**, **Add
marketplace** with `agilasadi/orchestrator`, then **Add plugin**.

To have Claude check your version, access and any earlier setup first, paste this into Claude Code instead. It
follows [INSTALL.md](INSTALL.md) and leaves the install line for you to type:

```text
Set up the coordinator plugin from github.com/agilasadi/orchestrator: read its INSTALL.md (with `gh api
repos/agilasadi/orchestrator/contents/INSTALL.md -H "Accept: application/vnd.github.raw"`, or from a shallow clone in
a temporary folder) and follow it from step 0. Run the checks yourself. If step 0 finds an earlier setup, take me
through its Moving section first. The install line and that section's block are mine to run:
show me each and wait until I say it ran. If auto mode refuses a step, stop there; never retry it or work around it.
```

### Update

```bash
claude plugin marketplace update orchestrator
claude plugin update coordinator@orchestrator
```

Then restart. `/plugin configure coordinator@orchestrator` changes the options; a restart applies them.

## Usage

Open a session in your workspace, run `/coordinator:start` and give it your tasks. The band appears once the day
has goals. A goal leaves it when you tell the coordinator it is done, or when the coordinator finishes it.

The mode decides where the work happens:

- **relay** (default): the session you type in only relays. Each message goes to the coordinator of its goal, and
  you see only what comes back.
- **shared**: every session works directly and adds to the same goals, topics and daily log. The day's first
  prompt, in any session, picks the day up; no command needed.

| Command                                   | What it does                                                       |
|-------------------------------------------|--------------------------------------------------------------------|
| `/coordinator:start [first task]`         | Makes this session the relay and picks up the day.                 |
| `/coordinator:end [note for tomorrow]`    | Closes the day and prints its extra turns.                         |
| `/coordinator:handoff`                    | Moves the relay to a new session when this one gets slow.          |
| `/coordinator:tell [note]`                | From another session: reports what it did to the coordinator.      |
| `/coordinator:list`                       | Lists today's goals and opens the band in this session.            |
| `/coordinator:stop`                       | Stops every coordinator and worker now; the session stays.         |
| `/coordinator:sloppy`                     | The relay session works directly, until you run it again.          |
| `/coordinator:off` / `:on`                | Turns the plugin off, or back on, in every session.                |
| `/coordinator:switch [<build> \| --park]` | Makes a build's worktrees the live local stack; `--park` undoes.   |
| `/coordinator:causes`                     | Ranks what keeps costing you turns, each with a proposed change.   |

## Documentation

- [Using it](docs/usage.md): the band and its buttons, turning it off, sloppy mode.
- [How it works](docs/how-it-works.md): shared mode, the relay, lanes, the daily log.
- [What it records](docs/records.md): goals, replies, topics and their pages, extra turns, product decisions.
- [Builds](docs/builds.md): switching the local stack to a feature's worktrees.
- [Configuration](docs/configuration.md): the folders, environment variables, ref files, your own rules per command.
- [Developing](docs/developing.md): running the plugin from a clone, the checks, the repository's layout.
- [INSTALL.md](INSTALL.md): the setup steps for the agent doing them, and moving from an earlier setup.
