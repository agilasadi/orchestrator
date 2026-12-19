import { describe, expect, test } from 'claude-code/testing'
import type { AgentInfo } from 'claude-code'

import {
  FRESH_AFTER_TOKENS,
  STUCK_MS,
  addressedWorker,
  chosenLabels,
  dayEndLine,
  dayOf,
  isStuck,
  laneDelivery,
  laneOfCoordinator,
  laneOfWorker,
  lanePrompt,
  laneSignal,
  stopAnswer,
  stopNote,
  withLane,
} from './lanes'
import type { LaneRun } from './lanes'

const COORDINATOR = 'coordinator:coordinator'
const WORKER = 'coordinator:worker'
const NOW = 1_000_000_000
const agent = (type: string, description: string): AgentInfo => ({ id: 'a1', type, description, status: 'running' })
const run = (endedAt: number | null, handled = 1): LaneRun =>
  ({ lane: 'Orders', agentId: 'c1', endedAt, handled, activeAt: NOW })

test('reads the lane from a coordinator C <lane> and a worker W<n> <lane>, and none from anything else', () => {
  expect(laneOfCoordinator(agent(COORDINATOR, 'C Order export'), COORDINATOR)).toBe('Order export')
  expect(laneOfCoordinator(agent(COORDINATOR, 'coordinator'), COORDINATOR)).toBeNull()
  expect(laneOfCoordinator(agent('general-purpose', 'C Orders'), COORDINATOR)).toBeNull()
  expect(laneOfWorker(agent(WORKER, 'W35 Order export'), [WORKER])).toBe('Order export')
  expect(laneOfWorker(agent(WORKER, 'export the orders'), [WORKER])).toBeNull()
  expect(laneOfWorker(agent('Explore', 'W35 Orders'), [WORKER])).toBeNull()
})

test("finds the lane's own worker by its id, W<n> <lane> or W<n>, in any case; day finds any lane's", () => {
  const workers = [
    { ...agent(WORKER, 'W343 Requests email'), id: 'ae4d03' },
    { ...agent(WORKER, 'W341 Leads follow-up'), id: 'a8bef8' },
    { ...agent(COORDINATOR, 'C Requests email'), id: 'c1' },
  ]
  const found = (lane: string, to: string) => addressedWorker(workers, [WORKER], lane, to)?.id

  const names = ['ae4d03', 'W343 Requests email', 'w343']
  expect(names.map(to => found('Requests email', to))).toEqual(Array(names.length).fill('ae4d03'))
  expect(found('Requests email', 'W341')).toBeUndefined()
  expect(found('Requests email', 'C Requests email')).toBeUndefined()
  expect(found('day', 'W341')).toBe('a8bef8')
})

test('says the day is ending from /coordinator:end, and closed once the day lane closed it', () => {
  expect(dayEndLine({ since: '12:30', closedAt: null }))
    .toBe('Day: ending since 12:30 (/coordinator:end): finish this turn, start nothing new')
  expect(dayEndLine({ since: '12:30', closedAt: '12:39' }))
    .toBe('Day: closed at 12:39 (/coordinator:end): nothing runs until /coordinator:start')
})

test('/coordinator:stop names what it stopped, or says nothing ran', () => {
  const after = ' Each lane starts again when you write to it; /coordinator:start starts them all.'
  expect(stopAnswer('12:30', ['Leads'], ['W35'])).toBe(`Stopped at 12:30: the lane Leads and worker W35.${after}`)
  expect(stopAnswer('12:30', ['Leads', 'day'], [])).toBe(`Stopped at 12:30: the lanes Leads, day.${after}`)
  expect(stopAnswer('12:30', [], [])).toBe(`Nothing was running at 12:30.${after}`)
  expect(stopNote('12:30', ['W35'])).toBe('STOPPED 12:30: the user stopped this lane and its workers W35 with '
    + '/coordinator:stop. Wake or relaunch nothing unless the message after this asks for it.')
})

