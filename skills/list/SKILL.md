---
name: list
description: >-
  List today's goals and open the goals band in this session. In shared mode the band answers it at once, with no
  model turn; in relay mode the day lane replies with the status table.
disable-model-invocation: true
---

The band answers this itself: the goals, highest priority first, and the band opened in this session. If you, the
model, are reached for it, the band could not answer: run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/goals.sh <today's log>
list` (today's log is on the band's `Logs:` line) and print its lines, nothing else.
