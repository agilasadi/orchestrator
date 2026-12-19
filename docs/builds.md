# Builds

A build is a long-running feature the local stack can be switched to: one worktree per repo it touches, listed in
a manifest, `<name>.md` in the builds folder (`builds/` under the logs folder, or `ORCHESTRATOR_BUILDS`).
`/coordinator:switch <name>` makes it live: each repo with a compose container gets a throwaway `<container>-<id>` run
from the worktree with the same image, env, mounts and network aliases while the compose container stops, and the
repo with a `dev` script serves the dev-server port from its worktree. Main checkouts are never touched, and
migrations and seeders never run: the manifest's "After switch" commands are printed for your go-ahead.
`/coordinator:switch --park` restores the compose stack; with no argument it says what is live and which builds exist.
The coordinator keeps a Builds block in the log and switches only on your word.
[assets/builds-README.md](../assets/builds-README.md) gives the manifest's shape and the optional `probe.sh`, which
checks each persona's login. The script's knobs:

| Variable                   | Default         | Holds                                                           |
|----------------------------|-----------------|-----------------------------------------------------------------|
| `ORCHESTRATOR_BUILDS`      | `<logs>/builds` | the manifests and `probe.sh`                                    |
| `SWITCH_BUILD_PORT`        | `3000`          | the dev-server port                                             |
| `SWITCH_BUILD_LOGIN_PATH`  | `/login`        | the page the script waits for, and prints per persona           |
| `SWITCH_BUILD_GATEWAY`     | empty           | a container that resolves the service aliases and reaches their |
|                            |                 | health path; empty skips both checks                            |
| `SWITCH_BUILD_HEALTH_PATH` | `/health`       | the health path checked through the gateway                     |
| `SWITCH_BUILD_WARM_PATHS`  | `/ /login`      | the pages a dev server the script starts is warmed with: each   |
|                            |                 | page and the modules it imports are requested once, so the      |
|                            |                 | first click does not reload the page                            |
