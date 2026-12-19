import type { AgentInfo } from 'claude-code'

import type { AskQuestion } from './relay'

export const GENERAL = 'general'
export const DAY = 'day'
/**
 * A lane's coordinator keeps its lane, and its memory, until its context passes this many tokens: a resume re-reads
 * all of it once its prompt cache has cooled, while a fresh coordinator starts from the lane's files instead.
 */
export const FRESH_AFTER_TOKENS = 200_000
/** A coordinator this long without a tool call is stopped and its lane started afresh. */
export const STUCK_MS = 15 * 60 * 1000

const COORDINATOR_PREFIX = 'C '
const WORKER_DESCRIPTION = /^W\d+ (.+)$/
const LIVE_STATUSES = ['pending', 'running', 'waiting', 'idle']
const SIGNAL_LINE = /^(REPLY|ASK|SPAWN)\b/
const REPLY_LINE = /^REPLY( --status)?$/
const ASK_LINE = /^ASK(?: Q\d+)?(?:\s+(.*))?$/
const SPAWN_LINE = /^SPAWN (\d+) · description: ([^·]+?)(?: · type: (reviewer))?(?: · model: ([\w.-]+))?(?: · effort: \w+)?$/
const MAX_QUESTIONS = 4

/** One lane's coordinator: the latest the band started or reached, kept on disk across restarts. */
export type LaneRun = {
  lane: string
  agentId: string
  /** When its turn ended; null while it runs. */
  endedAt: number | null
  /** The messages it was given since it started. */
  handled: number
  /** Its last tool call, start or message. */
  activeAt: number
  /** Set when it failed, was stopped or could not be reached: its lane's next message starts a fresh one. */
  isRetired?: true
}

/** A worker the band launched or found running: its lane, and how its latest run ended. */
export type WorkerWatch = {
  lane: string
  description: string
  /** Its latest run, counted from 1: each turn the lane wakes it for is a new one. */
  run: number
  /** When its latest run ended; null while it runs. */
  endedAt: number | null
  /** How it ended: the turn's reason, or the status the poll found. */
  how: string
  /** A hand-back reached its lane in this run. */
  isHandedBack: boolean
  /** It called SubagentHandback in this run: its report is on its way, however long main keeps it queued. */
  calledHandBack: boolean
  /** Its lane was told this run ended without a report. */
  isTold: boolean
  /** The runs that called SubagentHandback whose report has not reached the band yet, oldest first. */
  queuedHandBacks: number[]
}

/** A worker's run ended this long ago with no hand-back: its lane is told. */
export const SILENT_END_MS = 10_000

/** A run that ended past the grace with no hand-back and none on its way, its lane not told yet. */
export function isSilentEnd(watch: WorkerWatch, now: number): boolean {
  if (watch.endedAt === null || watch.isHandedBack || watch.calledHandBack || watch.isTold) return false
  return now - watch.endedAt >= SILENT_END_MS
}

/** The run a hand-back arriving now came from: the oldest that called SubagentHandback, else the latest. */
export function handBackRun(watch: WorkerWatch): number {
  return watch.queuedHandBacks[0] ?? watch.run
}

export type LaneDelivery =
  | { kind: 'send'; agentId: string }
  | { kind: 'resume'; agentId: string }
  | { kind: 'spawn' }
  | { kind: 'hold'; reason: string }

export type WorkerSpawn = { brief: string; description: string; type?: string; model?: string }

export type LaneSignal = {
  reply: { isStatus: boolean } | null
  questions: AskQuestion[]
  spawns: WorkerSpawn[]
  /** Each signal line the band could not read, with why. */
  unread: string[]
}

export const laneKey = (lane: string): string => lane.toLowerCase()

export const coordinatorDescription = (lane: string): string => `${COORDINATOR_PREFIX}${lane}`

export const isLiveStatus = (status: string): boolean => LIVE_STATUSES.includes(status)

/** Since /coordinator:end was filed: the time it was, and the time the day lane closed the day, null until then. */
export type DayEnd = { since: string; closedAt: string | null }

/** The band line every message carries from /coordinator:end on, until /coordinator:start. */
export function dayEndLine({ since, closedAt }: DayEnd): string {
  return closedAt === null
    ? `Day: ending since ${since} (/coordinator:end): finish this turn, start nothing new`
    : `Day: closed at ${closedAt} (/coordinator:end): nothing runs until /coordinator:start`
}

