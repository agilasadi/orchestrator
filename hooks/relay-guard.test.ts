import { expect, test } from 'claude-code/testing'

import {
  isBookkeeping,
  isCoordinatorsOwn,
  laneDenial,
  ownPaths,
  pageDenial,
  relayDenial,
  sharedDenial,
  sloppyDenial,
  shellWords,
} from './relay-guard'

const HOME = '/home/me'
const LOGS = `${HOME}/logs`
const GOALS = `bash /plugin/scripts/goals.sh ${LOGS}/2026-10-26.md`
const OWN = ownPaths({
  logsDir: LOGS,
  home: HOME,
  builds: undefined,
  refs: '~/work/docs/refs/',
  paths: '~/work/docs/BOARD.md:~/work/docs/builds/:~/.agent/frustration-log.md',
})
const NOTHING_OWN = ownPaths({ logsDir: null, home: HOME, builds: undefined, refs: undefined, paths: undefined })
const NO_LANES = { laneAgents: [], canLaunchDay: false }
const LANES = { laneAgents: ['coord1'], canLaunchDay: false }
const AT_START = { laneAgents: [], canLaunchDay: true }
const PLUGIN = 'coordinator'
const DAY_LAUNCH = { tool: 'Agent', subagent_type: 'coordinator:coordinator', description: 'C day', prompt: 'go' }
const WORKER = { tool: 'Agent', subagent_type: 'coordinator:worker', description: 'W1 Orders', prompt: 'go' }
const read = (file_path: string) => isCoordinatorsOwn({ tool: 'Read', file_path }, OWN)

test('reads a shell line into the words bash passes on', () => {
  expect(shellWords(`bash goals.sh reply --say 'Dave'\\''s seeder; then UAT' --say "a \\"b\\" \\\`c\\\`"`)).toEqual({
    words: ['bash', 'goals.sh', 'reply', '--say', "Dave's seeder; then UAT", '--say', 'a "b" `c`'],
    isAlone: true,
  })
  expect(shellWords("bash goals.sh reply \\\n  --say $'one\\'s\\ntwo'")).toEqual({
    words: ['bash', 'goals.sh', 'reply', '--say', "one's\\ntwo"],
    isAlone: true,
  })
})

test('takes its scripts and the time as bookkeeping, whatever the quoted --say holds', () => {
  expect(isBookkeeping(`${GOALS} reply --say 'Dave'\\''s seeder; then UAT'`)).toBe(true)
  expect(isBookkeeping(`${GOALS} reply --say 'it'\\''s done\nnext line' --say '| Task | State |'`)).toBe(true)
  expect(isBookkeeping(`${GOALS} reply --say "Not pushed: \\\`git -C /work/orders push\\\`"`)).toBe(true)
  expect(isBookkeeping(`${GOALS} reply --say 'Not pushed: \`git -C /work/orders push\`'`)).toBe(true)
  expect(isBookkeeping('bash ~/.claude/skills/orchestrator/scripts/open-log.sh')).toBe(true)
  expect(isBookkeeping('date +%H:%M')).toBe(true)
})

test('takes no script chained, piped or redirected, or running a command of its own, as bookkeeping', () => {
  expect(isBookkeeping(`${GOALS} list; git -C /work/orders push`)).toBe(false)
  expect(isBookkeeping(`${GOALS} list && gh pr view 41`)).toBe(false)
  expect(isBookkeeping(`${GOALS} list | head -3`)).toBe(false)
  expect(isBookkeeping(`${GOALS} list > /tmp/goals.txt`)).toBe(false)
  expect(isBookkeeping(`${GOALS} list\ngh pr view 41`)).toBe(false)
  expect(isBookkeeping(`${GOALS} reply --say "$(gh pr view 41)"`)).toBe(false)
  expect(isBookkeeping(`${GOALS} reply --say "run \`gh pr view 41\` first"`)).toBe(false)
  expect(isBookkeeping(`${GOALS} reply --say 'never closed`)).toBe(false)
})

