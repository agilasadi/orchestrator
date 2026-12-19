import { expect, test } from 'claude-code/testing'

import { goalsFileName, parseGoals } from './parse-goals'

const HEADER = 'name\tstate\twhy\tlink\tagent\tpriority\tfrom'
const PR = 'https://github.com/acme/orders/pull/4991'
const WHY = `merge [#4991](${PR}), Dave approved`

const file = (...rows: string[][]) => [HEADER, ...rows.map(row => row.join('\t'))].join('\n') + '\n'

test('reads each row of the goals file as a goal', () => {
  const goals = parseGoals(file(
    ['Test leads', 'needs you', WHY, PR, 'ae2834', '7', ''],
    ['Leads follow-up', 'waiting on backlog', 'prototype built', PR, '', '-3', '2026-10-22'],
  ))

  expect(goals).toEqual([
    { name: 'Test leads', state: 'needs you', note: WHY, link: PR, agentId: 'ae2834', priority: 7 },
    {
      name: 'Leads follow-up',
      state: 'waiting on backlog',
      note: 'prototype built',
      link: PR,
      agentId: null,
      priority: -3,
    },
  ])
})

test('finds each field by the header, whatever the column order', () => {
  const reordered = 'priority\tname\tstate\twhy\tlink\n' + `5\tTest leads\tneeds you\t${WHY}\t${PR}\n`

  expect(parseGoals(reordered)).toEqual([
    { name: 'Test leads', state: 'needs you', note: WHY, link: PR, agentId: null, priority: 5 },
  ])
})

test('reads empty fields as absent, and a priority goals.sh has not numbered yet, p1 to p3, as 0', () => {
  expect(parseGoals(file(['Order export', 'running', '', '', '', 'p1', '']))).toEqual([
    { name: 'Order export', state: 'running', note: null, link: null, agentId: null, priority: 0 },
  ])
})

test('has no goals for an empty file, a header alone or a row without a name', () => {
  expect(parseGoals('')).toEqual([])
  expect(parseGoals(file())).toEqual([])
  expect(parseGoals(file(['', 'running', WHY, PR, '', 'p2', '']))).toEqual([])
})

test('names the goals file after its daily log', () => {
  expect(goalsFileName('2026-10-23.md')).toBe('2026-10-23.goals.tsv')
})

test('reads a ref when the file has one, and none from a file written before the column', () => {
  const withRef = `${HEADER}\tref\nLeads\tneeds you\t${WHY}\t${PR}\t\tp1\t\t2026-10-26 questions.md\n`

  expect(parseGoals(withRef)[0]?.ref).toBe('2026-10-26 questions.md')
  expect(parseGoals(`${HEADER}\tref\nLeads\tneeds you\t${WHY}\t${PR}\t\tp1\t\t\n`)[0]).not.toHaveProperty('ref')
  expect(parseGoals(file(['Leads', 'needs you', WHY, PR, '', 'p1', '']))[0]).not.toHaveProperty('ref')
})
