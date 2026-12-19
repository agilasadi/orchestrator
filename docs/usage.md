# Using the coordinator

Open a session in your workspace and run `/coordinator:start`. The band appears there once the day has goals.
When that turn ends the band names the session for its start, `Day · Fri 21 Nov 19:35`, through `/rename`; if the
session refuses, a toast gives the line to type. Started from the desktop app's Code tab, the session also goes
into the sidebar group `orchestrator`, made when missing.

In shared mode no command is needed to start: the day's first prompt in any session picks the day up
([Shared mode](how-it-works.md#shared-mode)).

`/coordinator:handoff` leaves the workers running; they report to the session that launched them, so keep it open
until they have. Neither it nor `/coordinator:end` pushes, commits or deletes anything. The session takes your
message the moment you send it; the answer comes when its lane has something for you.
`/coordinator:tell` files its entry in the day's inbox, `YYYY-MM-DD-inbox.md` in the logs folder, and messages the
coordinator session when one runs, found by the `[ref]` on today's log's `Session:` line, else its name, else the
`Day · <date>` title the band gave it. The band sends it to the lane of the goal its first line names (ticket id or
working name), else `general`, never `day`, and that lane folds it into its goal and topic page. With no coordinator
running it waits in the inbox; the next start folds it, from an earlier day's inbox too.

## The band

The band draws in three places:

| Surface     | Copy a goal      | Pick a goal |
|-------------|------------------|-------------|
| Terminal    | ⿻ button         | ○ button    |
| VS Code     | ⿻ button         | ○ button    |
| Desktop app | click its reason | click its ○ |

In the desktop app a goal without a reason has nothing to click, so it cannot be copied; one whose reason holds links
gets a ⿻ button, so a click on a link opens it. Other surfaces are untested.

In the band:

- Click a goal's name to open its link; the name says what that is when the URL does (`PR #97: Monorepo`). An
  id in its reason opens that.
- ⿻ copies the goal as `name · state: reason · link`, so you can mention it in chat. It reads `copied` for two
  seconds.
- ○ picks a goal: it goes on the top line and takes the highest priority, so the pick outlives the session.
- ▾ expands the band; ▴ collapses it.
- The band has no close button: it stays while the day has goals. `/coordinator:off` turns it off everywhere.
- `agent` opens the agent working on that goal, while it runs. Where the surface refuses to open it, the button
  reads `can't open` for two seconds, then goes for that agent; the reason is logged with the band's faults.

Goals leave the band through the conversation: tell the coordinator one is done, or let it finish one; it checks
before dropping it.

### What the band does

- Shows only in the coordinator session: the one that last ran `/coordinator:start`. It hides while you type a `/`
  command, and while the day has no goals. VS Code does not tell the mod what you type, so there the band
  checks the prompt every 0.3 seconds while it has goals to show.
- Re-reads the goals file every five seconds.
- Starts collapsed to one line that names what's in progress: `2 need you · 1 waiting · in progress: Docs site`.
- A running goal whose agent has finished, or that names none, shows `No agent`; the next prompt in the coordinator
  session names it, so its lane sets it. An agent the list leaves out (an agent's own foreground look-up) is trusted
  while a lane runs.
- A running goal nothing has happened on for 30 minutes (no turn, step or tool call by its lane's coordinator or
  workers, whatever they wait on) shows `Stalled since HH:MM` and counts as `1 stalled` on the top line. Any
  activity on it clears the mark. A goal first seen running after a reload counts from then. Relay mode only.
- Expanded, it lists up to six goals by priority, highest first, whatever their state; then in the order added. A
  pick moves its goal to the top at once. Past six it adds `+N more in the log`; a press on it lists every goal,
  and `show less` at the end goes back to six.
- The list's last two rows: `Active topics` opens `topics.md` and `Releases` opens `releases.md`, both in the
  references folder, each through its `open` button. Past six goals they show only once every goal is listed.
- Each goal takes one line: its reason runs to the row's edge and ends there in an ellipsis. In the terminal it is cut
  to the band's columns, a link in it kept whole or left out.
- A picked goal's reason leads the top line, collapsed or not: whole, its links live, never cut. Its name and the
  counts follow while they fit and give way first; in the terminal each shows whole or not at all. The name stays
  on the goal's own row.
- Each goal gets an `open` button beside its copy button, and on the top line while picked: its ref, else its topic's
  page. One press opens the file: in VS Code in the editor that runs the extension (VS Code or Cursor), in the
  terminal and the desktop app in your default text editor (`open -t`; `xdg-open` off macOS). The band opens only a
  file that lands inside the references folder once every symbolic link is resolved; otherwise, or when no editor
  opens it, the button says `can't open` for two seconds and the fault log says why.
- If the desktop app's clickable text fails to draw, the band falls back to ⿻ buttons and logs why to
  `.coordinator-faults.log` in the logs folder. Its first fault carries over the lines of
  `.coordinator-goals-faults.log`, the plugin's log under its earlier name.
- Draws nothing about the coordinator's replies. Your next prompt carries `Last reply:` to the model instead when
  the coordinator's last reply broke a rule: a thread's prose past the cap (`Leads speed: 458 of 400 prose
  characters`, each thread on its own; the closing lines, headings, commands, links, paths and quoted lines left
  out), a missing `Needs you` or `Next:` line in a reply of three lines or more, a draft left "above". The
  session's own words are never checked.
  `ORCHESTRATOR_REPLY_CAP` sets the cap, 400 when unset; `0` checks no length. The same prompt writes a `band`
  entry to the extra-turn log through `goals.sh turn add`; a refusal goes to the fault log.
- Holds the session to relaying, but while sloppy ([Sloppy mode](#sloppy-mode)). In the coordinator session, a call
  of the main loop passes only when it is
  AskUserQuestion, ListAgents, TaskStop, ToolSearch, a SendMessage to no lane, the desktop app's calls that file
  this session alone under `orchestrator` (`get_session` and `move_sessions` of `"self"`, `list_groups`,
  `create_group` of that name), or the day lane's launch after `/coordinator:start`; every other call is refused.
  A lane coordinator may not call Agent, message another lane's agents or edit the daily log (the day lane may);
  every shell line of its runs with its lane. It messages its own worker by id, `W<n>` or `W<n> <lane>`; one that
  ended the band wakes itself, memory intact, since the resume that SendMessage starts is refused like a launch;
  the band keeps the workers it launched, so one the engine no longer lists is still found.
  Workers' calls are never guarded. A lane coordinator's own
  bookkeeping (the plugin's scripts run alone, `date`, and reads or writes in the logs, builds or references folder
  or in `ORCHESTRATOR_OWN_PATHS`, files or folders separated by `:`) is allowed where the permission mode would
  ask, since no skill grant covers an agent. `ORCHESTRATOR_OWN_CALLS`, `ORCHESTRATOR_OWN_TOOLS` and
  `ORCHESTRATOR_OWN_COMMANDS` are no longer read.
- Marks the threads you have seen: `goals.sh shown <session>` when it pastes a reply that is what `goals.sh reply`
  printed while your prompt is empty, and `goals.sh seen <session>` with each message you send from the prompt, a
  phone or Slack, never a scheduled or plugin prompt, and only once today's log is open. Each prompt's origin, and
  a refusal, go to the fault log.
- Drops what has nothing for you: a lane's turn ends (`idle`, `closed`, or any other words: its hand-back is for
  its files) and any agent's notification whose report arrived as that agent's own message.

## The pick and the Next line

Each prompt you send in the coordinator session carries `Picked goal: <name>`, or `none`, `Priorities: <name> <n> ·
…`, every goal highest first, and `Lane: <lane>` to its lane ([Lanes](how-it-works.md#lanes) says how it is
chosen), plus `Also sent to: <lanes>` when the same words went to other lanes too. A pick
gives its goal the highest priority, alone; that is the pick the band draws, so it outlives the session. The band
prints every reply with `goals.sh reply --picked <picked goal>`, whose `Next:` names the picked goal when it needs
you; otherwise the first other goal in band order that needs you, else the first other. Only your click moves the
pick; the `Next:` line never does.


## Turning it off

`/coordinator:off` turns the coordinator off in every session at once, and it stays off after a restart, until
`/coordinator:on`. The band answers both itself, with no model turn. While off:

- no session shows the band;
- your messages go to the model with no goals, priorities or rules lines beside them;
- the relay stops: messages are no longer routed to lanes, and no tool or agent guard runs;
- the plugin's scripts no longer run without a permission prompt;
- goals, topics and the daily log stay as they are, untouched.

Other open sessions follow within five seconds. `/coordinator:on` brings the band back from your next message.
To remove the plugin, uninstall it with `/plugin`.

## Sloppy mode

`/coordinator:sloppy` in the relay session puts that session to direct work, for an incident or one feature, without
opening another session. The band answers it with no model turn. Until you run it again:

- what you type goes to the session's model, as in a session without the plugin, with the picked goal and the
  priorities beside it and the rules in `assets/sloppy-rules.md`; the plugin's own commands go on as ever;
- the lanes keep running: workers launch and their results reach their lanes, but each lane's reply and question
  waits, counted on the status line under the prompt (`Sloppy since 10:42 · 1 reply, 1 question waiting`);
- the model may use any tool and subagent, but launches no lane or worker, messages no lane, and writes no file only
  the scripts write, nor the daily log or a topic's page, by hand.

Running it again takes one model turn: the session tells each goal it worked on what was done, decided and left open
(`lanes.sh send`), and prints the replies that waited. When that turn ends the band relays again and opens the
questions that waited; a turn you cut short keeps sloppy on. A restart, `/coordinator:off`, or another session taking
the relay with `/coordinator:start` ends it without the write-back. Shared mode has no sloppy mode: every session
there already works directly.
