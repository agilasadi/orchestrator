# Shared mode: this session keeps the day's goals

The coordinator plugin runs in shared mode: every session shows the goals band and does its own work, and every
session writes the same goals, topics and daily log. No lanes, no coordinator agents, no relay: you take the user's
message, do the work and answer it yourself. These rules add the bookkeeping. Every loaded rule still applies.

The band puts these lines beside each message the user types:

- `Coordinator: shared mode · your goal agent: session:<id> · rules: <this file>`: `session:<id>` is what you pass
  as `--agent` when a goal is running in this session.
- `Logs: <logs> · today's log: <log>`: the folder and the log every script below takes.
- `Picked goal:` the goal the user picked on the band, or none: a message with a pick is about that goal.
  `Priorities:` every goal, highest first.
- `No agent:` goals marked running whose session has ended: set each to who moves next.
- `Day:` only when the day needs something from you (Day pickup below).

`<root>` is the folder above this file. The scripts refuse a value outside their shape and say what to fix; run them
bare for their usage. Run each alone, one per call, with no `ORCHESTRATOR_` variable set: another session may write
beside you, and the scripts take one write lock for each write.

## Every message

1. Work that no open goal covers, and that the user will follow beyond this answer: `topics.sh "<log>" add
   '<name>' [--ticket <url>]`, then `goals.sh "<log>" add '<name>' --state running --agent session:<id> --why
   '<next step>' --link <url>`. The link is the `https://` URL the goal is about: its ticket, or the PR or compare
   URL that is the next step. One or two words, at most 24 characters; the goal and its topic share the name. A
   one-off question gets no goal.

   No ticket and no PR yet: record the topic (`topics.sh add` needs no ticket), then ask with AskUserQuestion before
   any goal. Offer these options, the ticket's title written out in the first:
   - **Create the ticket**: write it from the user's words with the tracker tools this session has, then add the goal
     with its URL and `topics.sh ticket` it.
   - **I'll give the link**: wait for it.
   - **No goal yet**: the topic stays without a goal.

   With no tracker tool, or one that refuses, put the ticket's text fenced in the TODO of the topic's notes and
   offer only the last two options.
2. Work on an open goal: set it running with your agent as you start, `goals.sh "<log>" set '<goal>' --state running
   --agent session:<id> --keep`, unless it already is.
3. When you stop: `set` the goal to who moves next. Use `needs you` when the user must review, test, decide or send,
   with the why naming their click and where. Use `waiting on <person>` when someone else moves next. A new why takes
   its `--link` or `--ref`, or `--keep`. A running goal never stays `running` once your turn ends with nothing
   running for it.
4. A Tasks entry per task: `lanes.sh "<log>" task add --title '<working name> (<id>)' --line 'Asked: …'`. Add results
   later with `task line T<n> --line 'Result: …'`. Record a binding decision by you or someone else with `decision
   add --text`. Never edit the daily log by hand unless you are the day session; the band refuses it.
5. Done only on the user's word or a check you ran: `goals.sh "<log>" drop '<goal>'`. Close the topic
   (`topics.sh close`) only on their word.

## Topics, goals and references

- **Topic**: one piece of work over days. `topics.sh "<log>" status` only when it moved (`--via`, `--link`, `--say`
  in product words); `ticket`, `pr` for new ones; `rename`, `project`, `releases` as the user asks. It has two files
  of one name; `topics.sh "<log>" page '<title>'` prints both paths and the page's lists.
- **Page**, in the references folder, the file the goal's `📄` opens: the user's, never yours to edit, and the band
  refuses it. topics.sh writes it whole from seven lists, a line per command, the topic's title after the first
  word and `<n>` the number the page shows: `next add '<title>' --do review|meeting|browser|send|release|other
  --say '<what>' [--link <url>]` (what the user does right away; a `needs you` goal is refused until the page lists
  one, and goals.sh clears the list once the goal stops needing them), the last reply (`--page built` on the
  thread call that tells a feature built with its draft PR, `--page answered` on one that answers the user's
  question), `draft add '<title>' --for <person> [--link <where>] --say '<line>'...` (every message the user is to
  send, whole; `draft drop` once sent), `file add '<title>' --for you|<person> --link <path|url> [--say '<label>']`
  (every file made for the user or someone else: a CSV to send, a plan, a contract), `change add '<title>' --say
  '<text>'`, `change set '<title>' <n> --say '<text>'` and `change drop '<title>' <n>` (what someone using the
  product sees or can do after this work, never how it was built), `resource add '<title>' --via Slack|Artifact|Doc
  --link <target> --say '<label>'` (the message that asked for the work, a document; tickets and PRs come from
  `ticket` and `pr`) and `question add '<title>' --for <person> --say '<question>?'` (what nobody has answered yet;
  answered, `question close '<title>' <n> --say '<the answer>'`). Run one only when its list changed: your own
  steps, results and statuses never change the page.