describe('a lane delivery', () => {
  test('goes into the running coordinator', () => {
    expect(laneDelivery('Orders', run(null), ['Orders'], false, 0)).toEqual({ kind: 'send', agentId: 'c1' })
  })

  test('resumes one that ended however long ago; a fresh one only when retired or past FRESH_AFTER_TOKENS', () => {
    const hourAgo = run(NOW - 60 * 60 * 1000)
    expect(laneDelivery('Orders', hourAgo, [], false, 0)).toEqual({ kind: 'resume', agentId: 'c1' })
    expect(laneDelivery('Orders', hourAgo, [], false, FRESH_AFTER_TOKENS - 1)).toEqual({ kind: 'resume', agentId: 'c1' })
    expect(laneDelivery('Orders', hourAgo, [], false, FRESH_AFTER_TOKENS)).toEqual({ kind: 'spawn' })
    expect(laneDelivery('Orders', { ...hourAgo, isRetired: true }, [], false, 0)).toEqual({ kind: 'spawn' })
    expect(laneDelivery('Orders', undefined, [], false, 0)).toEqual({ kind: 'spawn' })
  })

  test('runs beside other goal lanes', () => {
    expect(laneDelivery('Orders', undefined, ['Tier rows', 'general'], false, 0)).toEqual({ kind: 'spawn' })
  })

  test('holds every other lane while day runs or waits, and day until the others end', () => {
    expect(laneDelivery('Orders', undefined, ['day'], false, 0)).toEqual({ kind: 'hold', reason: 'day runs alone' })
    expect(laneDelivery('Orders', run(null), [], true, 0)).toEqual({ kind: 'hold', reason: 'day runs alone' })
    expect(laneDelivery('day', undefined, ['Orders', 'general'], true, 0))
      .toEqual({ kind: 'hold', reason: 'day waits for Orders, general' })
    expect(laneDelivery('day', undefined, ['day'], false, 0)).toEqual({ kind: 'spawn' })
  })
})

test('calls a running coordinator stuck after STUCK_MS without a tool call, never one that ended', () => {
  expect(isStuck({ ...run(null), activeAt: NOW - STUCK_MS - 1 }, NOW)).toBe(true)
  expect(isStuck({ ...run(null), activeAt: NOW - STUCK_MS + 1 }, NOW)).toBe(false)
  expect(isStuck({ ...run(NOW - 1), activeAt: 0 }, NOW)).toBe(false)
})

describe('a lane signal', () => {
  const none = { reply: null, questions: [], spawns: [], unread: [] }
  const QUESTION = { question: 'Which way?', header: 'Route', options: [{ label: 'Quality' }, { label: 'Keep' }] }

  test('is a REPLY alone or with --status', () => {
    expect(laneSignal('REPLY')).toEqual({ ...none, reply: { isStatus: false } })
    expect(laneSignal('  REPLY --status\n')).toEqual({ ...none, reply: { isStatus: true } })
    expect(laneSignal('REPLY\nMerged both.')).toEqual({ ...none, reply: { isStatus: false } })
  })

  test('is a REPLY that keeps the SPAWN lines under it', () => {
    expect(laneSignal('REPLY\nSPAWN 357 · description: W357 Email signals · model: opus'))
      .toEqual({
        ...none,
        reply: { isStatus: false },
        spawns: [{ brief: '357', description: 'W357 Email signals', model: 'opus' }],
      })
  })

  test('is an ASK with its questions, the coordinator\'s Q number or none, at most four', () => {
    const questions = Array.from({ length: 5 }, (_, n) => ({ question: `Q ${n}?` }))
    expect(laneSignal(`ASK\n${JSON.stringify({ questions })}`)).toEqual({ ...none, questions: questions.slice(0, 4) })
    expect(laneSignal(`ASK Q7\n${JSON.stringify({ questions: [{ question: 'Push?' }] })}`))
      .toEqual({ ...none, questions: [{ question: 'Push?' }] })
    expect(laneSignal(`ASK ${JSON.stringify({ questions: [{ question: 'Push?' }] })}`))
      .toEqual({ ...none, questions: [{ question: 'Push?' }] })
  })

  test('is an ASK whose JSON spans lines, and prose under it does not hide it', () => {
    const pretty = JSON.stringify({ questions: [QUESTION] }, null, 2)
    expect(laneSignal(`ASK\n${pretty}`)).toEqual({ ...none, questions: [QUESTION] })
    expect(laneSignal(`ASK\n${pretty}\nThe dialog decides the route.`)).toEqual({ ...none, questions: [QUESTION] })
  })

  test('is the ASK, the SPAWN and the REPLY of one message, in any order', () => {
    const ask = `ASK\n${JSON.stringify({ questions: [QUESTION] })}`
    const spawn = 'SPAWN 468 · description: W468 Orders · model: sonnet'
    const all = {
      ...none,
      reply: { isStatus: false },
      questions: [QUESTION],
      spawns: [{ brief: '468', description: 'W468 Orders', model: 'sonnet' }],
    }
    expect(laneSignal(`${ask}\n${spawn}\nREPLY`)).toEqual(all)
    expect(laneSignal(`REPLY\n${spawn}\n${ask}`)).toEqual(all)
  })

  test('is SPAWN lines, each with its brief, description and model', () => {
    const lines = 'SPAWN 35 · description: W35 Orders · model: opus · effort: xhigh\nSPAWN 36 · description: W36 x'
    expect(laneSignal(lines))
      .toEqual({
        ...none,
        spawns: [
          { brief: '35', description: 'W35 Orders', model: 'opus' },
          { brief: '36', description: 'W36 x' },
        ],
      })
  })

  test('is a SPAWN on fable, for a plan or a review', () => {
    expect(laneSignal('SPAWN 37 · description: W37 Orders plan · model: fable').spawns)
      .toEqual([{ brief: '37', description: 'W37 Orders plan', model: 'fable' }])
  })

  test('is a SPAWN on a full model id', () => {
    expect(laneSignal('SPAWN 39 · description: W39 Orders plan · model: claude-fable-5-2').spawns)
      .toEqual([{ brief: '39', description: 'W39 Orders plan', model: 'claude-fable-5-2' }])
  })

  test('is a SPAWN of a reviewer', () => {
    expect(laneSignal('SPAWN 38 · description: W38 Orders · type: reviewer').spawns)
      .toEqual([{ brief: '38', description: 'W38 Orders', type: 'reviewer' }])
  })

  test('names every signal line it cannot read, and still reads the rest', () => {
    expect(laneSignal('ASK\nnot json').unread).toEqual(['ASK: its questions are not JSON in AskUserQuestion\'s shape'])
    expect(laneSignal('ASK\n{"questions":[]}').unread)
      .toEqual(['ASK: its questions are not JSON in AskUserQuestion\'s shape'])
    expect(laneSignal('REPLY\nSPAWN 35 W35 x')).toEqual({
      ...none,
      reply: { isStatus: false },
      unread: ['SPAWN 35 W35 x: not SPAWN <n> · description: <text> [· type: reviewer] [· model: <model>]'],
    })
    expect(laneSignal('REPLY now').unread).toEqual(['REPLY now: not REPLY or REPLY --status'])
  })

  test('is nothing for anything else', () => {
    expect(laneSignal('idle')).toEqual(none)
    expect(laneSignal('Merged both PRs.')).toEqual(none)
    expect(laneSignal('ASKED Dave to review.')).toEqual(none)
  })
})

