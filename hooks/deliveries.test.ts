import { expect, test } from 'claude-code/testing'

import { agentMessages, deliveryOf, isHandBack, isRepeated, isSilent } from './deliveries'

const COORDINATOR = 'a1b2c3d4e5f6a7b8c'
const notification = (result: string) =>
  `<task-notification>\n<task-id>${COORDINATOR}</task-id>\n<tool-use-id>toolu_1</tool-use-id>\n`
  + `<status>completed</status>\n<summary>Agent "coordinator" finished</summary>\n<result>${result}</result>\n`
  + '</task-notification>'
const message = (body: string) => `<agent-message from="${COORDINATOR}">\n${body}\n</agent-message>`
const HAND_BACK = '[Subagent hand-back] The text below is the final report of a subagent this session delegated to.'
  + ' The report follows:\n  idle'
const DELIVERED = `This agent's report was delivered to you as a message from "${COORDINATOR}"`
  + ' (its SubagentHandback call). Read it there; it is not repeated here.'

test('reads who a notification or a message is from, and its report', () => {
  expect(deliveryOf(notification('idle'))).toEqual({ from: COORDINATOR, kind: 'notification', report: 'idle' })
  expect(deliveryOf(message('REPLY #3\nMerged.\n\nNext: Orders — merge it'))).toEqual({
    from: COORDINATOR, kind: 'message', report: 'Next: Orders — merge it',
  })
  expect(deliveryOf(message(HAND_BACK))).toEqual({ from: COORDINATOR, kind: 'message', report: 'idle' })
  expect(deliveryOf('status?')).toBeNull()
})

test('splits a prompt into each agent message it carries', () => {
  const spawn = message('SPAWN 3 · description: W3 x')

  expect(agentMessages(`Another Claude session sent a message:\n${message('REPLY')}\n${spawn}`))
    .toEqual([message('REPLY'), spawn])
  expect(agentMessages(notification('idle'))).toEqual([])
})

test('keeps quiet about an idle or closed turn end; a notification whose report came as a message repeats it', () => {
  expect(isRepeated({ from: COORDINATOR, kind: 'notification', report: DELIVERED })).toBe(true)
  expect(isRepeated({ from: COORDINATOR, kind: 'message', report: DELIVERED })).toBe(false)
  expect(isRepeated({ from: COORDINATOR, kind: 'notification', report: 'idle' })).toBe(false)
  expect(isSilent({ from: COORDINATOR, kind: 'notification', report: 'idle' })).toBe(true)
  expect(isSilent({ from: COORDINATOR, kind: 'notification', report: 'closed' })).toBe(true)
  expect(isSilent({ from: COORDINATOR, kind: 'message', report: 'idle' })).toBe(true)
  expect(isSilent({ from: COORDINATOR, kind: 'notification', report: DELIVERED })).toBe(false)
  expect(isSilent({ from: COORDINATOR, kind: 'notification', report: 'handed off' })).toBe(false)
  expect(isSilent({ from: COORDINATOR, kind: 'message', report: 'Next: Orders — merge it' })).toBe(false)
  expect(isSilent({ from: COORDINATOR, kind: 'message', report: DELIVERED })).toBe(false)
})

test('knows a turn end, as a notification or a hand-back message, from a message sent mid-turn', () => {
  const prose = 'I answered both questions and sent the replies to main.'
  const handBack = message(`[Subagent hand-back] The report follows:\n  ${prose}`)
  const sent = message(`REPLY\n${prose}`)

  expect(isHandBack({ from: COORDINATOR, kind: 'notification', report: prose }, notification(prose))).toBe(true)
  expect(isHandBack({ from: COORDINATOR, kind: 'message', report: prose }, handBack)).toBe(true)
  expect(isHandBack({ from: COORDINATOR, kind: 'message', report: prose }, sent)).toBe(false)
})
