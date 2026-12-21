# Design log

Newest entries at the top. Entries record only rejected alternatives, outside constraints and uncheckable
invariants; format in `AGENTS.md`, Design log.

### [2026-12-21] Workers build on sonnet; coordinators stay on opus
**Rejected:** Sonnet on the lane coordinators, because a coordinator's mistake, such as settling what it should have
asked, reaches the user with nothing in between, while a build first passes a fresh reviewer and, in the user's setup,
the pre-push review and CI.
**Constraint:** Cache reads cost the same on opus 5.5 and sonnet 5.5 ($0.20 per MTok) and are about half a builder's
bill, so the switch saves about a quarter of it ($342 of $1,290 over 24 days). Source: user, from the session
transcripts.
**Files:** `agents/coordinator.md`

### [2026-12-17] Every question passes one shape check
**Rejected:** A model judging whether a question starts from what the reader knows and places each word where it
happens, because the user asked for a deterministic check; those points stay in the drafting rule.
**Rejected:** "row", "table", "list", "id" and "flag" as the work's own words, because the reader sees them on
screen ("blank rows", "Unique ID").
**Files:** `scripts/question-shape.sh`, `hooks/register.tsx`, `scripts/topics.sh`

### [2026-12-16] A tell finds the day session by its [ref]
**Rejected:** `tell.sh` filing the entry straight into the goal lane's inbox, which the band polls, because with no
coordinator running it would wait in both inboxes and be folded twice at the next start.
**Constraint:** SendMessage takes a session's name as ListAgents lists it, `<name> [ref]`, and a ref resolves only
when read from a listing. Source: Claude Code (SendMessage tool).
**Invariant:** The `Session:` line holds the name from before the band's `/rename Day · …` at the end of the start
turn, so the tell skill matches its ListAgents row by `[ref]`, then name, then the `day title:` tell.sh prints, which
must start the title `hooks/session-title.ts` gives. Breaks: tells reach no one, as on 16 Dec.
**Files:** `scripts/tell.sh`, `skills/tell/SKILL.md`, `scripts/lanes.sh`, `scripts/open-log.sh`

### [2026-12-15] What the user does next is a list of the page
**Rejected:** Drawing "What you do next" from the notes' `**Next:**` line, because the page is written from the tsv
files only when they change, so a notes edit would leave it stale; the notes' line stays the coordinator's.
**Files:** `scripts/topics.sh`, `scripts/goals.sh`, `agents/coordinator.md`

### [2026-12-14] A message's records go out in one turn
**Constraint:** Each model turn rereads the lane's context: on 14 Dec the lanes took 469 turns at about 133k tokens
each, and about 300 of their 550 calls were records (thread, goal, decision, task, topic, notes) none of which reads
another's result. Source: the session transcripts.
**Files:** `agents/coordinator.md`