test('takes the scripts that do work, and any other command, as work', () => {
  expect(isBookkeeping('bash /plugin/scripts/worktree.sh orders 41 main feature/41')).toBe(false)
  expect(isBookkeeping('bash /plugin/scripts/switch-build.sh --park')).toBe(false)
  expect(isBookkeeping('git -C /work/orders log -1')).toBe(false)
})

test("takes the coordinator agent's bookkeeping and its own files as its own, nothing else", () => {
  expect(isCoordinatorsOwn({ tool: 'Bash', command: `${GOALS} list` }, OWN)).toBe(true)
  expect(isCoordinatorsOwn({ tool: 'Bash', command: 'git -C /work/orders log -1' }, OWN)).toBe(false)
  expect(isCoordinatorsOwn({ tool: 'Edit', file_path: `${LOGS}/2026-10-26.md`, old_string: 'a' }, OWN)).toBe(true)
  const refsFile = `${HOME}/work/docs/refs/2026-10-26-questions.md`
  expect(isCoordinatorsOwn({ tool: 'Write', file_path: refsFile }, OWN)).toBe(true)
  expect(read(`${HOME}/work/docs/BOARD.md`)).toBe(true)
  expect(read(`${HOME}/work/docs/builds/release-2.md`)).toBe(true)
  expect(read(`${HOME}/.agent/frustration-log.md`)).toBe(true)
  expect(read(`${HOME}/work/docs/BOARD.md.bak`)).toBe(false)
  expect(read(`${HOME}/logs-old/x.md`)).toBe(false)
  expect(isCoordinatorsOwn({ tool: 'Read', file_path: `${LOGS}/2026-10-26.md` }, NOTHING_OWN)).toBe(false)
  expect(isCoordinatorsOwn({ tool: 'WebFetch', url: 'https://example.com', prompt: 'x' }, OWN)).toBe(false)
})

test('lets the relaying session ask, list, stop and search, lanes or none', () => {
  for (const guard of [NO_LANES, LANES, AT_START]) {
    expect(relayDenial({ tool: 'AskUserQuestion', questions: [] }, PLUGIN, guard)).toBeNull()
    expect(relayDenial({ tool: 'ListAgents' }, PLUGIN, guard)).toBeNull()
    expect(relayDenial({ tool: 'TaskStop', task_id: 'coord1' }, PLUGIN, guard)).toBeNull()
    expect(relayDenial({ tool: 'ToolSearch', query: 'select:SendMessage' }, PLUGIN, guard)).toBeNull()
  }
})

test('refuses the relaying session a message to a lane, which the band delivers itself', () => {
  const told = 'the band delivers to the lanes itself: there is nothing to send'
  expect(relayDenial({ tool: 'SendMessage', to: 'coord1', message: 'USER 10:00' }, PLUGIN, LANES)).toBe(told)
  expect(relayDenial({ tool: 'SendMessage', to: 'C Orders', message: 'x' }, PLUGIN, NO_LANES)).toBe(told)
  expect(relayDenial({ tool: 'SendMessage', to: 'acme-2b', message: 'x' }, PLUGIN, LANES)).toBeNull()
  const sending = { ...LANES, bandSendsTo: ['coord1'] }
  expect(relayDenial({ tool: 'SendMessage', to: 'coord1', message: 'USER 10:00' }, PLUGIN, sending)).toBeNull()
})

test('lets the relaying session file itself under the sidebar group orchestrator', () => {
  const calls = [
    { tool: 'mcp__ccd_session_mgmt__get_session', session_id: 'self' },
    { tool: 'mcp__ccd_sidebar__list_groups' },
    { tool: 'mcp__ccd_sidebar__create_group', name: 'orchestrator' },
    { tool: 'mcp__ccd_sidebar__move_sessions', session_ids: ['self'], group_id: 'g1' },
  ]
  for (const call of calls) {
    expect(relayDenial(call, PLUGIN, LANES)).toBeNull()
    expect(relayDenial(call, PLUGIN, NO_LANES)).toBeNull()
  }
})

