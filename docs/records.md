# What the coordinator records

## Goals

`scripts/goals.sh` is the only writer of the day's goals: `YYYY-MM-DD.goals.tsv` beside the log, which the band
reads, and the log's **Goals** lines, which it renders from that file after each change. The coordinator gives it
values only; a value outside the shape below is refused with one line saying what to fix, and nothing is written.

```bash
goals.sh <log> add 'Test leads' --state 'needs you' --why 'merge [#4991](https://…/pull/4991), Dave approved'
goals.sh <log> set 'Test leads' --state 'waiting on Dave' --why 're-review it' --link 'https://…/pull/4992'
goals.sh <log> set 'Leads follow-up' --why 'answer the questions' --ref '2026-10-26-leads-delivery-1-questions.md'
goals.sh <log> drop 'Test leads'
goals.sh <log> thread add|append|edit 'Test leads' --re '<HH:MM> <your words>' --say <line>... [--drop-unseen]
goals.sh <log> thread remove 'Test leads' [--drop-unseen] | thread list
goals.sh <log> reply [--picked <goal>] [--status]
goals.sh <log> turn add --trigger re-ask --title 'UAT status asked twice' --quote 'is UAT free yet?' \
  --cost 'the status answered again' --avoid 'status answers name UAT'
goals.sh <log> turn summary
goals.sh <log> list | render | closing [<picked goal>] | carry <earlier log> | import <log>
goals.sh <log> shown <session> | seen <session> | pick <goal>
```

