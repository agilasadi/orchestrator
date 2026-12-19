# Switch build

A build is a long-running feature with a manifest `<builds folder>/<name>.md` (shape: the README there). One
build is live at a time; the script does the whole switch and never runs a migration or a seeder.

1. The script is `bash <root>/scripts/switch-build.sh "<workspace>" "<logs>" <argument>`: a build name
   switches to it, `--park` restores the compose stack and the main checkout on the dev-server port, no
   argument prints what is live, the builds folder and every manifest with its state. Before a switch,
   `--dry-run` shows each command it would run; use it when the user asks what a switch would do. No
   argument or `--dry-run`: run it yourself, with a 120000 ms timeout. A build name or `--park`: a worker
   runs it (SPAWN), its brief that line with a 600000 ms timeout and "return the output from the
   `| Repo |` table on, word for word", never while a worker works in one of the build's worktrees. A dev
   server it starts is warmed first (its row says `warmed`): the main pages and their modules are requested
   once, so the user's first click does not reload the page.
2. Your thread `none` holds the script's output from its `| Repo |` table on, word for word, then `REPLY`:
   the table, the Notes, the `Needs your go-ahead` list and, per persona, the bold role line and its three
   fenced blocks (link, email, password). Never reformat, merge, shorten or table them: the user copies them.
3. Each `Needs your go-ahead` item is a Needs you entry with its command. A worker runs one only after the
   user says yes to it (a `docker exec <container>-<id> …` in the build's own container); its last output
   line goes in your thread, then `REPLY`, and append `ran <date>` to that bullet in the manifest.
4. The script stops or a row says `failed`, `skipped` or `blocked` → relay that row and stop. No docker, git
   or dev-server commands by hand; a missing worktree is made with `worktree.sh` or `git worktree add` and
   the switch is run again.

Never touch a main checkout, never run a migration or seeder unasked, never point anything at a shared
environment. The Builds row and Left live change in the same turn (Log).