test('refuses the relaying session any other sidebar change or session', () => {
  const calls = [
    { tool: 'mcp__ccd_session_mgmt__get_session', session_id: 'local_other' },
    { tool: 'mcp__ccd_sidebar__create_group', name: 'auth work' },
    { tool: 'mcp__ccd_sidebar__create_group', name: 'Orchestrator' },
    { tool: 'mcp__ccd_sidebar__move_sessions', session_ids: ['local_other'], group_id: 'g1' },
    { tool: 'mcp__ccd_sidebar__move_sessions', session_ids: ['self', 'local_other'], group_id: 'g1' },
    { tool: 'mcp__ccd_sidebar__move_sessions', session_ids: 'self', group_id: 'g1' },
    { tool: 'mcp__ccd_sidebar__delete_group', group_id: 'g1' },
    { tool: 'mcp__ccd_sidebar__set_pinned', session_id: 'self', pinned: true },
  ]
  for (const call of calls) expect(relayDenial(call, PLUGIN, LANES)).toMatch(/^this session only relays/)
})

test('refuses the relaying session any other call: the band takes what you type to its lane', () => {
  const relays = 'this session only relays: the band takes what you type to its lane'
  expect(relayDenial({ tool: 'Bash', command: `${GOALS} list` }, PLUGIN, LANES)).toBe(relays)
  expect(relayDenial({ tool: 'Read', file_path: `${LOGS}/2026-10-26.md` }, PLUGIN, NO_LANES)).toBe(relays)
  const update = { tool: 'mcp__claude_ai_ClickUp__clickup_update_task', task_id: 't' }
  expect(relayDenial(update, PLUGIN, AT_START)).toBe(relays)
})

test('lets the relaying session launch the day lane once /coordinator:start asked for it, and nothing else', () => {
  expect(relayDenial(DAY_LAUNCH, PLUGIN, AT_START)).toBeNull()
  expect(relayDenial(DAY_LAUNCH, PLUGIN, NO_LANES)).toBe('the day lane runs or was not asked for: end the turn')
  const lane = { ...DAY_LAUNCH, description: 'C Orders' }
  const bandLaunches = 'the band launches lanes and workers itself; launch only the day lane, as /coordinator:start says'
  expect(relayDenial(lane, PLUGIN, AT_START)).toBe(bandLaunches)
  expect(relayDenial(WORKER, PLUGIN, AT_START)).toBe(bandLaunches)
  expect(relayDenial({ tool: 'Agent', subagent_type: 'general-purpose', description: 'x', prompt: 'x' }, PLUGIN,
    AT_START)).toBe(bandLaunches)
})

test("takes a lane's shell line, run with its lane, as bookkeeping", () => {
  expect(isBookkeeping(`export ORCHESTRATOR_LANE='Order export'; ${GOALS} set 'Order export' --keep`)).toBe(true)
  expect(isBookkeeping(`export ORCHESTRATOR_LANE='Lead'\\''s mails'; ${GOALS} list`)).toBe(true)
  expect(isBookkeeping(`export ORCHESTRATOR_LANE='Order export'; git -C /work/orders push`)).toBe(false)
  expect(isBookkeeping(`export ORCHESTRATOR_LANE='x'; ${GOALS} list; rm -rf /tmp/x`)).toBe(false)
})

