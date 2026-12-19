# Handoff

The lanes' coordinators start fresh for each burst of messages, so none of them fills up. The relaying main
session does, over a day; this moves the relay to a new session. Workers launched here report here until this
session closes, so the old one stays open until they have.

## Steps

1. Rewrite Current state as it stands, with the stamp `Updated HH:MM · handed off`. Running rows stay. Nothing is
   pushed, stopped or deleted.
2. Your thread `none`, `--re '<HH:MM> /coordinator:handoff'`: `Handed off at HH:MM. Run /coordinator:start in a
   new session.` and, from `<logs>/.agents.tsv`, either `Keep this one open until <the running workers, by goal>
   report.` or `This one can close now.` Then `REPLY`.
3. End with `idle`. The new session's `/coordinator:start` makes it the relay; its day lane reads the stamp and
   picks up in one line.
