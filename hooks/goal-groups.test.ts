import { expect, test } from 'claude-code/testing'

import type { Goal } from '../types'
import {
  bandOrder,
  bringsBand,
  goalsList,
  goalSummary,
  goalText,
  linkKind,
  linkLabel,
  liveSessionIds,
  pickedGoalLine,
  prioritiesLine,
  sessionOfAgent,
  statusLabel,
  withLiveAgents,
} from './goal-groups'

const goal = (name: string, state: string, priority = 0): Goal => ({
  name,
  state,
  note: null,
  link: null,
  agentId: null,
  priority,
})

const goals = [
  goal('Code review', 'waiting on Ivan'),
  goal('Release 1', 'needs you'),
  goal('Order export', 'running'),
  goal('Monitoring cut', 'needs you'),
]

const ORDERS: [string, Goal[], string[]][] = [
  [
    'by priority, highest first',
    [goal('Docs site', 'running', -1), goal('Order export', 'running', 4), goal('Tier rows', 'running', 2)],
    ['Order export', 'Tier rows', 'Docs site'],
  ],
  [
    'in log order within a priority',
    [goal('Order export', 'running'), goal('Tier rows', 'needs you'), goal('Docs site', 'waiting on Zoe')],
    ['Order export', 'Tier rows', 'Docs site'],
  ],
  [
    'by priority whatever the state',
    [goal('Release 1', 'needs you', 1), goal('Order export', 'running', 3), goal('Code review', 'waiting on Ivan', 2)],
    ['Order export', 'Code review', 'Release 1'],
  ],
]

for (const [rule, mixed, names] of ORDERS) {
  test(`orders the band ${rule}`, () => {
    expect(bandOrder(mixed).map(each => each.name)).toEqual(names)
  })
}

test('summarises the counts and leaves out empty groups', () => {
  expect(goalSummary(goals)).toBe('2 need you · 1 waiting · 1 in progress')
  expect(goalSummary([goal('Release 1', 'needs you')])).toBe('1 need you')
})

test('copies a goal as its name, state, reason and link on one line', () => {
  const release: Goal = {
    name: 'Release 1',
    state: 'needs you',
    note: 'mark #41 ready',
    link: 'https://example.com/tickets/7',
    agentId: 'ae2834',
    priority: 2,
  }
  expect(goalText(release)).toBe('Release 1 · needs you: mark #41 ready · https://example.com/tickets/7')
  expect(goalText(goal('Code review', 'waiting on Ivan'))).toBe('Code review · waiting on Ivan')
})

test('names the goal alone on the highest priority as the pick, or none on a tie or no goals', () => {
  expect(pickedGoalLine([...goals, goal('Docs site', 'running', 2)])).toBe('Picked goal: Docs site')
  expect(pickedGoalLine(goals)).toBe('Picked goal: none')
  expect(pickedGoalLine([])).toBe('Picked goal: none')
})

test('lists every goal with its priority for the model, highest first, or none', () => {
  const ranked = [goal('Docs site', 'running', -1), goal('Order export', 'needs you', 3), goal('Tier rows', 'running')]
  expect(prioritiesLine(ranked)).toBe('Priorities: Order export 3 · Tier rows 0 · Docs site -1')
  expect(prioritiesLine([])).toBe('Priorities: none')
})

test('reads what a link is off its URL, and leads the name with it', () => {
  expect(linkKind('https://github.com/acme/web/pull/97')).toBe('PR #97')
  expect(linkKind('https://github.com/acme/web/issues/8')).toBe('issue #8')
  expect(linkKind('https://github.com/acme/web/compare/main...feature/x?expand=1')).toBe('compare')
  expect(linkKind('https://app.clickup.com/t/86d9x7mono')).toBeNull()
  expect(linkKind(null)).toBeNull()
  const monorepo = { ...goal('Monorepo', 'needs you'), link: 'https://github.com/acme/web/pull/97' }
  expect(linkLabel(monorepo)).toBe('PR #97: Monorepo')
  expect(linkLabel({ ...monorepo, link: 'https://app.clickup.com/t/86d9x7mono' })).toBe('Monorepo')
  expect(linkLabel(goal('Missed bugs', 'needs you'))).toBe('Missed bugs')
})

test('capitalises a state for the status column', () => {
  expect(statusLabel('waiting on Zoe')).toBe('Waiting on Zoe')
  expect(statusLabel('')).toBe('')
})

test('a goal a session works is running while that session beats, else no agent', () => {
  const running = (agentId: string | null): Goal => ({ ...goal('Orders', 'running'), agentId })
  const states = (agentId: string | null, sessions: string[], hasCoordinator = false) =>
    withLiveAgents([running(agentId)], [], [], hasCoordinator, sessions)[0]?.state
  expect(states('session:s1', ['s1'])).toBe('running')
  expect(states('session:s1', ['s2'])).toBe('no agent')
  expect(states('session:s1', [], true)).toBe('no agent')
  expect(states('a1', ['a1'])).toBe('no agent')
  expect(states('a1', [], true)).toBe('running')
})

test('reads a session out of a goal agent, and a heartbeat newer than a minute as live', () => {
  expect(sessionOfAgent('session:abc')).toBe('abc')
  expect(sessionOfAgent('session:')).toBeNull()
  expect(sessionOfAgent('a1')).toBeNull()
  expect(sessionOfAgent(null)).toBeNull()
  const now = 1_000_000
  expect(liveSessionIds([{ name: 'new', mtimeMs: now - 5_000 }, { name: 'old', mtimeMs: now - 61_000 }], now))
    .toEqual(['new'])
})

test('a GitHub PR or issue link, or an open goal\'s link, brings the band; any other link does not', () => {
  const goals = [{ ...goal('Orders', 'needs you'), link: 'https://app.clickup.com/t/86c1' }]
  expect(bringsBand('see https://github.com/acme/web/pull/41.', goals)).toBe(true)
  expect(bringsBand('https://github.com/acme/web/issues/8', goals)).toBe(true)
  expect(bringsBand('ticket https://app.clickup.com/t/86c1/', goals)).toBe(true)
  expect(bringsBand('docs https://docs.example.com/x', goals)).toBe(false)
  expect(bringsBand('https://github.com/acme/web', goals)).toBe(false)
  expect(bringsBand('no link here', goals)).toBe(false)
})

test('lists the goals highest first, each linked when it has a link', () => {
  const goals = [
    { ...goal('Low', 'waiting on Zoe', 1), note: 'review it' },
    { ...goal('High', 'needs you', 5), link: 'https://github.com/acme/web/pull/41' },
  ]
  expect(goalsList(goals)).toBe('- [PR #41: High](https://github.com/acme/web/pull/41) · needs you\n- Low · waiting on Zoe: review it')
  expect(goalsList([])).toBe('No goals today.')
})
