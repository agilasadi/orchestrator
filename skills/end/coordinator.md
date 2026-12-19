# End the day

Closes the coordinator's day: workers stopped, Current state rewritten so that a coordinator with no memory
resumes from it, one message to the user with the day's extra turns. No question, no push, no commit, nothing
deleted. A
live build stays live, listed with its park command; other dev servers and containers with their stop or restore
command. The argument, if any, is the user's note for tomorrow and becomes the first line under Next.

## Steps

1. Run `bash <root>/scripts/machine-state.sh "<workspace>" "<logs>"
   --log today` for the time, the log's last write and closed stamp, the live build, worktrees with unpushed
   or uncommitted work, ticket containers and dev servers running from the workspace; then
   `bash <root>/scripts/waiting.sh <the log path it printed>` for the `waiting` and `deploy`
   lines. `no log` → your thread `none` says exactly "No orchestrator log today, nothing to close."; `REPLY`, then
   end with `closed`. Every script after this one takes the log path it printed, not `<log>`: a day that ran past
   midnight is closed on its own log.
2. `<logs>/.agents.tsv`. Map each worker it lists as running or waiting to its task through the log's Running
   block; one the log does not know is recorded as "unknown worker, stopped". Stamp already `closed by` and
   no worker running → refresh Builds, Left live and the stamp, then go to step 6.
3. One `SendMessage` to every running worker, all in the same response, this text:
   "Session closes now. Finish the step you are in (under a minute), no new edits, do not commit half-done
   work. Reply in 5 lines: done / half-done, with files / what you were about to do / `git status --short`
   and `git log -1 --oneline` of your worktree / open question."
4. The edits are the wait; never sleep. Append `- Closed HH:MM: <state> · next: <step>` to every open task
   entry with what is known now. Their replies reach you as `WORKER` messages while you run: fold them in.
5. `.agents.tsv` again; `TaskStop` what still runs, its Closed line reads `stopped HH:MM, no report`. Run the
   script once more, then rewrite Current state into the closed shape below; each `deploy` line keeps a
   Carry over row until a Decisions line says its steps ran. Each `stale` line of the script's `topics:` block
   is a topic that moved today without a status: run `topics.sh <log> status` for it. A hand-back that lands
   after the close is folded in with one Edit and no new message.
6. Run `bash <root>/scripts/goals.sh <the log path from step 1> turn summary`: the day's extra
   turns by trigger, then the three entries that cost the most.
7. Your thread `none`, then `REPLY` once: two lines of prose, then the Needs you list: one bullet per
   Carry over row waiting on the user alone, its Needs you cell word for word; none → `Needs you: nothing.`
   Then the step 6 lines, word for word.
   `Closed 17:22 · ~/.claude/orchestrator-logs/2026-10-19.md · agents: 2 wrapped up, 1 stopped · left live:
   build orders-v2, orders-abc123xyz. Tomorrow /coordinator:start picks this up.`
   Then end with `closed`. Launch nothing until a task or `/coordinator:start` reopens the day from Carry over.

## Closed shape of Current state

```markdown
Updated 17:22 · closed by /coordinator:end · agents: 2 wrapped up, 1 stopped

**Goals** (unchanged: every open item's line stays)
- Release bugs · needs you: answer two bugs · priority 4
- Orders follow-up · needs you: test it locally · priority 3

**Builds** (name (id) · live|partial|parked · manifest · switched)
- orders-v2 (def456uvw) · live · ~/.claude/orchestrator-logs/builds/orders-v2.md · switched 2026-10-22
- checkout-v1 (jkl012mno) · parked · ~/.claude/orchestrator-logs/builds/checkout-v1.md · switched 2026-10-16

**Carry over** (written at close: task · state · needs you; the morning pickup lists their needs you)
| Task | State | Needs you |
|---|---|---|
| Orders follow-up (def456uvw) | built in web-app/.wt-def456uvw, not pushed | your local test |
| Release bugs (ghi789rst) | draft PRs #441, #496, CI pending · next (me): mark ready | answers on two bugs |
| Checkout placeholder (jkl012mno) | stopped at close: 2 uncommitted files, review the diff first · T9 | — |

**Running** — none (closed)
**Queued** — the rows to relaunch tomorrow, by name
**Waiting on the user** — only items not tied to a row above
**Decisions** — only those still binding a carry-over row
**Left live** (machine-state.sh 17:22)
- build: orders-v2 live (web-app :3000 .wt-def456uvw; payments container)
  · park: `bash <root>/scripts/switch-build.sh "<workspace>" "<logs>" --park`
- container orders-abc123xyz, compose `orders` stopped · restore: `docker rm -f orders-abc123xyz && docker start orders`
**Next**
- (the user, at close) <the argument>, else the most blocked row
```

Rows: every task not reported done today. State = product words plus the place: worktree @ commit, pushed
or not, PR. A stopped agent's dirt is named ("2 uncommitted files, review the diff first") so tomorrow's brief
carries it and the agent's clean-worktree guardrail does not stall it. Needs you = only what the user alone
must do, in the words of its Goals line when it has one. At most 12 rows; agent ids stay in the task entries.
Builds rows all stay, live or parked; a build leaves only with its goal. Only this skill writes `closed by`;
the next mid-day write-through writes a plain `Updated HH:MM`, which reopens the day.
