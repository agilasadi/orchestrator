export const LOGS_DIR = '/fixture/logs'
export const LOG_NAME = '2026-10-20.md'
export const GOALS_NAME = '2026-10-20.goals.tsv'
export const REPLY_NAME = '2026-10-20.reply.md'
export const SESSION_FILE = `${LOGS_DIR}/.coordinator-session`

export const TICKET = 'https://example.com/tickets/42'
export const LIVE_AGENT = 'a1b2c3'

export type GoalRow = {
  name: string
  state: string
  why?: string
  link?: string
  agent?: string
  priority?: number
}

export const GOALS: readonly GoalRow[] = [
  { name: 'Reminder emails', state: 'running', agent: 'gone9', priority: 3 },
  { name: 'Pricing page', state: 'needs you', why: 'pick a base', priority: 5 },
  {
    name: 'Order export',
    state: 'needs you',
    why: 'approve the CSV columns',
    link: TICKET,
    agent: LIVE_AGENT,
    priority: 5,
  },
  { name: 'Tier rows', state: 'waiting on Zoe', why: 'column order', priority: 1 },
  { name: 'Release notes', state: 'running', agent: 'c3d4e5', priority: 2 },
]

export const PINNED_GOALS: readonly GoalRow[] = [
  {
    name: 'Order export',
    state: 'needs you',
    why: 'approve the CSV columns',
    link: TICKET,
    agent: LIVE_AGENT,
  },
  { name: 'Tier rows', state: 'waiting on Zoe' },
]

const HEADER = ['name', 'state', 'why', 'link', 'agent', 'priority', 'from']

export const goalsFile = (goals: readonly GoalRow[]): string =>
  [
    HEADER,
    ...goals.map(goal => [
      goal.name,
      goal.state,
      goal.why ?? '',
      goal.link ?? '',
      goal.agent ?? '',
      String(goal.priority ?? 0),
      '',
    ]),
  ]
    .map(cells => `${cells.join('\t')}\n`)
    .join('')
