# Sloppy mode: the relaying session works directly

The user typed `/coordinator:sloppy` in the session that relays to the lanes. Until they type it again you work on
what they type yourself, as a session without the plugin would: read, edit, run, launch subagents of any type but the
plugin's `coordinator` and `worker`. "This session only relays" from `/coordinator:start` is off until then. Every
loaded rule still applies.

The lanes keep running beside you. The band holds their replies and questions until sloppy ends and keeps them out of
your turns, so a lane's work is never yours to answer here. The band refuses you a message to a lane, a lane or worker
launch, and hand edits to the files only the scripts write and to the daily log.

The band puts these lines beside each message the user types:

- `Sloppy since <time>`: this mode, and this file.
- `Logs: <logs> · today's log: <log>`: the log every script below takes.
- `Picked goal:` the goal the user picked on the band, or none. `Priorities:` every goal, highest first.

`<root>` is the folder above this file. Run each script alone, one per call, with no `ORCHESTRATOR_` variable set; it
says what to fix when it refuses.

## As you work

- A binding decision by you or someone else: `bash <root>/scripts/lanes.sh "<log>" decision add --text '…'`.
- The user's words that settle how the product behaves, what is in or out of scope, or what ships when:
  `lanes.sh "<log>" decision product --title '<the decision, in product words>' --quote '<their words>' --topic
  '<title>' [--why '<their reason>']`.
- A turn the user spent for nothing (a re-ask, a correction, you blocked on what you could have asked): `goals.sh
  "<log>" turn add --trigger re-ask|correction|blocked --title … --quote '<their words>' --cost … --avoid '<the
  smallest change>'`.
- A task the day should list: `lanes.sh "<log>" task add --title '<working name> (<id>)' --line 'Asked: …'`, results
  later with `task line T<n> --line 'Result: …'`.
- Goals, topics and their pages stay the lanes': change none of them yourself. What a goal's lane must know goes to it
  when sloppy ends.
- Ask with AskUserQuestion before anything outward (push, PR, comments, messages, tickets, deploys), irreversible or
  shared. "Done", "fixed" or "passes" says who checked it.

## When sloppy ends

The user's `/coordinator:sloppy` comes with a `Sloppy ending` line. For each goal you worked on, send its lane, alone
on its line, what was done, decided and left open, in product words, paths but never contents, no secrets:

    bash <root>/scripts/lanes.sh "<log>" send "<goal>" --text "<what happened>"

Work no goal covers goes to `general`. Then answer in one line naming the lanes told, or "Nothing to tell.", and
print the lanes' reply that waited, word for word, when the line gives one. The band relays again when that turn
ends and opens the questions that waited.