test("refuses a lane's coordinator an Agent call, a message beyond main and its own workers, and the log", () => {
  const workers = new Map([['w1', 'Order export'], ['w2', 'Tier rows']])
  expect(laneDenial({ tool: 'Agent', subagent_type: 'Explore', prompt: 'x' }, 'Order export', workers))
    .toBe('send SPAWN to main instead: the band launches your workers')
  expect(laneDenial({ tool: 'SendMessage', to: 'main', message: 'REPLY' }, 'Order export', workers)).toBeNull()
  expect(laneDenial({ tool: 'SendMessage', to: 'w1', message: 'go on' }, 'order export', workers)).toBeNull()
  expect(laneDenial({ tool: 'SendMessage', to: 'w2', message: 'go on' }, 'Order export', workers))
    .toMatch(/^message only main and your own workers/)
  expect(laneDenial({ tool: 'SendMessage', to: 'coord2', message: 'x' }, 'Order export', workers))
    .toMatch(/lanes\.sh send/)
  expect(laneDenial({ tool: 'SendMessage', to: 'w2', message: 'wrap up' }, 'day', workers)).toBeNull()
  const log = { tool: 'Edit', file_path: `${LOGS}/2026-10-26.md`, old_string: 'a', new_string: 'b' }
  expect(laneDenial(log, 'Order export', workers))
    .toBe('the daily log is shared: write it with lanes.sh task add|line or decision add')
  expect(laneDenial(log, 'day', workers)).toBeNull()
  expect(laneDenial({ tool: 'Edit', file_path: `${LOGS}/notes/2026-10-26-topic-orders.md` }, 'Order export', workers))
    .toBeNull()
  expect(laneDenial({ tool: 'Bash', command: `${GOALS} list` }, 'Order export', workers))
    .toBe(`run it with your lane, exactly: export ORCHESTRATOR_LANE='Order export'; ${GOALS} list`)
  expect(laneDenial({ tool: 'Bash', command: `export ORCHESTRATOR_LANE='Order export'; ${GOALS} list` },
    'Order export', workers)).toBeNull()
  expect(laneDenial({ tool: 'Bash', command: 'git -C /work/orders status' }, 'Order export', workers)).toBeNull()
  const scripts = 'only the scripts write this file: change it through goals.sh, topics.sh or lanes.sh'
  for (const file_path of [`${LOGS}/2026-10-26.goals.tsv`, `${LOGS}/topics.tsv`, `${LOGS}/.lanes/day/inbox/1.md`]) {
    expect(laneDenial({ tool: 'Write', file_path, content: 'x' }, 'day', workers)).toBe(scripts)
  }
  const sets = "start a plugin script's line with export ORCHESTRATOR_LANE='Order export'; and set or unset no other "
    + 'ORCHESTRATOR_ variable'
  for (const command of [`ORCHESTRATOR_LANE=day ${GOALS} list`, `unset ORCHESTRATOR_LANE; ${GOALS} list`,
    `ORCHESTRATOR_WRITE_LOCK=x ${GOALS} list`]) {
    expect(laneDenial({ tool: 'Bash', command }, 'Order export', workers)).toBe(sets)
  }
})

test("no agent writes a topic's page, the user's file; its own notes of the same name it writes", () => {
  const workers = new Map([['w1', 'Order export']])
  const page = `${HOME}/work/docs/refs/topics/2026-10-26-topic-order-export.md`
  const denial = "the page is the user's and only topics.sh writes it: change it with topics.sh change, resource or " +
    'question; what you keep for yourself goes in your notes, the file of the same name in the notes folder'
  for (const call of [{ tool: 'Edit', file_path: page, old_string: 'a', new_string: 'b' },
    { tool: 'Write', file_path: page, content: 'x' }]) {
    expect(pageDenial(call)).toBe(denial)
    expect(laneDenial(call, 'Order export', workers)).toBe(denial)
    expect(laneDenial(call, 'day', workers)).toBe(denial)
  }
  for (const written of [page.replace('/topics/', '/topics/./'), page.replace('/topics/', '/topics//'),
    page.replace('/topics/', '/Topics/'), page.replace('.md', '.MD')]) {
    expect(pageDenial({ tool: 'Write', file_path: written, content: 'x' })).toBe(denial)
  }
  expect(pageDenial({ tool: 'Read', file_path: page })).toBeNull()
  expect(pageDenial({ tool: 'Write', file_path: `${LOGS}/notes/2026-10-26-topic-order-export.md`, content: 'x' }))
    .toBeNull()
  expect(pageDenial({ tool: 'Write', file_path: `${HOME}/work/docs/refs/specs/2026-10-26-spec-orders.md` }))
    .toBeNull()
  expect(pageDenial({ tool: 'Bash', command: `cat ${page}` })).toBeNull()
})

test('a shared session launches no lane coordinator or worker, and any other subagent', () => {
  expect(sharedDenial(DAY_LAUNCH, PLUGIN, true)).toContain('shared mode has no lanes')
  expect(sharedDenial(WORKER, PLUGIN, true)).toContain('shared mode has no lanes')
  expect(sharedDenial({ tool: 'Agent', subagent_type: 'Explore', description: 'look', prompt: 'go' }, PLUGIN, false))
    .toBeNull()
})

