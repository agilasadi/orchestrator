---
name: stop
description: >-
  Stop every lane coordinator and worker now, without closing the session. Each lane then waits until you write to
  it, and /coordinator:start starts them all. The band answers it at once, with no model turn.
disable-model-invocation: true
---

The band answers this itself. If you, the model, are reached for it, the band could not answer: stop every background
agent this session runs with TaskStop, then say in one line how many you stopped, and nothing else.