/** Since /coordinator:stop: when it was, and the lanes the user has written to since, by laneKey. */
export type StopHold = { at: string; released: string[] }

/** The note a stopped lane reads first when the user next writes to it. */
export function stopNote(at: string, workers: readonly string[]): string {
  const stopped = workers.length === 0 ? 'this lane' : `this lane and its workers ${workers.join(', ')}`
  return `STOPPED ${at}: the user stopped ${stopped} with /coordinator:stop. Wake or relaunch nothing unless the `
    + 'message after this asks for it.'
}

/** The band's answer to /coordinator:stop. */
export function stopAnswer(at: string, lanes: readonly string[], workers: readonly string[]): string {
  const lanePart = lanes.length === 0 ? '' : `${lanes.length === 1 ? 'the lane' : 'the lanes'} ${lanes.join(', ')}`
  const workerPart = workers.length === 0 ? '' : `${workers.length === 1 ? 'worker' : 'workers'} ${workers.join(', ')}`
  const what = [lanePart, workerPart].filter(part => part !== '').join(' and ')
  const head = what === '' ? `Nothing was running at ${at}.` : `Stopped at ${at}: ${what}.`
  return `${head} Each lane starts again when you write to it; /coordinator:start starts them all.`
}

/** The lane a coordinator agent serves, from its description `C <lane>`; null for any other agent. */
export function laneOfCoordinator(agent: AgentInfo, coordinatorType: string): string | null {
  if (agent.type !== coordinatorType || !agent.description.startsWith(COORDINATOR_PREFIX)) return null
  return agent.description.slice(COORDINATOR_PREFIX.length).trim() || null
}

/** The lane a worker works for, from its description `W<n> <lane>`; null for any other agent. */
export function laneOfWorker(agent: AgentInfo, workerTypes: readonly string[]): string | null {
  return workerTypes.includes(agent.type) ? (WORKER_DESCRIPTION.exec(agent.description)?.[1]?.trim() ?? null) : null
}

/**
 * The worker a lane's coordinator sends to: named by its id, its description `W<n> <lane>` or `W<n>`, in any case;
 * of its own lane only, of any lane for day.
 */
export function addressedWorker(
  agents: readonly AgentInfo[],
  workerTypes: readonly string[],
  lane: string,
  to: string,
): AgentInfo | undefined {
  return agents.find(agent => {
    const workerLane = laneOfWorker(agent, workerTypes)
    const isOwn = workerLane !== null && [laneKey(workerLane), DAY].includes(laneKey(lane))
    const names = [agent.id, agent.description, agent.description.split(' ')[0] ?? '']
    return isOwn && names.some(name => name.toLowerCase() === to.toLowerCase())
  })
}

/**
 * How a lane's waiting messages reach a coordinator. `day` runs alone: it waits until no other lane runs, and no
 * other lane starts while it runs or waits. Otherwise the lane's own coordinator takes them while it runs, or is
 * resumed with its memory however long ago it ended; a fresh one starts only for a lane with none, one retired, or
 * one whose context (`tokens`) has passed FRESH_AFTER_TOKENS.
 */
export function laneDelivery(
  lane: string,
  run: LaneRun | undefined,
  liveLanes: readonly string[],
  isDayWaiting: boolean,
  tokens: number,
): LaneDelivery {
  const key = laneKey(lane)
  const others = liveLanes.filter(live => laneKey(live) !== key)
  if (key === DAY && others.length > 0) return { kind: 'hold', reason: `day waits for ${others.join(', ')}` }
  if (key !== DAY && (others.some(live => laneKey(live) === DAY) || isDayWaiting)) {
    return { kind: 'hold', reason: 'day runs alone' }
  }
  if (run === undefined) return { kind: 'spawn' }
  if (run.endedAt === null) return { kind: 'send', agentId: run.agentId }
  const isFresh = run.isRetired === true || tokens >= FRESH_AFTER_TOKENS
  return isFresh ? { kind: 'spawn' } : { kind: 'resume', agentId: run.agentId }
}

/** Whether a running coordinator has gone STUCK_MS without a tool call. */
export function isStuck(run: LaneRun, now: number): boolean {
  return run.endedAt === null && now - run.activeAt > STUCK_MS
}

