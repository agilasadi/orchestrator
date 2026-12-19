---
name: causes
description: >-
  Fold the new entries of the extra-turn log into its cause summary: the causes that keep costing you
  turns, ranked, the top three each with a proposed rule change naming the file it would change.
  Incremental; runs only when you ask; applies nothing.
disable-model-invocation: true
---

## Relay mode

The mode here is `${user_config.mode}`; in `shared` mode, skip this section.

The band files this in the day lane, which runs once no other lane does. No text of your own; a `REPLY`
that arrives while you are busy is your whole answer, word for word.

## Shared mode

The mode here is `${user_config.mode}`. In `relay` mode, skip this section. In `shared` mode no lanes run and
this session does the command itself:

1. Read `${CLAUDE_PLUGIN_ROOT}/assets/session-rules.md` if you have not this session.
2. `bash ${CLAUDE_PLUGIN_ROOT}/scripts/additions.sh "${user_config.logs}" causes`: the file it prints, if any, binds like this
   text.
3. Follow `${CLAUDE_PLUGIN_ROOT}/skills/causes/coordinator.md` yourself, with these values:
   - `<root>` = `${CLAUDE_PLUGIN_ROOT}`
   - `<workspace>` = `"${user_config.workspace}"`
   - `<logs>` = `"${user_config.logs}"`
   - `<log>` = today's log from the band's `Logs:` line
4. Where it says to write your thread and send `REPLY`, answer in chat. Where it says `ASK`, use AskUserQuestion.
   Where it says a worker runs a step (`SPAWN`), run that step yourself. Where it says to end with `idle` or
   `closed`, end your answer instead.
