# Builds

A build is a long-running feature the local stack can be switched to: one git worktree per repo it touches.
`switch-build.sh` (also `/coordinator:switch`) makes a build live in about a minute: each repo with a compose container
gets a throwaway `<container>-<id>` container run from the worktree with the same image, env, mounts and network
aliases while the compose container stops; the repo with a `dev` script serves the dev-server port from its
worktree. Main checkouts are never touched. One build is live at a time; the local database is shared, so a
build's migrations and seeders stay applied for the next one. `switch-build.sh --park` restores the compose stack.

One file per build, `<name>.md` in the builds folder (`builds/` under the logs folder, or `ORCHESTRATOR_BUILDS`),
`<name>` the kebab-case working name (`orders-v2`). The script reads only the two fenced blocks and echoes the
`## After switch` bullets; everything else is for people.

- First line: `# <Working name> · <subtitle> (<ticket id>)`.
- ```` ```build ````: one line per repo, `<repo folder>  <worktree folder>`, two or more spaces between
  (`web-app  .wt-abc123xyz`). The worktree folder starts with `.wt-`. A worktree that does not exist is skipped
  with the command to make it (`worktree.sh`, or `git worktree add` when several branches carry the id). `#`
  comments are allowed; a `TODO` inside the block stops the script. A monorepo (`services.json` at its root) is
  one line too (`platform  .wt-abc123xyz`): it switches every unit the branch changes, as its
  `tools/ci/affected.py` decides, each unit's container running the worktree's unit folder and its `packages/`.
  A changed unit with no local container is listed and left alone.
- `## After switch`: migrations, seeders and other commands the switch needs, one bullet each with the exact
  `docker exec <container>-<id> …` line. The script prints them under "Needs your go-ahead" and never runs them.
  A bullet starting with `ran <date>` is history and is printed separately. Everything applied stays applied for
  later builds, so record it here.
- ```` ```personas ````: one line per user type, `<role>  <email>  <password>  <company or note>`, two or more
  spaces between; `-` as the password means none (the note is printed instead). The script prints each as a bold
  role line and three fenced blocks: the login URL (`http://localhost:<port><login path>`), the email, the
  password.
- `## Demo`: the click path per persona, in product words.

````markdown
# Orders v2 · bulk export (abc123xyz)

Ticket https://example.com/tickets/abc123xyz · branch `feature/abc123xyz-bulk-export` in both repos.

```build
web-app         .wt-abc123xyz
orders-service  .wt-abc123xyz
```

## After switch (your go-ahead; the script lists these, never runs them)
- `docker exec orders-abc123xyz php artisan migrate --force`
- ran 2026-10-20 (shared database): the `ExportFormatSeeder` seeder

```personas
Admin     admin@example.test     password  back office
Customer  customer@example.test  password  Example Ltd
```

## Demo
- Admin: Orders → Export → pick a date range → Download
````

## Checking a persona's login: `probe.sh`

An optional executable `probe.sh` beside the manifests is run once per persona as `probe.sh <email>` and prints one
line, which the script shows after `login:` on the role line: `ok`, `missing`, or why the login would fail (`sso
only`, `blocked: unverified`). Without it every persona reads `unchecked`. Keep it read-only and under a few
seconds; the script takes its last output line.

```bash
#!/usr/bin/env bash
# probe.sh <email>: ok | missing | why the login would fail
docker exec db psql -tA -U app -d app \
  -c "select case when count(*) = 0 then 'missing' else 'ok' end from users where email = '$1'"
```

## Knobs

| Variable                   | Default         | Holds                                                           |
|----------------------------|-----------------|-----------------------------------------------------------------|
| `ORCHESTRATOR_BUILDS`      | `<logs>/builds` | the manifests and `probe.sh`                                    |
| `SWITCH_BUILD_PORT`        | `3000`          | the dev-server port                                             |
| `SWITCH_BUILD_LOGIN_PATH`  | `/login`        | the page the script waits for, and prints per persona           |
| `SWITCH_BUILD_GATEWAY`     | empty           | a container that resolves the service aliases and reaches their |
|                            |                 | health path; empty skips both checks                            |
| `SWITCH_BUILD_HEALTH_PATH` | `/health`       | the health path checked through the gateway                     |

Local passwords only (users in the local database). Never a shared environment's users, never a real secret. The
orchestrator log and tickets never quote this file's passwords; keep the builds folder out of git.
