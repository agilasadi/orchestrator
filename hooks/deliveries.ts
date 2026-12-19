const TASK_ID = /<task-id>([^<]+)<\/task-id>/
const RESULT = /<result>([\s\S]*?)<\/result>/
const AGENT_MESSAGE = /<agent-message from="([^"]+)">([\s\S]*?)<\/agent-message>/
const AGENT_MESSAGES = new RegExp(AGENT_MESSAGE.source, 'g')
const DELIVERED_AS_MESSAGE = /report was delivered to you as a message/
const SILENT_REPORTS = ['idle', 'closed']
const HAND_BACK = '[Subagent hand-back]'

export type Delivery = { from: string; kind: 'notification' | 'message'; report: string }

const lastLine = (body: string): string =>
  body.split('\n').map(line => line.trim()).filter(line => line !== '').at(-1) ?? ''

/** The agent a background-task notification or an agent's message came from, and what it reports. */
export function deliveryOf(text: string): Delivery | null {
  const notification = TASK_ID.exec(text)
  if (notification !== null) {
    return { from: notification[1] ?? '', kind: 'notification', report: RESULT.exec(text)?.[1]?.trim() ?? '' }
  }
  const message = AGENT_MESSAGE.exec(text)
  if (message !== null) return { from: message[1] ?? '', kind: 'message', report: lastLine(message[2] ?? '') }
  return null
}

/** Each agent's message in a prompt, whole: messages queued while main was busy arrive together. */
export function agentMessages(text: string): string[] {
  return text.match(AGENT_MESSAGES) ?? []
}

/** A notification whose report arrived as the agent's own message: it adds nothing to that message. */
export function isRepeated(delivery: Delivery): boolean {
  return delivery.kind === 'notification' && DELIVERED_AS_MESSAGE.test(delivery.report)
}

/** The coordinator's turn ended on `idle` or `closed`: nothing for the user in it. */
export function isSilent(delivery: Delivery): boolean {
  return SILENT_REPORTS.includes(delivery.report)
}

/** The agent's turn ended on this report: a task notification, or its hand-back sent as a message. */
export function isHandBack(delivery: Delivery, text: string): boolean {
  return delivery.kind === 'notification' || (AGENT_MESSAGE.exec(text)?.[2] ?? '').trimStart().startsWith(HAND_BACK)
}
