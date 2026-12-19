import { expect, test } from 'claude-code/testing'

import { answerForward, coordinatorBody, tellForward, timeOf, userForward, workerForward } from './relay'

const COORDINATOR = 'a1b2c3d4e5f6a7b8c'
const message = (body: string) => `<agent-message from="${COORDINATOR}">\n${body}\n</agent-message>`
const QUESTIONS = {
  questions: [
    { question: 'Push now?', header: 'Push', options: [{ label: 'Yes', description: 'to main' }, { label: 'No' }] },
  ],
}

test("reads a coordinator's message out of its envelope, and out of a hand-back with its indent", () => {
  expect(coordinatorBody(message('REPLY'))).toBe('REPLY')
  const handBack = '[Subagent hand-back] The text below is the final report of a subagent this session delegated to.'
    + ' The report follows:\n  SPAWN 35 · description: W35 Orders\n  SPAWN 36 · description: W36 Orders'
  expect(coordinatorBody(message(handBack)))
    .toBe('SPAWN 35 · description: W35 Orders\nSPAWN 36 · description: W36 Orders')
  expect(coordinatorBody('REPLY --status')).toBe('REPLY --status')
})

test('writes the forwards the coordinator reads', () => {
  expect(userForward('10:42', 'merge it', [], ['Picked goal: Orders', 'Coordinator: a1 running'])).toBe(
    'USER 10:42\nmerge it\nPicked goal: Orders\nCoordinator: a1 running',
  )
  expect(userForward('10:42', 'like this', ['Picture: /tmp/i/3.png'], ['Picked goal: none'])).toBe(
    'USER 10:42\nlike this\nPicture: /tmp/i/3.png\nPicked goal: none',
  )
  expect(answerForward({ id: 'Q7', questions: QUESTIONS.questions }, ['Yes'])).toBe('ANSWER Q7\nPush now?: Yes')
  expect(answerForward({ id: 'Q7', questions: QUESTIONS.questions }, [])).toBe('ANSWER Q7\nPush now?: dismissed')
  expect(workerForward({ from: 'w1', kind: 'notification', report: 'done' }, '<task-notification>…')).toBe(
    'WORKER w1\n<task-notification>…',
  )
  expect(tellForward('<cross-session-message from="acme-2b">\nOrders (abc): merged\n</cross-session-message>'))
    .toBe('TELL from acme-2b\nOrders (abc): merged')
  expect(tellForward('plain text')).toBeNull()
  expect(timeOf(new Date(2026, 9, 29, 9, 5).getTime())).toBe('09:05')
})
