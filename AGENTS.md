# Agent notes for orchestrator

## Design log

The design log lives at `docs/design-log/DESIGN_LOG.md`, newest entry at the top. It records only three
things, and code comments follow the same limit:

- an alternative you rejected, and why
- a constraint from outside the code that code cannot check (Claude Code's plugin and hook runtime, zsh,
  GitHub, the user's setup), with its source
- an invariant no test or assertion can check, and what breaks if it is violated

No summary of what changed, no follow-ups, no history: the commit message and the code hold those.

Before you add a line, ask of it: could a test or an assertion fail when this breaks? If yes, write that
test in the same change (`hooks/*.test.ts`, `tests/*.test.ts` or `tests/scripts.sh`) and no line, even when
an outside rule sets it. The test's name carries the source. A script's refusal, a hook's output shape, a file
a script writes: all checkable.

Code and tests show what the system does, not why. A test checks an invariant along the paths it runs,
and the invariant has to hold along every path that writes that state, the one someone adds in three months
too. So enforce it where every write passes, whatever wrote the data: the one script that writes a file and
its refusal, the band's guard. Log the invariant when no such place exists, or when a path stays outside it.

When a change produced at least one of the three, prepend an entry:

```
### [YYYY-MM-DD] Title
**Rejected:** Option, because reason.
**Constraint:** What it forces. Source: Claude Code | zsh | GitHub | user.
**Invariant:** What must stay true. Breaks: what happens if it does not.
**Files:** `path/one`, `path/two`
```

- Omit a line that has nothing. Repeat a line for a second item of the same kind.
- A change with none of the three gets no entry and is still done.
- Delete a line once a test or assertion covers it.
- List only the most relevant files (1–4).
