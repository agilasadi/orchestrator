import type { Delivery } from './deliveries'

export type AskQuestion = {
  question: string
  header?: string
  options?: readonly { label: string; description?: string }[]
  multiSelect?: boolean
}

export type Ask = { id: string; questions: AskQuestion[] }

const CROSS_SESSION = /<cross-session-message from="([^"]+)">\n?([\s\S]*?)\n?<\/cross-session-message>/
const AGENT_MESSAGE = /<agent-message from="[^"]+">\n?([\s\S]*?)\n?<\/agent-message>/
const HAND_BACK_LINE = /^\[Subagent hand-back\][^\n]*\n/

/** The text of an agent's message without the engine's envelope; the text itself when it has none. */
export function messageBody(text: string): string {
  return AGENT_MESSAGE.exec(text)?.[1] ?? text
}

const dedent = (text: string): string => {
  const lines = text.split('\n')
  const cut = Math.min(...lines.filter(line => line.trim() !== '').map(line => line.length - line.trimStart().length))
  return Number.isFinite(cut) ? lines.map(line => line.slice(cut)).join('\n') : text
}

/** What a coordinator's message says, without the envelope, a hand-back line or its indent. */
export function coordinatorBody(text: string): string {
  return dedent(messageBody(text).replace(HAND_BACK_LINE, '')).trim()
}

/** The USER message the coordinator reads: the words, a line per picture, then the band's lines beside the prompt. */
export function userForward(
  time: string,
  words: string,
  pictureLines: readonly string[],
  bandLines: readonly string[],
): string {
  return [`USER ${time}`, words, ...pictureLines, ...bandLines].join('\n')
}

/** The answers to an ASK as the coordinator reads them. */
export function answerForward(ask: Ask, answers: readonly string[]): string {
  const lines = ask.questions.map((question, index) => `${question.question}: ${answers[index] ?? 'dismissed'}`)
  return [`ANSWER ${ask.id}`, ...lines].join('\n')
}

/** A worker's delivery as the coordinator reads it, envelope and all. */
export function workerForward(delivery: Delivery, text: string): string {
  return `WORKER ${delivery.from}\n${text}`
}

/**
 * A worker's run that ended with no hand-back, as its lane's coordinator reads it. isBriefLaunched: the band still
 * holds the brief as launched, so a second SPAWN of it is refused; after a reload it is not, and starts afresh.
 */
export function workerEndedForward(
  agentId: string,
  description: string,
  time: string,
  how: string,
  isBriefLaunched: boolean,
): string {
  const name = description.split(' ')[0] ?? description
  const brief = name.replace(/^W/, '')
  const spawn = isBriefLaunched ? 'starts nothing' : 'starts a fresh worker, without that memory'
  return [
    `WORKER ${agentId} ENDED WITHOUT REPORT`,
    `${description} ended at ${time} (${how}) and no hand-back reached the band. SendMessage to ${name} wakes it, `
      + `memory intact; SPAWN ${brief} again ${spawn}.`,
  ].join('\n')
}

/** Another session's message as the coordinator reads it, or null when the text is not one. */
export function tellForward(text: string): string | null {
  const match = CROSS_SESSION.exec(text)
  return match === null ? null : `TELL from ${match[1]}\n${match[2]}`
}

/** The time as the forward stamps it, HH:MM. */
export function timeOf(ms: number): string {
  const date = new Date(ms)
  return `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`
}
