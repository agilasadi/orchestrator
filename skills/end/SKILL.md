---
name: end
description: >-
  End the coordinator's day: the coordinator agent stops its workers, closes today's log so the next
  /coordinator:start picks up from it, and says so once with the day's extra turns. Asks nothing; pushes
  and deletes nothing.
disable-model-invocation: true
argument-hint: "[note for tomorrow]"
---

## Relay mode

The mode here is `${user_config.mode}`; in `shared` mode, skip this section.

The band files this in the day lane, which runs once no other lane does. From then on it holds every other
lane and starts no worker until the next /coordinator:start. No text of your own; a `REPLY` that arrives while
you are busy is your whole answer, word for word.

## Shared mode

The mode here is `${user_config.mode}`. In `relay` mode, skip this section. In `shared` mode no lanes run and
this session does the command itself:

1. Read `${CLAUDE_PLUGIN_ROOT}/assets/session-rules.md` if you have not this session.
2. `bash ${CLAUDE_PLUGIN_ROOT}/scripts/additions.sh "${user_config.logs}" end`: the file it prints, if any, binds like this
   text.
3. Follow `${CLAUDE_PLUGIN_ROOT}/skills/end/coordinator.md` yourself, with these values:
   - `<root>` = `${CLAUDE_PLUGIN_ROOT}`
   - `<workspace>` = `"${user_config.workspace}"`
   - `<logs>` = `"${user_config.logs}"`
   - `<log>` = today's log from the band's `Logs:` line
4. Where it says to write your thread and send `REPLY`, answer in chat. Where it says `ASK`, use AskUserQuestion.
   Where it says a worker runs a step (`SPAWN`), run that step yourself. Where it says to end with `idle` or
   `closed`, end your answer instead.
5. Only this session's own background agents are stopped. Other sessions keep working: name their running goals
   in Carry over. Skip the steps that read `<logs>/.agents.tsv`, and the `SendMessage` to workers. Keep the
   extra-turn summary (step 6).
6. Last, `bash <root>/scripts/day-claim.sh "<logs>" close <id>`, with `<id>` from the band's `session:<id>` line.
   The next `/coordinator:start`, in any session, reopens the day.
