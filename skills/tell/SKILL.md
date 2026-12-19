---
name: tell
description: >-
  Report what this session did to the day's coordinator session: one fixed-shape entry in today's inbox
  in the logs folder and, when the coordinator is running, the same entry sent to it, so the user no
  longer pastes reports between sessions. Run in any session but the coordinator's, optionally with a
  one-line note.
disable-model-invocation: true
argument-hint: "[one-line note]"
allowed-tools:
  - Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/additions.sh *)
  - Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/tell.sh *)
---

# Tell the coordinator

The user runs `/coordinator:start` all day in one session and works in others beside it. The coordinator
learns about work done here only when told. This command files one entry in today's inbox and, when the
coordinator is running, messages it the same entry; the coordinator folds it into its log as a Tasks entry
and a Goals line, so write every field the way that log reads: product words, one line each, paths never
contents, no secrets, passwords or customer personal data.

In shared mode (the mode here is `${user_config.mode}`), the coordinator is the day session: the session that
picked the day up, named on today's log's `Session:` line, which `tell.sh` reads. Each shared session also records
its own work itself (the band's rules), so this command is for a session that did not.

First run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/additions.sh "${user_config.logs}" tell`: the file it prints, if
any, is the user's own part of this command and binds like this text.

## Steps

1. Your session name: `ToolSearch "select:ListAgents,SendMessage"`, then `ListAgents`; the line
   `This session is <name> [ref]` holds it.
2. The working name of what was done: the ticket's two-to-four-word name with the id in parentheses;
   no ticket, the name alone. The note given with the invocation goes into the field it is about,
   usually `Result` or `Needs you`.
3. The entry, these six lines in this order, nothing else:
   - `- Asked:` the user's words for the task
   - `- Result:` the outcome with its evidence and who ran it ("2007 passed (agent run)")
   - `- Changed:` repo · worktree · branch · commit subject · pushed or not; nothing changed: "nothing"
   - `- Needs you:` the one thing only the user can do, with the link they act on, or "nothing"
   - `- Waiting on:` the person and what for, or "none"
   - `- Next:` what this session does next, or "done"
4. File it, the entry on stdin:

   ```bash
   bash ${CLAUDE_PLUGIN_ROOT}/scripts/tell.sh "${user_config.logs}" <session> "<working name> (<id>)" <<'EOF'
   - Asked: …
   - Result: …
   - Changed: …
   - Needs you: …
   - Waiting on: …
   - Next: …
   EOF
   ```

   It appends the entry under `## HH:MM · <session> · <working name> (<id>)` and prints `inbox: <path>`,
   then `coordinator: <name> [ref]` or `coordinator: none`, then `day title: Day · <Wed 16 Dec>` while the day is
   open.
5. Find the day session in step 1's `ListAgents` rows: by the `[ref]` of `coordinator:` when it has one (the
   band renames the session after the start), else by its name, else the one row whose name starts with the
   `day title:` value. Found: `SendMessage({to: "<that row's name> [ref]", message})`, the `[ref]` only when the
   row shows one, the message being one self-contained first line `<working name> (<id>): <Result in ten words>`, then
   `From <session> · in today's inbox at HH:MM`, then the six entry lines unchanged. The band routes it by that
   first line to the goal it names, whose lane folds it into the goal and its page. Not found, or no
   `day title:` printed: send nothing; the entry waits in the inbox for the next start.
6. Reply in one line: `Told coordinator <name>: <working name> (<id>), inbox HH:MM.` or
   `Coordinator not running; the entry waits in today's inbox (<path>).`

## Judgment

- One task, one entry. A follow-up on the same task is a new entry, never an edit: the inbox is
  append-only and the coordinator matches entries on their headings.
- Ask the user nothing. A field you cannot fill reads "unknown"; a thin entry on time beats a complete
  one they have to paste themselves.
- Never read or write the coordinator's log (`<date>.md`); it has one writer.
