---
name: switch
description: >-
  Switch the local stack to a long-running feature (a build): its worktrees serve the dev-server port and
  the service containers, main checkouts untouched; the reply carries the login link, email and password
  per persona. --park restores the compose stack. No argument: what is live and which builds exist.
disable-model-invocation: true
argument-hint: "[<build> | --park]"
---

## Relay mode

The mode here is `${user_config.mode}`; in `shared` mode, skip this section.

The band files this in the day lane, which runs once no other lane does. No text of your own; a `REPLY`
that arrives while you are busy is your whole answer, word for word.

## Shared mode

The mode here is `${user_config.mode}`. In `relay` mode, skip this section. In `shared` mode no lanes run and
this session does the command itself:

1. Read `${CLAUDE_PLUGIN_ROOT}/assets/session-rules.md` if you have not this session.
2. `bash ${CLAUDE_PLUGIN_ROOT}/scripts/additions.sh "${user_config.logs}" switch`: the file it prints, if any, binds like this
   text.
3. Follow `${CLAUDE_PLUGIN_ROOT}/skills/switch/coordinator.md` yourself, with these values:
   - `<root>` = `${CLAUDE_PLUGIN_ROOT}`
   - `<workspace>` = `"${user_config.workspace}"`
   - `<logs>` = `"${user_config.logs}"`
   - `<log>` = today's log from the band's `Logs:` line
4. Where it says to write your thread and send `REPLY`, answer in chat. Where it says `ASK`, use AskUserQuestion.
   Where it says a worker runs a step (`SPAWN`), run that step yourself. Where it says to end with `idle` or
   `closed`, end your answer instead.
