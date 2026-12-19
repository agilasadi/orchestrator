---
name: handoff
description: >-
  Move the relay to a new session when this one has grown slow: the day lane stamps today's log and says
  which workers still report here; /coordinator:start in the new session picks up from the log. Does not
  close the day; /coordinator:end does. Asks, pushes and deletes nothing.
disable-model-invocation: true
---

## Relay mode

The mode here is `${user_config.mode}`; in `shared` mode, skip this section.

The band files this in the day lane, which runs once no other lane does. No text of your own; a `REPLY`
that arrives while you are busy is your whole answer, word for word.

## Shared mode

The mode here is `${user_config.mode}`. In `shared` mode there is no relay to move: answer with the single line
`Not used in shared mode: every session works on its own; open a new one whenever you like.` and nothing else.
