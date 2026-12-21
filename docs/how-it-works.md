# How it works

## Shared mode

With the `mode` option set to `shared`, there is no relay. Each session's own model takes your messages, as in a
session without the plugin. The model also keeps the bookkeeping the lanes keep in relay mode, by
the same scripts: topics, goals, Tasks entries, product decisions and extra turns.

- **Where the band shows**: a new session starts without it. It appears there once that session joins the day's
  work. A session joins when:
  - it takes the day;
  - you send a GitHub PR or issue link, or the link of an open goal, in it (a doc link does not count);
  - it works a goal itself;
  - you run `/coordinator:list`, which also lists the goals, with no model turn.

  Once shown, it stays; `/coordinator:off` turns it off in every session ([Turning it off](usage.md#turning-it-off)).
- **The rules**: the band puts lines beside each prompt you type. They name the rules file
  (`assets/session-rules.md`), the logs folder and today's log, the picked goal, the priorities, and goals whose
  session has ended. The model reads the rules before its first write.
- **The day session**: the first prompt of the day, in any session, takes the day (`scripts/day-claim.sh`, under the
  write lock, so two first prompts never both take it). That session runs the day pickup before your task and
  the band names it `Day · Fri 13 Nov 09:05` through `/rename`. If the session refuses the rename, a toast gives
  the `/rename` line to type. Keep the
  session open as the day's reference for status questions, and close the day there with `/coordinator:end`.
  Another session's prompt sent during the pickup is told to write its goal once today's log exists. A claim whose
  session died mid-pickup is taken over after 10 minutes.
- **Running goals**: a session working a goal sets it running with the agent `session:<its id>`. Each band writes
  its session's heartbeat to `<logs>/.sessions/<id>` every 5 seconds. A goal stays running on every band while its
  session beat within the last minute, marked `this session` or `other session`. After that it reads `No agent`.
- **What the band refuses**: hand edits to the files only the scripts write, and hand edits to the daily log outside
  the day session or a `/coordinator:start` or `/coordinator:end` turn. Use `lanes.sh task add|line` and
  `decision add` instead. The band also refuses the plugin's `coordinator` and `worker` agents, which only the relay
  launches. Every other subagent runs.
- **Commands**: `/coordinator:start` reopens a closed day, or names the day session. `/coordinator:end`,
  `:switch` and `:causes` run in the session that types them. `/coordinator:end` stops only that session's own
  agents. `/coordinator:handoff` has nothing to move. `/coordinator:tell` files its entry for the day session.

## The relay

Three parts, each with its own loop:

- **The session** you type in runs the day lane's pickup on `/coordinator:start`, and from then on the band relays,
  with no model turn: each prompt goes to its lane as `USER HH:MM`, your words, a `Picture: <path>` line per
  picture you attached and the band's lines beside them, and the turn answers `→`; a worker's result goes to its
  lane as `WORKER <id>`; another session's `/coordinator:tell` as `TELL`, to the goal its first line names. A
  lane's `REPLY` makes the band print `goals.sh reply` as the answer; its `ASK` opens the question dialog under the
  day's `Q<n>` and the answers go back as `ANSWER`; its `SPAWN` lines make the band launch the workers. The model
  is reached only to launch the day lane at the start; the band refuses it every other call.
- **The lanes' coordinators** (`agents/coordinator.md`, background agents on opus, effort high) each serve one
  lane: they read `lanes.sh pickup` (which also prints the topic's page, where its notes are and the state of each
  PR the goal and the notes' TODO link, read from gh, with a merged or closed one flagged), do the goal's
  bookkeeping, brief its workers, verify what returns and end with `idle`. They never launch an agent: inside an
  agent the Agent tool would block them until the child ends.
- **The workers** (`agents/worker.md`, background agents on sonnet to implement or for a read-only look-up or an
  approved push or merge, opus to plan or look into code, Fable 5.2 for a plan across units, as the lane's `SPAWN`
  line asks; `agents/reviewer.md`,
  Fable 5.2 at medium effort, for a review) each read one brief from `briefs/` under the logs folder
  and report once. Their description, `W<n> <lane>`, takes their
  result back to their lane; `.agents.tsv` beside the logs lists them, rewritten by the relaying session's band.

## Lanes

A lane is one open goal, plus `general` (words no goal covers: new work, status) and `day` (the pickup and the
commands). `lanes.sh route` picks a message's lane with no model: the one open topic the words name by title,
ticket id or PR; a `/coordinator:` command is `day`'s. A message that names none goes to `pick-lane.sh`: a small
model (haiku, a few seconds) reads it beside each open goal's latest reply (`lanes.sh latest`) and names every goal
it answers, or `general`. A message for two goals is filed in both lanes, each told the other with `Also sent to:`.
When the model is unsure, a dialog offers its goals (three at most) and always "Not a goal", and takes several
clicks; clicked away, its picks stand. Only when the model fails does the message go to the goal picked on the band, else `general`. The
message is filed in `<logs>/.lanes/<lane>/inbox/` before anything else happens, so a reload or a dead coordinator
loses nothing.

The band then reaches the lane's coordinator, each message by one channel only: the running one gets it at its
next tool round; one that ended under four minutes ago, with under eight messages behind it, is resumed while its
cache is warm; otherwise a fresh one starts with the messages in its first prompt. A running coordinator the band
cannot reach is retried, never joined by a second one. A coordinator's turn end marks done what it read before
its last request; what came later waits for the turn the engine resumes it for, and goes back to the inbox after
30 seconds without one. One stopped or failed gives back all it was sent, and its lane starts afresh; a message
given back a third time is dropped to the lane's `done/` as `.failed`, so it cannot restart its lane forever. One
running 15 minutes without a tool call is stopped. After a reload, a message left with an agent no lane runs is
settled by that agent's end. `day` runs alone: it starts once no other lane runs, holds the
others while it runs, and the held inboxes drain after it; a worker's result reaches `day` while it runs.
`/coordinator:end`, typed alone or after other words, holds every other lane from the moment it is filed: a lane
mid-turn finishes it, nothing new starts, no worker launches (its SPAWN comes back `SPAWN FAILED`), and after the
close the inboxes stay held until the next `/coordinator:start`. Every message from then on carries `Day: ending
since HH:MM` or `Day: closed at HH:MM`, and what you type is answered `→ <lane>, held.` with that line.

What keeps two coordinators off one goal: one delivery at a time per lane in the band, each lane claimed as running
before the band's next await; the `agent.spawn` guard, which refuses a model any coordinator but the day lane at
the start, and that only while no other lane runs, and any worker; the band's own spawns are the only others.
After `/coordinator:start` every lane is held until the model launches the day lane or its turn ends.

What keeps lanes from losing each other's changes: goals.sh, topics.sh and lanes.sh take one write lock
(`.lanes/.write.lock`) for every write, taken over only when its holder's process is gone and released only by its
owner, and the numbers lanes share (briefs, tasks, questions) come from `lanes.sh`.

What keeps a lane to its goal: the band exports `ORCHESTRATOR_LANE` for each shell line of a lane's coordinator and
of its workers, and the scripts refuse a write to another goal, naming the `lanes.sh send` that hands it to that
lane instead. A coordinator may not set that variable itself, nor write the files only the scripts write (the
`.tsv` files, `.lanes/`).

## The daily log

The coordinator writes one Markdown log per day, `YYYY-MM-DD.md` in the logs folder, from
`assets/log-template.md`. Its Current state (goals, running agents, queue, questions
for you, decisions) is rewritten at each event, and each task is appended below it. A new session, or the next day,
resumes from Current state alone. Lanes add Tasks entries and decisions through `lanes.sh` under the write lock;
only the day lane edits the log by hand. The goals live beside it, in `YYYY-MM-DD.goals.tsv`
([Goals](records.md#goals)).

On start, the coordinator removes worktrees that are clean, pushed and unused and whose PR is merged, or, with no
PR, whose branch has commits of its own that are all in origin's default branch (work pushed straight to main). A
fresh worktree with no commit of its own stays. It never deletes branches. The worktrees it makes live at
`<repo>/.wt-<ticket id>` and are kept out of `git status`. A repo a plugin of the session runs from (this one, when
`CLAUDE_CODE_PLUGIN_DIRS` loads it from your clone) gets them next to it instead, at `<repo>-wt/<ticket id>`:
auto mode refuses every edit inside the folder a plugin runs from. The `-wt` folder goes with its last worktree. The
start also lists what the last Current state left under Next (each becomes a goal or is dropped out loud), Carry
over rows waiting on you whose task has no goal yet (each becomes one), lines in
it or in a build manifest that name today's or tomorrow's date (the reply opens with them), goals waiting on someone
for two working days, and merged PRs whose `Deploy steps` nobody has confirmed ran (with `gh`).