test('starts a fresh coordinator with its lane, the paths its rules name and its messages', () => {
  const paths = { root: '/plugin', workspace: '/work', logs: '/logs', log: '/logs/d.md' }
  const prompt = lanePrompt('Order export', paths, ['USER 10:42\nmerge it', 'WORKER w1\ndone'])
  expect(prompt).toContain('<lane> = "Order export"')
  expect(prompt).toContain("Start every goals.sh, topics.sh and lanes.sh line with: export ORCHESTRATOR_LANE='Order export';")
  expect(prompt).toContain('<log> = "/logs/d.md"')
  expect(prompt).toContain('<root> = /plugin')
  expect(prompt).toMatch(/The messages to handle:\n\nUSER 10:42\nmerge it\n\nWORKER w1\ndone$/)
})

test("runs a lane's shell line with its lane, quoted for the shell", () => {
  expect(withLane('bash goals.sh list', "Lead's mails"))
    .toBe(`export ORCHESTRATOR_LANE='Lead'\\''s mails'; bash goals.sh list`)
})

test('names the day as the daily log does', () => {
  expect(dayOf(new Date(2026, 10, 3, 23, 59).getTime())).toBe('2026-11-03')
})

describe('chosenLabels', () => {
  const labels = ['Order export', 'Tier rows', 'Not a goal']

  test('reads each label of a comma-joined answer', () => {
    expect(chosenLabels('Order export, Tier rows', labels)).toEqual(['Order export', 'Tier rows'])
    expect(chosenLabels('Tier rows,Not a goal', labels)).toEqual(['Tier rows', 'Not a goal'])
  })

  test('reads a single label', () => {
    expect(chosenLabels('Tier rows', labels)).toEqual(['Tier rows'])
  })

  test('a label inside another, or typed words, choose nothing', () => {
    expect(chosenLabels('Tier rows v2', labels)).toEqual([])
    expect(chosenLabels('the export one', labels)).toEqual([])
    expect(chosenLabels('dismissed', labels)).toEqual([])
  })

  test('a label with a comma or a pattern character is read whole', () => {
    expect(chosenLabels('Fix (QA), Tier rows', ['Fix (QA)', 'Tier rows'])).toEqual(['Fix (QA)', 'Tier rows'])
    expect(chosenLabels('Pricing, EU, Tier rows', ['Pricing, EU', 'Tier rows'])).toEqual(['Pricing, EU', 'Tier rows'])
  })
})
