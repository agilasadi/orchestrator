# Causes of extra turns

Two files in the logs folder, two jobs; never merge them:

- `extra-turns.md`: one entry per turn the user spent for nothing, `## X-NNN | <date> — <title>`, append-only,
  written by `goals.sh turn add` (the coordinator, and the band for its `band` entries). Never edit it.
- `extra-turn-causes.md`: the causes, ranked. This command is its only writer.

## Steps

1. Run `bash <root>/scripts/causes.sh "<logs>"`. It prints both paths, the
   watermark (`processed-through: X-NNN` in the summary's header) and, whole, only the entries past it.
   `new: none` → your thread `none` holds the summary's top three as they stand, or "No extra turns logged
   yet."; `REPLY`, and stop.
2. Read the summary, if it exists. Never reread entries at or below the watermark.
3. Place each new entry:
   - The same change would have prevented it as a listed cause → add its id to that cause's Evidence, its
     turns to Turns, its trigger to the trigger counts, its date to Last seen.
   - Nothing fits → a new cause.
4. Rank by turns, then by last seen, latest first. A cause enters the top three only with two entries or more.
   Each of the top three carries `Proposed change:`, one line naming the file it changes: a skill or script of
   this plugin (`agents/coordinator.md`, `scripts/goals.sh`), a command's file in the additions folder, or the
   user's memory or rule file. A cause whose evidence recurs after such a change landed gets a mechanical
   check (a script refusal, a band warning, a test), never more prose.
5. Write the summary in the shape below, `processed-through` set to the last entry read and `last-run` to
   today.
6. Your thread `none`, then `REPLY`, holds the delta only: how many new entries, which causes they landed in,
   new causes, rank changes; then the top three, each with its turns and proposed change. Nothing is applied: a
   change is the user's to ask for.

## Shape

```markdown
# Extra-turn causes

processed-through: X-023 · last-run: 2026-10-26

## 1. Status answers leave out goals waiting on others
- Turns: 7 · last seen 2026-10-26 · re-ask 5, correction 2
- Evidence: X-003, X-009, X-011, X-017, X-020, X-022
- Proposed change: `goals.sh reply --status` on every status question · agents/coordinator.md

## 4. Agents launched without the QA login
- Turns: 2 · last seen 2026-10-24 · blocked 2
- Evidence: X-008, X-015
```

## Invariants

- Never drop an evidence id; merging two causes keeps the union of both lists.
- Each entry is evidence for exactly one cause.
- Missing or repeated numbers past the watermark: say so in the reply and cite the entry as `X-NNN@<date>`;
  never renumber the log.
- Regroup every entry from scratch only when the user asks for it.
