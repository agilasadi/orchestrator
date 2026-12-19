# Developing the plugin

Clone the repository and load the band and skills from that folder instead of an installed copy:

```bash
git clone https://github.com/agilasadi/orchestrator.git ~/code/orchestrator
claude --plugin-dir ~/code/orchestrator
```

For every session, including the ones the desktop app or VS Code starts, add the folder to `CLAUDE_CODE_PLUGIN_DIRS` in
the `env` block of `~/.claude/settings.json`, as an absolute path. A folder loaded this way:

- replaces an installed `coordinator` silently; `claude plugin list` still shows the installed one enabled.
- reloads the band when a file is saved, and writes the types `tsc` needs to `.claude-plugin/types/`, ignored by git.
- loads the skills too, as `/coordinator:<name>`.
- reads its options from `pluginConfigs` under `coordinator` in your settings, the rows `/config` shows.

```bash
claude plugin validate . && claude plugin test . && bash tests/scripts.sh && npx -y -p typescript@5.6.3 tsc -p .
```

```text
.claude-plugin/plugin.json       the plugin's manifest and its two options
.claude-plugin/marketplace.json  makes the repository a marketplace of this one plugin
hooks/register.tsx               the band
hooks/pressable-text.tsx         clickable text for the desktop app
hooks/*.ts                       parsing, formatting and the logs folder, each with its test
tests/                           what the band draws on each surface; the scripts
types/index.d.ts                 the goal type and the band's state
agents/                          coordinator.md (a lane's coordinator) and worker.md, their rules the bodies
skills/                          per command, a front SKILL.md and the day lane's coordinator.md; tell runs in other
                                 sessions
scripts/                         the start, lanes, goals, topics, worktree, build-switch, inbox, additions, close,
                                 causes and references-folder scripts; look.sh, a worker's screenshot of a page
                                 (chrome-headless-shell, no window or Dock icon); lock.sh and lane-scope.sh, which
                                 they source
assets/log-template.md           the daily log's template
assets/ref-templates/            the ref-file templates by kind, copied to the logs folder's templates/
assets/builds-README.md          the build manifest's shape, for the builds folder
INSTALL.md                       setup steps, written for the agent that runs them
```