### [2026-12-14] Fable is named by its full id
**Constraint:** The `fable` alias resolved to `claude-fable-5-1` in Claude Code 2.1.326 (W622's transcript, 14 Dec),
though Fable 5.2 shipped on 9 Nov at a lower price ($8/$40 per MTok against $10/$50). Source: Anthropic's Fable 5.2
announcement.
**Files:** `agents/reviewer.md`, `agents/coordinator.md`, `hooks/lanes.ts`

### [2026-12-14] The builder plans; a reviewer type runs fable at medium effort
**Rejected:** A fable plan before every change that is not mechanical, because on 14 Dec 07:40–11:05 the plans cost
more than the builds they planned (one change: plan $5.7, build $3.9, review $4.7; a one-bug fix's plan $12.5) and
the morning cost about 2.5 times one before 12 Dec: the planner and the opus builder each read the same code, and
the two models share no cache. Source: user, from the session transcripts.
**Constraint:** `$.agent.spawn` takes no effort (engine types, `AgentSpawnArgs`), so a medium-effort review needs an
agent type of its own. This reverses the 12 Dec rejection: every worker check now takes `WORKER_TYPES`, and
`.agents.tsv` readers key on the `W<n> <lane>` description, not the type.
**Files:** `agents/reviewer.md`, `agents/coordinator.md`, `hooks/relay-guard.ts`, `hooks/lanes.ts`, `hooks/register.tsx`

### [2026-12-12] Fable plans and reviews; coordinators stay on opus
**Rejected:** Fable on the lane coordinators, because they took 30% of a week's usage and workers 36% (work
laptop, 5–12 Dec 2026), and the plan already runs out each week: fable at twice opus's price would add about 30
points. Source: user.
**Rejected:** A planner and a reviewer agent type of their own, because every worker check (the launch guard,
`laneOfWorker`, `.agents.tsv`) keys on the `worker` type and the `W<n> <lane>` description; the model comes from the
SPAWN line instead.
**Files:** `agents/coordinator.md`, `agents/worker.md`

### [2026-12-12] The relay session can work directly for a while
**Rejected:** Shared mode for one session, because the relay session then stops pumping its lanes' inboxes, its
lanes' and workers' messages reach the model unfiled, and its lane agents lose their guards.
**Rejected:** Pasting the replies that waited when sloppy ends by the band, because the band answers only a turn's
first step and the turn that ends sloppy is the model's write-back; the model prints them, as a busy relay does.
**Files:** `hooks/register.tsx`, `hooks/relay-guard.ts`, `assets/sloppy-rules.md`

### [2026-12-11] A message that names no goal can go to several goals
**Rejected:** One goal per message, because the user answers two goals' replies in one message; the model lists
every goal it speaks to, and the unsure dialog takes several clicks. Each lane gets the words whole with an
`Also sent to:` line, rather than only its part: splitting a message is the model guessing again.
**Rejected:** `general` beside a goal, because `general` means no goal covers it; the script drops it there.
**Files:** `scripts/pick-lane.sh`, `hooks/register.tsx`, `hooks/lanes.ts`, `agents/coordinator.md`

### [2026-12-10] A topic's page is the user's; the coordinator's notes are a file of their own
**Rejected:** One more template or instruction for the single topic file, because five corrections from 10 to 17 Nov
were each answered that way and the file still took 135 agent edits in nine days: a lane's coordinator starts from
the files alone, so the one file it may write becomes its memory, whoever it was meant for.
**Rejected:** Sections with an owner inside one file, the user's lists above and the coordinator's below, because
who may write which part would again be an instruction, and the file the user opens would stay mostly not theirs.
**Rejected:** The page as its own store, read back and edited in place so the user could change it by hand, because
a shell write by an agent would then look the same as the user's edit; the lists live in `pages.tsv` and a page
changed by hand is copied beside the notes before it is written again.
**Rejected:** Holding the notes to the shape of a file the user opens, as the topic file was, because the shape was
for the user's eyes and its refusals cost the coordinator turns on a file only it reads.
**Constraint:** The band's `tool.call` sees an agent's Edit and Write with their path, and a shell line only as
text, so a redirect into a page passes the guard; the sum of each page in `pages-written.tsv` is what catches it.
Source: Claude Code.
**Invariant:** A topic's page is written by `write_page` in topics.sh and nothing else. Breaks: a second writer
leaves a page whose sum is not the one kept, and the next command of that topic copies it aside as changed by hand
and writes the page again without it.
**Files:** `scripts/topics.sh`, `hooks/relay-guard.ts`, `agents/coordinator.md`

### [2026-12-09] /coordinator:stop stops every agent and keeps the session
**Rejected:** Closing the session as the way to stop runaway work, which the user did, because it loses every
worker for good: a new session cannot resume an agent of another session ("No transcript found", 62 faults from
24 Nov to 9 Dec).
**Rejected:** Releasing every lane on the user's next message, because that message is about one goal and the
other lanes would start again on what he stopped; each lane waits for a message of its own instead.
**Files:** `hooks/register.tsx`, `hooks/lanes.ts`, `skills/stop/SKILL.md`, `agents/coordinator.md`

### [2026-12-07] An approved outward step goes to a fresh worker
**Rejected:** Relaying the user's go as a SendMessage follow-up to the worker that built the change, because its
brief said the push was not authorised: on 7 Dec two such pushes were refused twice each and the goal became "run
the push yourself"; a fresh worker whose brief quoted the go pushed at once.
**Constraint:** Claude Code's auto-mode permission check weighs a worker's outward step against its brief, not a
later message from another agent. Source: Claude Code.
**Files:** `agents/coordinator.md`

### [2026-12-02] A message that names no goal goes where a model reads it
**Rejected:** The goal picked on the band as the lane of a message naming none, because the user answers the reply
they read last: on 2 Dec six follow-ups to other goals' replies went to the picked goal, which answered them as its
own. Telling the model the picked goal brought the same fault back (it sent 4 of 6 trial messages there).
**Rejected:** The goal whose reply printed last, with no model, because a change of subject without a name lands
in the wrong lane; the user chose the model, and a question when it is unsure.
**Constraint:** `claude -p --bare` reads only an API key, and the user's Claude Code signs in by account; the call
runs in an empty folder with `--setting-sources project` instead, so no plugin (this band included), hook or
memory loads. Source: Claude Code 2.1.326.
**Files:** `scripts/pick-lane.sh`, `scripts/lanes.sh`, `hooks/register.tsx`

### [2026-11-30] A lane's message carries REPLY, SPAWN and ASK in any order
**Rejected:** Telling the coordinator to send one signal per message, because it combined ASK, SPAWN and REPLY in
one hand-back anyway (30 Nov), and the band dropped all three; the band reads every signal line instead.
**Rejected:** Asking a reply's questions while the delivery is answered, because the dialog then opens before the
reply prints and the user picks without its context; they wait for the main turn's end.
**Files:** `hooks/lanes.ts`, `hooks/register.tsx`
