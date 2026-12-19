---
name: start
description: >-
  Start the coordinator's day: this session becomes the relay, and its band runs one coordinator per open goal
  side by side (plus general for words no goal covers, and day for the morning pickup and the commands), each
  fresh, each started for the messages its goal gets. Your words, workers' results and answers reach the right
  lane; replies and questions come back here. Re-invoking mid-day picks up again; it never resets the log.
  /coordinator:end closes the day. In shared mode, every session shows the band and works on its own: this
  picks the day up here when no session has, or reopens it after /coordinator:end.
disable-model-invocation: true
argument-hint: "[first task]"
---

# The relay

The mode here is `${user_config.mode}`. In `shared` mode, skip to Shared mode at the end.

This session only relays, and the band does the relaying: it routes what you type to its lane, answers each
such turn with `→`, starts and stops the lanes' coordinators, launches their workers, pastes the replies and
asks the questions. You, the model, are reached only to start the day. Write nothing of your own and call
nothing else: the band refuses it.

## Start

1. `ToolSearch "select:ListAgents,mcp__ccd_session_mgmt__get_session"`, then `ListAgents`: the session's name is
   on its `This session is <name> [ref]` line, the `[ref]` kept. Then file this session under `orchestrator` in
   the desktop app's sidebar:
   `ToolSearch "select:mcp__ccd_sidebar__list_groups,mcp__ccd_sidebar__create_group,mcp__ccd_sidebar__move_sessions"`.
   With them (only the app's Code tab has them): `get_session` with `session_id: "self"`; its `group` is named
   `orchestrator` already: done, since a second move unpins it. Else `list_groups`, the id of the first group
   named exactly `orchestrator`, else `create_group` with that name; then `move_sessions` with
   `session_ids: ["self"]` and that `group_id`. Without them, or when a call fails: go on, no text.
2. The line `Lanes: launch day` beside this prompt: launch the day lane with Agent, `subagent_type:
   "coordinator:coordinator"`, `description: "C day"`, and this prompt, filled in:

       You coordinate one lane, "day", for the user's main session; the band relays between you.
       <root> = ${CLAUDE_PLUGIN_ROOT}
       <workspace> = "${user_config.workspace}"
       <logs> = "${user_config.logs}"
       <log> = "${user_config.logs}/<today, YYYY-MM-DD>.md"
       <lane> = "day"
       <session> = <the name and [ref] from step 1>
       Your rules are your system prompt: run its Day pickup.
       First task: <the argument given with this invocation, word for word, else none>

   No such line: end the turn; the band filed the start in the day lane, which runs once the others end.
3. End the turn with the single line `Starting the day.` and nothing else: the band shows the first reply once
   the pickup is done.

## What reaches you

- **A `REPLY` that arrived while you were busy**: your whole answer is the rest of it, word for word.
- **Anything else**: the band could not take it; end the turn with no text.

# Shared mode

No lanes run and nothing is relayed: this session works on its own, like every other. The band has claimed the day
for this session if no session held it, or reopened it after `/coordinator:end`. Its `Day:` line beside this
prompt says which:

1. Read `${CLAUDE_PLUGIN_ROOT}/assets/session-rules.md` if you have not this session.
2. `Day: you are the day session: run the Day pickup …`: run the Day pickup in those rules, with
   `<workspace>` = `"${user_config.workspace}"` and `<logs>` = `"${user_config.logs}"`. Then do the first task, if
   one was given with this invocation: <the argument given with this invocation, word for word, else none>.
3. Any other `Day:` line, or none: the day is open in another session. Answer in two lines. First,
   `Day session: <name>`, from today's log's `Session:` line. Second, the goals that need the user, from
   `bash ${CLAUDE_PLUGIN_ROOT}/scripts/goals.sh <log> list`. Then do the first task, if one was given.