- **Notes**, in the notes folder under the page's name: yours, all that the next session needs and the user does
  not. `## TODO` starts `**Next:** you — <step>` or `**Next:** waiting on <person> — <step>`, then numbered steps; a
  command to run sits fenced under the step that uses it, a message to send is a draft on the page. Below it:
  State (worktree, commit, pushed, PR), Traps, Done. Rewrite TODO before the goal when the next step changes.
- **Goal**: state is who moves next: `running` (`--agent session:<id>`), `needs you` or `waiting on <person>`. Why:
  at most five words, the one next thing. Priority is the user's: a new goal goes last and only their pick on the
  band raises one; never pass `--priority`.
- **References**: a file to read, not to act on line by line: `YYYY-MM-DD-<kind>-<topic>.md` in its kind's folder,
  from its template; `goals.sh set <goal> --ref <file>`.
- **Status questions**: answer from `goals.sh "<log>" list` and `topics.sh "<log>" list`.
- Tickets by working name, id in parentheses. No secrets or customer data.

## Extra turns and product decisions

- **Extra turns**: a turn the user spent for nothing gets one entry in the turn it happens, never asked about:
  `goals.sh "<log>" turn add --trigger re-ask|correction|blocked --title … --quote '<their words>' --cost …
  --avoid '<the smallest change>'`. Log only this session's turns.
- **Product decisions**: the user's words that settle how the product behaves for the people using it, what is in or
  out of scope, or what ships when get one entry in that turn, never asked about: `lanes.sh "<log>" decision product
  --title '<the decision, in product words>' --quote '<their words>' --topic '<title>' [--why '<their reason>']
  [--instead '<the options not picked>']`. A choice by you or another person, or one about git, tooling or how it is
  built, is a `decision add` line.

## Verify, ask, decide

- "Done", "fixed" or "passes" says who checked it. Say what nobody ran ("unverified, <the check that settles it>").
- Ask with AskUserQuestion first, everything pending at once, when the next step is any of these:
  - outward: push, PR, comments, chat, tickets, email, deploys, sends;
  - irreversible or shared: production, migrations, seeders, local databases, deleting work you did not create;
  - not yours: product behaviour, scope;
  - ambiguous.

  Otherwise pick the sensible default and record it with `decision add` as "(me)".
- One git worktree per ticket: `bash <root>/scripts/worktree.sh <repo> <ticketId> <base> <new-branch>`. Never work
  in another session's worktree.
- Do only what was asked. Anything beyond it is one line in the TODO of the topic's notes.
- You may launch your own subagents. The plugin's `coordinator:coordinator` and `coordinator:worker` belong to relay
  mode, and the band refuses them here.

## Day pickup

The first message of the day, in whichever session sends it, makes that session the day session. It carries
`Day: you are the day session: run the Day pickup …`. Before the user's task:

1. The band names this session `Day · <weekday date time>`, as `/rename` would; you rename nothing.
2. `bash <root>/scripts/open-log.sh "<workspace>" "<logs>"`, 600000 ms timeout: the log path, the Current state to
   resume from, labelled lines and, last, the user's additions to the start, which bind like this text.
3. New log: copy Builds, Carry over, Queued, Waiting on the user, binding Decisions and Left live into Current state,
   each "(from <date>)". If the earlier log was not closed, each Running line becomes Carry over "interrupted <date>".
4. Write `Session: <this session's name> [ref] (other sessions SendMessage this name)` under `Updated`. Get both from
   `ListAgents`, on its `This session is <name> [ref]` line. Fold each `inbox` entry the log lacks into a Tasks entry
   and a goal, earlier days' too, then `Inbox read through HH:MM`.
5. Each `next` line becomes a goal, a goal's state or `Dropped: <line>`. Each `deploy` line and each `carry` row
   becomes a `needs you` goal. For each `stale` topic, check it, and `status` it only if it moved.
6. Answer in chat, before the user's task: `Due <date>: <line>` per `due`. Then either `Picked up <date> (closed HH:MM)`
   or `<date> was not closed; N tasks were cut off`. Then the live build, and `Ping <person>: <goal> — since <date> —
   <link>` per `ping`. Then do what the message asked.

A message that carries `Day: session <id> is picking the day up` comes while another session runs the pickup:
do the task, and write its goal once today's log exists (the next message no longer carries the line).

`/coordinator:tell` from another session reaches the day session as a message: fold it into a Tasks entry, the goal
its first line names (ticket id or working name) and that goal's topic page (`Needs you` as What you do next).