| Field    | Shape                                                                                         |
|----------|-----------------------------------------------------------------------------------------------|
| name     | one or two words, at most 24 characters, unique in the day: the name of an open topic, written |
|          | the same ([Topics](#topics)); `add`, `set`, `carry` and `import` refuse a goal no topic is    |
|          | named for                                                                                     |
| state    | `running`, `needs you` or `waiting on <person>`: who moves next; `running` names its agent    |
| why      | one to five words, at most 40 characters as shown, so the band's top line draws it whole. It  |
|          | never repeats the goal's link, which the name carries; a markdown link in it,                 |
|          | `[#45](https://…)`, is a second thing to act on. `set` refuses a new why on an open goal      |
|          | unless `--link` or `--ref` gives the new step's, or `--keep` says both still lead to it.      |
|          | A why `add` or `set --why` writes is refused when it holds two steps: `;` or `then`, or a     |
|          | step verb after a comma, ` - `, `→` or `. ` that follows an earlier step verb (`Send Dave,`   |
|          | `push it`; `copy approved, merge it` and `merge #41, #42` are one step)                       |
| link     | the `https://` URL the goal is about: its ticket, or the PR when that is the next step. The   |
|          | band and the reply put it on the goal's name, led by what the URL says it is: `PR #97: <name>`, |
|          | `issue #8: <name>`, `compare: <name>`, a ticket's name alone. A why that repeats that number  |
|          | is refused; `carry` and `import` drop a why link that repeats the link                       |
| agent    | the agent on it now, or empty; `running` needs one, and `set` clears it when the state leaves |
|          | `running`                                                                                     |
| priority | a whole number, higher first. Only your pick in the band raises it (`pick`, the band's): the |
|          | goal takes the highest + 1. A new goal takes the lowest - 1, so it shows last; nothing else    |
|          | changes a number, and `add` and `set` refuse `--priority`. A `p1`, `p2` or `p3` from before is |
|          | numbered below every numbered goal, in the order the band showed them                        |
| from     | the day it was first carried from; only `carry` writes it                                     |
| ref      | the file the band's `open` opens: its topic's page, or one of its own you are to read,        |
|          | such as a report; a draft never, as it lives on the topic's page, nor steps, which live in   |
|          | the TODO of the topic's notes.                                                                |
|          | `--ref` takes a path in the references folder or an absolute one; `--ref ''`, or a topic's    |
|          | page, leaves the topic's. A ref that leads out of the folder, a symbolic link included, is    |
|          | refused. `set`, `carry` and `import` drop one whose file is gone, with a line saying so;      |
|          | `closing` and `reply` never read it. A `needs you` goal without a ref of its own is refused   |
|          | unless the TODO of its topic's notes reads `**Next:** you — <step>`, and one whose why names  |
|          | a send (message, DM, post, paste, send, reply, ask, tell, email, comment) unless its page     |
|          | holds a draft or that TODO a command, fenced under a step. A new ref is named                 |
|          | `YYYY-MM-DD-<kind>-<topic>.md`, its kind neither `draft` nor `steps`; `add` and `set` refuse  |
|          | one that breaks the ref-file shape ([Ref files](configuration.md#ref-files)) and list one     |
|          | they take under the files of the topic's page, for you                                        |

`closing` prints the closing lines, built from the goals alone: `**Needs you:**` and every goal that needs you as
`- [PR #97: <name>](<link>): <why> · [📄](<file>)` (the name linked to the goal's link and led by what it is, `📄`
linking the file the band opens by its absolute path, spaces as `%20`), or `Needs you: nothing.`; `Running:` and the
running goals' names, or `none.`; then
`Next: [<goal>](<link>) — <why>`, the picked goal when it needs you, else the first other in band order. A blank
line sets off each part, so Markdown draws `Running:` and `Next:` as lines of their own. With the same files and
the same arguments it prints the same bytes.

The start carries the earlier day's goals through `carry`, each keeping the day it was first carried from; from a
log written before goals.sh, it reads the Goals lines, as `import` does for a log's own. A running goal is never
carried or imported as running, as its agent ended with its session: it stays in the log without its agent, marked
refused. A line either cannot take stays in the log marked `refused: <why>` until `set` or `drop` fixes it, and
`closing` and `reply` refuse until then. No other command runs on a log whose Goals lines were never imported.

## The reply

The reply is a file, `YYYY-MM-DD.threads.tsv` beside the log: one thread per topic the conversation is on, and one,
`none`, for words no topic covers. `goals.sh thread` is its only writer. `add` starts a thread, `append` adds a part
under it, `edit` replaces it where it stands, `remove` takes it out, and none touches another thread. `edit` and
`remove` refuse a thread you have not seen as it stands unless `--drop-unseen` is given, so nothing leaves before
you read it. `add`, `append` and `edit` take `--re`, what the part answers: your words with their time,
`09:05 is Release 2 on UAT?`, cut at a word to about 100 characters, or the goal a worker's result moved (anything
else is refused); and `--say`, its lines. A line that is a heading, outside a fenced block, is refused: the reply
draws one per thread. `list` shows each thread, seen or not.

`reply` prints the reply, and which one is the script's call, read from the band's `.agents.tsv`:

| Agents, the coordinator's own row left out | The reply                                                            |
|--------------------------------------------|----------------------------------------------------------------------|
| one running, waiting or pending            | the threads you have not seen as they stand, then the closing lines; |
|                                            | refused when there are none                                          |
| none of those, or no file                  | every thread, then the closing lines                                 |

`--status` puts a table of every open goal first, then the threads you have not seen as they stand and the closing
lines, workers or not; with none unseen, it is the table and the closing lines. Threads
come in the order added, each under `### <topic>` (`### Other` for `none`), then each part: what it answers quoted,
then each line its own paragraph, a quote and a table whole, so one thread never runs into the next. A `📄` outside
code, then the path of a file that exists, absolute or in the references folder, backticked or bare (a bare one ends
at a space), prints as ``[📄](<file>) `<file>` ``: the icon opens the file, the path stays text to select. Any other
`📄` prints as written. `reply` writes what it printed to `YYYY-MM-DD.reply.md` beside the log, for the band to check
the reply against, and which thread versions it printed to `YYYY-MM-DD.replies.tsv`. A thread is seen once a reply
that carried it was shown (pasted whole while your prompt was empty) and you then sent a message in the same session;
one changed since is unseen again, and comes with the next reply. `carry` takes to the next day the threads of topics
still open and every one you have not seen, `none` and a closed topic's too, the time of what each answers stamped
with its day; one you had seen stays seen, so the next day's first reply does not reprint it. The rest stay behind,
named. A draft for someone else is printed in its thread when asked for, and lives on its topic's page; a `needs
you` goal whose why names a send is refused until the page holds it. A thread call with `--page built` (a feature
built, its draft PR open) or `--page answered` (your question, `--re` your words, answered) also writes its lines as
the topic's last reply on the page, and a thread the page refuses is not written.

## Topics

A topic is one piece of work you follow over days, such as a feature across its tickets and PRs, and its goal is the
same piece of work: one name on the band, in the replies, on `topics.md` and atop the topic's page, which the goal's
`open` shows unless the goal has a ref of its own. The coordinator records it the first time you bring it up, here
or through `/coordinator:tell`, and keeps it until you say it is done. `scripts/topics.sh` is its only writer:
`topics.tsv`, `pages.tsv`, `projects.tsv`, `releases.tsv` and `release-prs.tsv` in the logs folder hold the topics,
and after each change it writes these into the references folder, each only when its text changed, so a file's time
is the time its text last changed:

| File                                          | Holds                                                          |
|-----------------------------------------------|----------------------------------------------------------------|
| `topics.md`                                   | the open topics in the order recorded, each linked to its      |
|                                               | file, then its status; who writes it, last                     |
| `topics-archive.md`                           | the closed ones, the last closed first                         |
| `topics/YYYY-MM-DD-topic-<slug>.md`           | one topic's page, yours: its projects' links and title, then   |
|                                               | "What you do next", "Last reply", "Drafts to send", "Files",   |
|                                               | "Product changes", "Resources" and "Open questions", and one   |
|                                               | line linking the coordinator's notes. Written whole by the     |
|                                               | script: the one file its goal opens                            |
| `projects/YYYY-MM-DD-project-<slug>.md`       | a project's topics, linked; a project starts only on your word |
| `releases.md`                                 | your releases, each linked to its file, with the topics whose  |
|                                               | PRs its tag shipped                                            |
| `releases/YYYY-MM-DD-release-<repo>-<tag>.md` | one release: GitHub's "What's Changed" on top, a line per PR   |
|                                               | (`<title> by @author in #n`, linked) and the Full Changelog    |
|                                               | link, then the topics it shipped                               |

`topics.md`, the archive, each project's file and `releases.md` hold one line per item, its dates shown as `22 Oct`,
with the year when it is not the log's.

```bash
topics.sh <log> add 'Leads follow-up' --ticket https://app.clickup.com/t/1247bx08bwb
topics.sh <log> rename 'Leads follow-up' 'Lead alerts'
topics.sh <log> status 'Leads follow-up' --via 'Open PR' --link https://github.com/acme/web/pull/160 \
  --say 'prototype on UAT since 2 Nov, collecting feedback from vendors'
topics.sh <log> ticket|pr <title> <id or URL>
topics.sh <log> change add <title> --say <text> | change set <title> <n> --say <text> | change drop <title> <n>
topics.sh <log> resource add <title> --via Slack|Artifact|Doc --link <target> --say <label>
topics.sh <log> resource drop <title> <n>
topics.sh <log> question add <title> --for <person> --say <question>
topics.sh <log> question close <title> <n> --say <the answer> | question drop <title> <n>
topics.sh <log> next add <title> --do review|meeting|browser|send|release|other --say <text> [--link <url>]
topics.sh <log> next drop <title> <n> | next clear <title>
topics.sh <log> reply <title> --kind built|answered [--re '<HH:MM> <their words>'] --say <line>...
topics.sh <log> draft add <title> --for <person> [--link <url>] --say <line>... | draft drop <title> <n>
topics.sh <log> file add <title> --for <person> --link <path|url> [--say <label>] | file drop <title> <n>
topics.sh <log> page <title>
topics.sh <log> close|reopen <title>
topics.sh <log> project add <name> --about <line> | project link|unlink <name> <title>
topics.sh <log> list | check | releases <owner/repo> [--tag <tag>] | render
```

### The page and the notes

A topic has two files of one name. The page, in `topics/` of the references folder, is for you and holds seven
lists and nothing else:

````markdown
# Lead alerts

## What you do next

1. **Review the PR, then mark it ready**: Lead alert email · [web#160](https://github.com/acme/web/pull/160)
2. **Send the draft**: Ask Zoe whether accounts get it too

## Last reply

**Built**, 2 Nov · draft PR [web#160](https://github.com/acme/web/pull/160)

Vendors get the alert email once a lead passes their threshold.

## Drafts to send

1. **For Zoe** · [in Slack](https://acme.slack.com/archives/C1/p1)

```text
Zoe, should accounts get the lead alert email too?
```

## Files

1. [Lead alerts](../specs/2026-11-02-spec-lead-alerts.md) · Spec · for you
2. [Alert thresholds per vendor](../findings/2026-11-02-findings-thresholds.csv) · Findings · for Zoe

## Product changes

1. Vendors get an email when a lead's score passes their threshold.

## Resources

1. Ticket: [1247bx08bwb](https://app.clickup.com/t/1247bx08bwb)
2. PR: [web#160](https://github.com/acme/web/pull/160)
3. Slack: [the request](https://acme.slack.com/archives/C1/p1)

## Open questions

1. **Zoe**: Do accounts get the same email?

Recorded 2026-11-02 · written by topics.sh, only when a list above changes · [the coordinator's notes](…)
````

- `next` is what you do right away, by kind: `review` (the PR, then mark it ready; `--link` the PR), `meeting`
  (bring back its outcome), `browser` (check something; `--link` the page), `send` (a draft of the page, which it
  needs), `release` or `other`, then one line in product words. goals.sh refuses a goal that needs you while the
  page lists none, and clears the list once the goal no longer needs you or is dropped.
- The last reply is one, replaced by the next: `built` (its lines hold the draft PR's link) or `answered` (what you
  asked, then the answer), as the reply printed it. goals.sh writes it from `thread … --page`.
- `draft` is a message you send someone, whole: who gets it, where (`--link`), then its lines, at most 4,000
  characters; a fence line or a path on this machine is refused. `draft drop` takes it off once sent.
- `file` is a file made in this work for you or someone else: a file of a folder of the references folder (a bare
  name is found in its kind's folder), an absolute path to one elsewhere, or an https link, labelled by `--say` or
  else its title or name. A goal's ref lists itself here, for you.

- `change` is what someone using the product sees or can do after the work: one line, at most 240 characters. A
  line holding a commit, a worker's id, a path on this machine or a URL is refused.
- `resource add` lists a link you keep coming back to: `Slack` for the request or a thread, `Artifact`, `Doc` for any
  https page. Tickets and PRs come from `ticket` and `pr`, are listed first and stay; `resource drop` takes the
  number of a link after them. A ticket recorded as a bare id is linked in the form of the first
  ticket recorded with its URL.
- `question add` is what nobody has answered yet, with who answers it. `question close` takes the answer: the
  question leaves the page and stays, with its answer, in what `page` prints for the coordinator.
- A closed topic's page takes nothing new until the topic is reopened; a ticket or a PR recorded on it later still
  lists itself.

The notes, in `notes/` under the logs folder, are the coordinator's: who moves next and the steps (a command fenced
under its step), state, traps and done notes, started from the `topic` template. Nothing checks
their shape. `page <title>` prints both paths, the page's lists as numbered and the answered questions; a lane's
pickup prints it.

No agent edits a page: the band refuses an Edit or Write of one, and names the notes. What a page holds that the
script did not write is never lost. A topic's file from before pages is first copied as it is to
`work/before-pages/` under the logs folder; then every line below its title becomes the topic's notes, its relative
links led from where the file was, and the items under its `## Product changes` become the page's. That happens the
first time the start or a command of that topic runs, and is refused, the file untouched, when the copy fails or the
notes would not hold every line. A page changed by hand later is copied to `notes/<name>.by-hand-<day>-<time>.md`
before it is written again, and the command says so.

A title is the topic's short name: one or two words, at most 24 characters, as a goal's name. It changes only through
`rename`, which keeps the files, and a second topic of the same title, open or closed, is refused. A status reads
`<prefix> <YYYY-MM-DD>: <what moved>`, 60 to 100 characters as shown, its prefix a link to what moved the topic:
`PR`, `Open PR`, `ClickUp`, `Slack`, `Artifact`, `Doc`, or `Ref` for a file in the references folder. The
coordinator reads `list` at the start of each turn and writes a status only when the topic moved: a worker's
result, a PR, a message sent, a decision.

`check`, which the machine state runs at start and close, lists each open topic whose ticket the log names and
whose status is older than the log's day as `stale`, and each whose notes' `**Next:**` is yours.
`releases <owner/repo>`, which the start runs when `ORCHESTRATOR_RELEASE_REPO` names the repo, records the GitHub releases you published
there since the last one listed (the first time, those of the last 30 days), each with the topics that have a PR
merged into its tag and not into the release before it, and the PRs its release notes list under "What's Changed"
with their Full Changelog link (none there: the compare from the release listed before it); it reads them too for a
listed release whose notes were not read. `--tag` counts one listed release again, after a PR was recorded on a
topic. It reads GitHub through `gh`,
and records nothing without it.

## Extra turns

A turn you spend for nothing is one entry in `extra-turns.md` in the logs folder, numbered across days:

```markdown
## X-012 | 2026-10-26 — UAT status asked twice

- Trigger: re-ask — "is UAT free yet?"
- Cost: 1 turn — the status answered again
- Avoidable by: status answers name UAT
```

`goals.sh <log> turn add` is its only writer and refuses a trigger other than these four. The coordinator writes
an entry in the turn it happens, and never asks you about it:

| Trigger      | When                                                                                       |
|--------------|--------------------------------------------------------------------------------------------|
| `re-ask`     | you ask again, or rephrase, what its last reply was meant to answer                        |
| `correction` | you correct a reply; the task's `- Correction` line in the log stays as well               |
| `blocked`    | an agent comes back blocked on what you could have been asked at launch: a login, a choice |
| `band`       | the band flagged the last reply (`Last reply:`); the band writes these itself              |

`--turns` counts the turns one entry cost, 1 when not given. `turn summary` prints a day's turns by trigger and
the three entries that cost the most, in the order written among equals; `/coordinator:end` ends with it.
`/coordinator:causes` folds the entries past its watermark into `extra-turn-causes.md`, its only writer: the
causes ranked by turns, the top three, each seen twice or more, with a one-line proposed change naming the file
it changes. It runs only when you ask, and applies nothing.

## Product decisions

A product decision you make is one entry in `product-decisions.md` in the logs folder, or the file
`ORCHESTRATOR_PRODUCT_DECISIONS` names, numbered across days:

```markdown
## D-004 | 2026-11-11 — Rows reading 0 under "Action required" are hidden

- Topic: Requests email · https://app.clickup.com/t/86c0abcde
- Instead of: showing them with 0
- Said: "Hide them too"
```

A product decision settles how the product behaves for the people using it, what is in or out of scope, or what
ships when, in your words: a message, or your answer to a question it asked. The coordinator writes the entry in
the run you make it, and never asks you about it. A choice it made, one a ticket or another person made, or one
about git, tooling or how the code is built, stays a line in the day's Decisions only.
`lanes.sh <log> decision product` is the file's only writer: it refuses an entry without your words, takes the
topic and its tickets from the lane's goal, and adds the entry's line to the day's Decisions too.