test('a shared session writes the scripts\' files never, and the daily log by hand only where it may', () => {
  const edit = (file_path: string, canEditLog = false) => sharedDenial({ tool: 'Edit', file_path }, PLUGIN, canEditLog)
  expect(edit(`${LOGS}/2026-10-26.goals.tsv`, true)).toContain('only the scripts')
  expect(edit(`${LOGS}/.day-session`, true)).toContain('only the scripts')
  expect(edit(`${LOGS}/.sessions/abc`, true)).toContain('only the scripts')
  expect(edit(`${LOGS}/2026-10-26.md`)).toContain('only the day session')
  expect(edit(`${LOGS}/2026-10-26.md`, true)).toBeNull()
  expect(edit(`${LOGS}/refs/topics/2026-10-26-topic-orders.md`)).toContain("the page is the user's")
  expect(edit(`${LOGS}/notes/2026-10-26-topic-orders.md`)).toBeNull()
  expect(sharedDenial({ tool: 'Read', file_path: `${LOGS}/2026-10-26.goals.tsv` }, PLUGIN, false)).toBeNull()
  expect(sharedDenial({ tool: 'Bash', command: `${GOALS} list` }, PLUGIN, false)).toBeNull()
})

test('a sloppy relaying session works, but launches no lane or worker and messages no lane', () => {
  expect(sloppyDenial(WORKER, PLUGIN, LANES)).toMatch(/^the band launches lanes and workers itself/)
  expect(sloppyDenial(DAY_LAUNCH, PLUGIN, AT_START)).toMatch(/^the band launches lanes and workers itself/)
  expect(sloppyDenial({ tool: 'Agent', subagent_type: 'Explore', description: 'look', prompt: 'go' }, PLUGIN, LANES))
    .toBeNull()
  expect(sloppyDenial({ tool: 'SendMessage', to: 'coord1', message: 'go' }, PLUGIN, LANES))
    .toContain('lanes.sh send <goal> --text')
  expect(sloppyDenial({ tool: 'SendMessage', to: 'C Orders', message: 'go' }, PLUGIN, NO_LANES))
    .toContain('lanes.sh send <goal> --text')
  expect(sloppyDenial({ tool: 'SendMessage', to: 'coord1', message: 'go' }, PLUGIN, { ...LANES, bandSendsTo: ['coord1'] }))
    .toBeNull()
  expect(sloppyDenial({ tool: 'Bash', command: 'npm test' }, PLUGIN, LANES)).toBeNull()
  expect(sloppyDenial({ tool: 'Edit', file_path: '/work/app.ts' }, PLUGIN, LANES)).toBeNull()
})

test('a sloppy relaying session writes no file of the scripts, the daily log or a page by hand, and runs as no lane', () => {
  const edit = (file_path: string) => sloppyDenial({ tool: 'Edit', file_path }, PLUGIN, LANES)
  expect(edit(`${LOGS}/2026-10-26.goals.tsv`)).toContain('only the scripts')
  expect(edit(`${LOGS}/.lanes/Orders/inbox/1.md`)).toContain('only the scripts')
  expect(edit(`${LOGS}/2026-10-26.md`)).toContain('the daily log is shared')
  expect(edit(`${LOGS}/refs/topics/2026-10-26-topic-orders.md`)).toContain("the page is the user's")
  expect(edit(`${LOGS}/notes/2026-10-26-topic-orders.md`)).toBeNull()
  expect(sloppyDenial({ tool: 'Bash', command: `${GOALS} list` }, PLUGIN, LANES)).toBeNull()
  expect(sloppyDenial({ tool: 'Bash', command: `cd /x && ${GOALS} list` }, PLUGIN, LANES)).toContain('alone')
  expect(sloppyDenial({ tool: 'Bash', command: `ORCHESTRATOR_LANE=Orders ${GOALS} list` }, PLUGIN, LANES))
    .toContain('ORCHESTRATOR_')
})