/** What a coordinator's message asks of the band, its lines in any order: show the reply, ask, launch workers. */
export function laneSignal(body: string): LaneSignal {
  const signal: LaneSignal = { reply: null, questions: [], spawns: [], unread: [] }
  const lines = body.split('\n').map(line => line.trim())
  lines.forEach((line, index) => {
    const word = SIGNAL_LINE.exec(line)?.[1]
    if (word === undefined) return
    const reply = REPLY_LINE.exec(line)
    const spawn = SPAWN_LINE.exec(line)
    const ask = ASK_LINE.exec(line)
    if (reply !== null) {
      signal.reply = { isStatus: reply[1] !== undefined }
    } else if (spawn !== null) {
      const [, brief = '', description = '', type, model] = spawn
      signal.spawns.push({
        brief,
        description: description.trim(),
        ...(type === undefined ? {} : { type }),
        ...(model === undefined ? {} : { model }),
      })
    } else if (ask === null) {
      signal.unread.push(`${line}: ${UNREAD_SHAPES[word]}`)
    } else {
      const rest = lines.slice(index + 1)
      const end = rest.findIndex(next => SIGNAL_LINE.test(next))
      const questions = askQuestions([ask[1] ?? '', ...rest.slice(0, end === -1 ? rest.length : end)])
      if (questions === null) signal.unread.push("ASK: its questions are not JSON in AskUserQuestion's shape")
      else signal.questions.push(...questions)
    }
  })
  signal.questions = signal.questions.slice(0, MAX_QUESTIONS)
  return signal
}

const UNREAD_SHAPES: Record<string, string> = {
  REPLY: 'not REPLY or REPLY --status',
  ASK: 'not ASK or ASK Q<n>',
  SPAWN: 'not SPAWN <n> · description: <text> [· type: reviewer] [· model: <model>]',
}

function askQuestions(lines: readonly string[]): AskQuestion[] | null {
  for (let end = lines.length; end > 0; end -= 1) {
    try {
      const questions = (JSON.parse(lines.slice(0, end).join('\n')) as { questions?: unknown }).questions
      return Array.isArray(questions) && questions.length > 0 ? (questions as AskQuestion[]) : null
    } catch {
      continue
    }
  }
  return null
}

export type LanePromptPaths = { root: string; workspace: string; logs: string; log: string }

/** The first message a lane's fresh coordinator reads: its paths, then the messages it starts with. */
export function lanePrompt(lane: string, paths: LanePromptPaths, messages: readonly string[]): string {
  const lines = [
    `You coordinate one lane, "${lane}", for the user's main session; the band relays between you.`,
    `<root> = ${paths.root}`,
    `<workspace> = "${paths.workspace}"`,
    `<logs> = "${paths.logs}"`,
    `<log> = "${paths.log}"`,
    `<lane> = "${lane}"`,
    `Start every goals.sh, topics.sh and lanes.sh line with: ${withLane('', lane).trim()}`,
    'Your rules are your system prompt: begin with its Every run. The messages to handle:',
  ]
  return [...lines, ...messages.flatMap(message => ['', message])].join('\n')
}

const shellQuoted = (text: string): string => `'${text.replaceAll("'", `'\\''`)}'`

/**
 * A lane agent's plugin-script line, run with its lane, so the scripts refuse another lane's writes. The agent
 * writes it so itself: the band refuses a goals.sh, topics.sh or lanes.sh line without it (relay-guard
 * scriptDenial) and never adds it, as auto mode refuses a call changed after it reviewed it.
 */
export function withLane(command: string, lane: string): string {
  return `export ORCHESTRATOR_LANE=${shellQuoted(lane)}; ${command}`
}

/**
 * The labels a multi-select answer chose: the engine joins them with commas, so a label is chosen when it stands
 * whole between the answer's start, its commas and its end. Words typed under "Other" choose none.
 */
export function chosenLabels(answer: string, labels: readonly string[]): string[] {
  const escaped = (label: string) => label.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  return labels.filter(label => new RegExp(`(?:^|,)\\s*${escaped(label)}\\s*(?:,|$)`).test(answer))
}

const twoDigits = (value: number) => String(value).padStart(2, '0')

/** The local date as the daily log names it, YYYY-MM-DD. */
export function dayOf(ms: number): string {
  const date = new Date(ms)
  return `${date.getFullYear()}-${twoDigits(date.getMonth() + 1)}-${twoDigits(date.getDate())}`
}
