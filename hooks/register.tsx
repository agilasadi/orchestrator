import { atom, read, update } from 'claude-code'
import type {
  AgentInfo,
  EngineInterface,
  PromptSubmitAttachment,
  PromptSubmitInput,
  PromptSubmitResult,
  Register,
  RenderSurface,
  ThemeKey,
  Timer,
  ToolCallResult,
} from 'claude-code'

import type { Goal, Sloppy } from '../types'
import { agentMessages, deliveryOf, isHandBack, isRepeated } from './deliveries'
import { resolveLogsDir, resolveMode, resolveRefsDir } from './dirs'
import type { Mode } from './dirs'
import {
  bandOrder,
  goalSummary,
  goalText,
  hasNoAgent,
  isStalled,
  linkLabel,
  bringsBand,
  goalsList,
  liveSessionIds,
  needsAction,
  needsYou,
  pickedGoal,
  pickedGoalLine,
  prioritiesLine,
  sessionOfAgent,
  statusLabel,
  withLiveAgents,
  withStalls,
  worksGoal,
} from './goal-groups'
import {
  DAY,
  GENERAL,
  SILENT_END_MS,
  addressedWorker,
  chosenLabels,
  coordinatorDescription,
  dayEndLine,
  dayOf,
  handBackRun,
  isLiveStatus,
  isSilentEnd,
  isStuck,
  laneDelivery,
  laneKey,
  laneOfCoordinator,
  laneOfWorker,
  lanePrompt,
  laneSignal,
  stopAnswer,
  stopNote,
} from './lanes'
import type { DayEnd, LaneRun, LaneSignal, StopHold, WorkerSpawn, WorkerWatch } from './lanes'
import { fitNote, fitWhole, hasLinks, noteParts, noteText } from './note-links'
import type { NotePart } from './note-links'
import {
  answerForward,
  coordinatorBody,
  tellForward,
  timeOf,
  userForward,
  workerEndedForward,
  workerForward,
} from './relay'
import type { Ask, AskQuestion } from './relay'
import {
  COORDINATOR_TYPE,
  WORKER_TYPE,
  WORKER_TYPES,
  isCoordinatorsOwn,
  laneDenial,
  ownPaths,
  pageDenial,
  relayDenial,
  scriptDenial,
  sharedDenial,
  sloppyDenial,
} from './relay-guard'
import type { OwnPaths } from './relay-guard'
import { goalsFileName, parseGoals, replyFileName } from './parse-goals'
import { dayTitle } from './session-title'
import { highestPicture, imagesFolder, isUserFolder, pictureLines, picturesAfter, tmpBase } from './pictures'
import { isInFolder, openCommands } from './ref-files'
import { DEFAULT_REPLY_CAP, bandTurnArgs, lastReplyLine, replyWarnings } from './reply-check'
import { isTypingSlashCommand } from './slash-token'

const goals = atom({ plugin: 'coordinator', key: 'goals' } as const, [])
const agentIds = atom({ plugin: 'coordinator', key: 'agentIds' } as const, [])
const finishedIds = atom({ plugin: 'coordinator', key: 'finishedIds' } as const, [])
const liveLanes = atom({ plugin: 'coordinator', key: 'liveLanes' } as const, [])
const isFolded = atom({ plugin: 'coordinator', key: 'isFolded' } as const, true)
const showsAll = atom({ plugin: 'coordinator', key: 'showsAll' } as const, false)
const isCoordinator = atom({ plugin: 'coordinator', key: 'isCoordinator' } as const, false)
const isTypingCommand = atom({ plugin: 'coordinator', key: 'isTypingCommand' } as const, false)
const clientFault = atom({ plugin: 'coordinator', key: 'clientFault' } as const, null)
const copied = atom({ plugin: 'coordinator', key: 'copied' } as const, null)
const replyCheck = atom({ plugin: 'coordinator', key: 'replyCheck' } as const, [])
const viewDenied = atom({ plugin: 'coordinator', key: 'viewDenied' } as const, [])
// The goals showing as stalled, `<name> <since>`: the poll sets it, so the band redraws when one stalls.
const stalls = atom({ plugin: 'coordinator', key: 'stalls' } as const, [])
const viewNotice = atom({ plugin: 'coordinator', key: 'viewNotice' } as const, null)
const openFailed = atom({ plugin: 'coordinator', key: 'openFailed' } as const, null)
const liveSessions = atom({ plugin: 'coordinator', key: 'liveSessions' } as const, [])
// Shared mode: the band shows in a session once it joins the day's work: a ticket or PR link sent there, the day
// taken there, or /coordinator:list. A session working a goal shows it regardless.
const hasJoined = atom({ plugin: 'coordinator', key: 'hasJoined' } as const, false)
// This session's copy of the kill switch, so the band redraws when it flips.
const isOffNow = atom({ plugin: 'coordinator', key: 'isOff' } as const, false)
// The relaying session at direct work since /coordinator:sloppy, null while it relays. Per session: a restart relays.
const sloppy = atom({ plugin: 'coordinator', key: 'sloppy' } as const, null)

const LOG_NAME = /^\d{4}-\d{2}-\d{2}\.md$/
const COORDINATOR_SESSION_FILE = '.coordinator-session'
const START_COMMAND = 'coordinator:start'
const END_COMMAND = 'coordinator:end'
const SESSIONS_FOLDER = '.sessions'
const THIS_SESSION_LABEL = 'this session'
const OTHER_SESSION_LABEL = 'other session'
const SESSION_RULES = 'assets/session-rules.md'
const END_WORDS = /(^|\s)\/coordinator:end(\s|$)/
const FAULT_FILE = '.coordinator-faults.log'
const AGENTS_FILE = '.agents.tsv'
const LANES_FOLDER = '.lanes'
const OLD_FAULT_FILE = '.coordinator-goals-faults.log'
const COPIED_MS = 2000
const COPIED_LABEL = 'copied'
const EXPAND_LABEL = '▾'
const COLLAPSE_LABEL = '▴'
const LIST_COMMAND = 'coordinator:list'
const OFF_COMMAND = 'coordinator:off'
const ON_COMMAND = 'coordinator:on'
// The kill switch, kept in the plugin's store, so it holds in every session and across restarts.
const OFF_KEY = 'isOff'
const OFF_ANSWER = `Coordinator off in every session: no band, no goals or rules beside your messages, no guards. /${ON_COMMAND} turns it back on.`
const ON_ANSWER = `Coordinator on again; the band shows from the next message.`
const STOP_COMMAND = 'coordinator:stop'
const SLOPPY_COMMAND = 'coordinator:sloppy'
const SLOPPY_RULES = 'assets/sloppy-rules.md'
const SLOPPY_ON = `Sloppy on: what you type now goes to this session's model, which works on it directly. The lanes keep `
  + `running; their replies and questions wait until you leave with /${SLOPPY_COMMAND}.`
const SLOPPY_SHARED = 'Shared mode already works in every session directly: nothing changed.'
const SLOPPY_ELSEWHERE = 'Only the relaying session has a sloppy mode: nothing changed.'
// The hold /coordinator:stop leaves, in the plugin's store, so a reload does not start the stopped lanes again.
const STOP_KEY = 'stopHold'
const LESS_LABEL = 'show less'
const POLL_MS = 5000
const SLASH_POLL_MS = 300
const MAX_SHOWN = 6
const COPY_KEY_PREFIX = 'copy:'
const PICK_KEY_PREFIX = 'pick:'
const MORE_KEY = 'more'
const LESS_KEY = 'less'
const RADIO_ON = '◉'
const RADIO_OFF = '○'
const COPY_LABEL = '⿻'
const AGENT_LABEL = 'agent'
const CANT_OPEN_LABEL = "can't open"
const OPEN_LABEL = 'open'
const OPEN_KEY_PREFIX = 'open:'
const HEADER_OPEN_KEY = 'open'
const LIST_ROWS = [
  { name: 'topics', text: 'Active topics', file: 'topics.md' },
  { name: 'releases', text: 'Releases', file: 'releases.md' },
] as const
const LIST_KEY_PREFIX = 'list-'
const NO_AGENT_PREFIX = 'No agent: '
const NO_AGENT_ASK = ' (running, but its agent ended: set each with goals.sh)'
const LANE_PREFIX = 'Lane: '
const ALSO_PREFIX = 'Also sent to: '
const WHICH_GOAL_HEADER = 'Goal'
const NOT_A_GOAL_OPTION = 'Not a goal'
const MAX_QUOTED_WORDS = 60
const LAUNCH_DAY_LINE = 'Lanes: launch day'
const FORWARDED_MARK = '→'
const REPLY_ROW = 'REPLY'
const MAX_HEADER = 12
const GAP_CELLS = 2
const FINISHED_AGENT = ['completed', 'failed', 'killed']
// What you send yourself. `sdk` stays until desktop and VS Code prompts are known to come as `composer`: without it,
// seen may never be marked there and every reply keeps reprinting.
const TYPED: readonly string[] = ['composer', 'bridge', 'slack-ping', 'sdk']

type Palette = Record<'title' | 'titleWaiting' | 'muted', ThemeKey>

const DESKTOP: Palette = {
  title: 'text',
  titleWaiting: 'inactive',
  muted: 'inactive',
}

const TERMINAL: Palette = {
  title: 'text',
  titleWaiting: 'subtle',
  muted: 'subtle',
}

const ROW_HOVER = 'rgba(255,255,255,0.04)'
// About 1px: VS Code draws a spacing number as that many line heights, and a band line is about 15.5px.
const ROW_PADDING = 1 / 15.5

let loadedKey = ''
let loadedAgents = ''
let slashPoll: Timer | null = null
let logsSetting = ''
// The band's own answers for the next turns of the main loop, in place of a model request, first in first out.
const answersNext: string[] = []
type LaneAsk = { run: LaneRun; questions: AskQuestion[] }
// A lane's questions that came with a reply: asked when the main turn that prints the reply ends, so the dialog opens
// over it.
const asksAfterReply: LaneAsk[] = []
/** One delivery, or every message queued in it: whether a reply was printed, and the questions waiting for it. */
type Answering = { isReplyPrinted: boolean; asks: LaneAsk[] }
// This session's images folder once found, and the highest picture number already relayed or saved before the band
// loaded: a USER message carries only the pictures saved after it.
let pictures: { session: string; folder: string | null; seen: number } = { session: '', folder: null, seen: 0 }
let workspaceSetting = ''
// relay: one session relays every message to the lanes. shared: every session shows the band and works on its own.
let mode: Mode = 'relay'
const isShared = () => mode === 'shared'
// Shared mode: today's claim as day-claim.sh last printed it for this session, and the command, if any, that started
// the turn now running. Together they say whether this session may edit the daily log by hand.
type DayClaim = { result: string; holder: string | null; isLogOpen: boolean; closedAt: string | null }
let dayClaim: DayClaim | null = null
let turnCommand: string | null = null
// Shared mode: the title the day session takes when its turn ends.
let renameDue: string | null = null
// The sessions told where the rules are: the first prompt of each is asked to read them.
const toldRules = new Set<string>()
// Each lane's coordinator the band started or reached, by laneKey; rebuilt from the agent list after a reload.
const runs = new Map<string, LaneRun>()
// Every lane coordinator the band started or met, by agent id, the ones it has since replaced included.
const laneOfAgent = new Map<string, string>()
// Every worker the band launched, by agent id. The engine drops an ended agent from its list within minutes, while a
// send still resumes it: without these its own lane's message is refused as another lane's.
const launchedWorkers = new Map<string, AgentInfo>()
// Each worker the band launched, or found running after a reload, by agent id: a run that ends with no hand-back
// is told to its lane within seconds, so the lane can wake it.
const workerWatches = new Map<string, WorkerWatch>()
// The statuses of a worker in a turn: one listed so is not told about, whatever its watch says.
const WORKING = ['pending', 'running', 'waiting']
// The tool a worker reports through; typed loosely, as the engine's tool table may not name it.
const HAND_BACK_TOOL: string = 'SubagentHandback'
// Lanes whose coordinator is being started: the day barrier counts them before the list shows them.
const starting = new Set<string>()
// A lane's deliveries run one after another, so two messages for one lane never start two coordinators.
const laneQueues = new Map<string, Promise<void>>()
// Set by /coordinator:start while no lane runs: the model may launch the day lane, once, within that turn.
let canLaunchDay = false
// Set when /coordinator:end reaches the day lane: every other lane is held, and no worker starts, until the next
// /coordinator:start. Without it the inboxes held for the day lane would start their lanes the moment it closed.
let dayEnd: DayEnd | null = null
let lastRendered = ''
// The descriptions of the agents the band is spawning now, each counted: its own guards let these through.
const bandSpawns = new Map<string, number>()
// The agents the band is sending to now: its send reaches the engine as a SendMessage its own guard would refuse.
const bandSends = new Map<string, number>()
// Each lane's last moment of activity by its coordinator or workers, for the stalled mark.
const laneActivity = new Map<string, number>()
// Each inbox file sent to a coordinator and not settled yet: to whom, and when.
const sentFiles = new Map<string, { agentId: string; at: number }>()
// When each lane coordinator's latest model request began: a message sent after it was never read in that turn.
const stepStarts = new Map<string, number>()
// The briefs already launched: a SPAWN line sent twice starts one worker.
const launchedBriefs = new Set<string>()
// A message sent after a coordinator's last request is read in the turn the engine resumes it for; if none comes
// within this, the message goes back to its inbox.
const UNREAD_GRACE_MS = 30_000

// The started agent's id, or why none started. A spawn answered without its id (a hook standing in for core)
// is found as the one new agent of its description in the list.
async function bandSpawn($: EngineInterface, args: Parameters<EngineInterface['agent']['spawn']>[0]) {
  const description = args.description ?? ''
  const before = new Set((await $.agent.list()).map(agent => agent.id))
  bandSpawns.set(description, (bandSpawns.get(description) ?? 0) + 1)
  const started = await $.agent.spawn(args).finally(() => {
    const count = (bandSpawns.get(description) ?? 1) - 1
    if (count > 0) bandSpawns.set(description, count)
    else bandSpawns.delete(description)
  })
  if (started.agentId !== undefined || started.deny !== undefined) return started
  const listed = (await $.agent.list()).find(agent => agent.description === description && !before.has(agent.id))
  return listed === undefined ? { deny: 'no agent id' } : { agentId: listed.id }
}

const workerTypesOf = ($: EngineInterface) => WORKER_TYPES.map(name => `${$.plugin.name}:${name}`)

async function logsDir($: EngineInterface): Promise<string | null> {
  return resolveLogsDir(logsSetting, await $.env.get('ORCHESTRATOR_LOGS'), await $.env.get('HOME'))
}

// The file fileName names beside the logs folder's newest day, or null when that day has none.
async function besideNewestLog($: EngineInterface, fileName: (logName: string) => string) {
  const dir = await logsDir($)
  if (dir === null) return null
  const entries = (await $.fs.exists(dir)) ? await $.fs.list(dir) : []
  const newest = entries
    .filter(entry => LOG_NAME.test(entry.name))
    .sort((a, b) => a.name.localeCompare(b.name))
    .at(-1)
  const file = newest && entries.find(entry => entry.name === fileName(newest.name))
  return file === undefined ? null : { path: `${dir}/${file.name}`, mtimeMs: file.mtimeMs }
}

async function loadGoals($: EngineInterface): Promise<void> {
  const source = await besideNewestLog($, goalsFileName)
  const key = source === null ? '' : `${source.path}:${source.mtimeMs}`
  if (key === loadedKey) return

  loadedKey = key
  const text = source === null ? '' : await $.fs.read(source.path)
  await update($, goals, () => parseGoals(text))
}


async function loadAgents($: EngineInterface): Promise<void> {
  const agents = await $.agent.list()
  const isFinished = (status: string) => FINISHED_AGENT.includes(status)
  const live = agents.filter(agent => !isFinished(agent.status)).map(agent => agent.id)
  const finished = agents.filter(agent => isFinished(agent.status)).map(agent => agent.id)
  const isRelaying = await read($, isCoordinator)
  if (isRelaying) await syncRuns($, agents)
  if (isRelaying) await syncWorkers($, agents)
  const lanes = [...runs.values()].filter(run => run.endedAt === null).map(run => run.lane)
  const key = JSON.stringify([agents.map(agent => [agent.id, agent.status]), lanes])
  if (key === loadedAgents) return

  loadedAgents = key
  await update($, agentIds, () => live)
  await update($, finishedIds, () => finished)
  await update($, liveLanes, () => lanes)
  if (isRelaying) await writeAgentsFile($, agents)
}

// After a reload the band knows a running coordinator only from the list: its description names its lane. A
// coordinator stopped or failed without the band hearing its turn end gives its messages back to its lane.
async function syncRuns($: EngineInterface, agents: readonly AgentInfo[]): Promise<void> {
  const type = `${$.plugin.name}:${COORDINATOR_TYPE}`
  const now = await $.clock.now()
  await restoreRuns($, now, agents)
  for (const agent of agents) {
    const lane = laneOfCoordinator(agent, type)
    if (lane === null) continue
    const run = runs.get(laneKey(lane))
    if (run === undefined && isLiveStatus(agent.status)) {
      trackRun({ lane, agentId: agent.id, endedAt: null, handled: 0, activeAt: now })
    } else if (run?.agentId === agent.id && run.endedAt === null && ['failed', 'killed'].includes(agent.status)) {
      await endRun($, run, false)
    }
  }
}

// Each lane's latest coordinator, on disk, so a reload or a restart resumes it with its memory instead of starting
// its lane afresh. The day lane is left out: /coordinator:start launches it new each time.
const RUNS_FILE = 'runs.json'
let isRunsRestored = false
let savedRuns = ''

async function restoreRuns($: EngineInterface, now: number, agents: readonly AgentInfo[]): Promise<void> {
  if (isRunsRestored) return
  isRunsRestored = true
  const dir = await logsDir($)
  if (dir === null) return
  const text = await $.fs.read(`${dir}/${LANES_FOLDER}/${RUNS_FILE}`).catch(() => '')
  let saved: LaneRun[] = []
  try {
    saved = text === '' ? [] : (JSON.parse(text) as LaneRun[])
  } catch {
    await logFault($, `${RUNS_FILE} unreadable: each lane starts a fresh coordinator`)
  }
  for (const run of saved) {
    if (laneKey(run.lane) === DAY || runs.has(laneKey(run.lane))) continue
    const isLive = agents.some(agent => agent.id === run.agentId && isLiveStatus(agent.status))
    trackRun({ ...run, endedAt: isLive ? null : (run.endedAt ?? now) })
  }
  savedRuns = JSON.stringify(saved)
}

async function saveRuns($: EngineInterface): Promise<void> {
  const kept = [...runs.values()].filter(run => laneKey(run.lane) !== DAY)
  const text = JSON.stringify(kept)
  if (!isRunsRestored || text === savedRuns) return
  const dir = await logsDir($)
  if (dir === null) return
  savedRuns = text
  await $.fs.write(`${dir}/${LANES_FOLDER}/${RUNS_FILE}`, text).catch(() => {})
}

// A worker running when the band first sees it, after a reload, is watched from here on; one the list shows failed or
// killed while its run was watched has ended, whether or not its turn's end reached the band.
async function syncWorkers($: EngineInterface, agents: readonly AgentInfo[]): Promise<void> {
  const type = workerTypesOf($)
  for (const agent of agents) {
    const lane = laneOfWorker(agent, type)
    const watch = workerWatches.get(agent.id)
    if (lane !== null && watch === undefined && WORKING.includes(agent.status)) {
      watchWorker(agent.id, agent.description, lane)
    } else if (watch?.endedAt === null && ['failed', 'killed'].includes(agent.status)) {
      await endWorker($, agent.id, agent.status)
    }
  }
}

function watchWorker(agentId: string, description: string, lane: string): void {
  workerWatches.set(agentId, {
    lane, description, run: 1, endedAt: null, how: '', isHandedBack: false, calledHandBack: false, isTold: false,
    queuedHandBacks: [],
  })
}

// A worker's new run, woken by its lane: watched afresh, while the reports earlier runs sent stay theirs.
function startWorkerRun(watch: WorkerWatch): void {
  Object.assign(watch, {
    run: watch.run + 1, endedAt: null, how: '', isHandedBack: false, calledHandBack: false, isTold: false,
  })
}

// A hand-back filed in its lane belongs to the run that sent it: the oldest still queued, else the latest. Gives
// back a function that undoes the credit, for a filing that failed.
function creditHandBack(watch: WorkerWatch): () => void {
  const run = handBackRun(watch)
  const queued = watch.queuedHandBacks.shift()
  const wasHandedBack = watch.isHandedBack
  if (run === watch.run) watch.isHandedBack = true
  return () => {
    if (queued !== undefined) watch.queuedHandBacks.unshift(queued)
    watch.isHandedBack = wasHandedBack
  }
}

async function endWorker($: EngineInterface, agentId: string, how: string): Promise<void> {
  const watch = workerWatches.get(agentId)
  if (watch === undefined || watch.endedAt !== null) return
  Object.assign(watch, { endedAt: await $.clock.now(), how })
  $.clock.after(SILENT_END_MS, () => {
    tellSilentWorkers($).catch(() => {})
  })
}

// Each watched run that ended with no hand-back, past its grace, goes to its lane once: to day while day runs, as
// its results do. One listed as in a turn again was woken and is not told about. Nothing while the coordinator is
// off or this session no longer relays: a timer set before either still fires.
async function tellSilentWorkers($: EngineInterface): Promise<void> {
  if ((await isOff($)) || !(await read($, isCoordinator))) return
  const now = await $.clock.now()
  if (![...workerWatches.values()].some(watch => isSilentEnd(watch, now))) return
  const agents = await $.agent.list()
  for (const [agentId, watch] of workerWatches) {
    // Checked and marked with no await between: a timer and the poll running together tell each run once.
    if (!isSilentEnd(watch, now)) continue
    if (WORKING.includes(agents.find(agent => agent.id === agentId)?.status ?? '')) continue
    watch.isTold = true
    const time = timeOf(watch.endedAt ?? now)
    const lane = runs.get(DAY)?.endedAt === null ? DAY : watch.lane
    const brief = /^W(\d+)\b/.exec(watch.description)?.[1] ?? ''
    await logFault($, `${watch.description} (${agentId}) ended at ${time} (${watch.how}) with no hand-back: told ${lane}`)
    await deliver($, lane, workerEndedForward(agentId, watch.description, time, watch.how, launchedBriefs.has(brief)))
  }
}

// An agent of the band's that has sat waiting this long is messaged: the engine does not wake an agent when its own
// background work ends (probe, 22 Nov: still waiting minutes after its command printed), and a message does.
const WAITING_NUDGE_MS = 3 * 60_000
const WAITING_NUDGE = [
  'Band: you have been waiting 3 minutes. If background work you started has ended, read its output and carry on.',
  'If it is still running, end your turn again: the band checks back in 3 minutes.',
].join(' ')
// When each of the band's agents was first seen waiting, or last messaged for it.
const waitingSince = new Map<string, number>()

async function nudgeWaiting($: EngineInterface): Promise<void> {
  const now = await $.clock.now()
  const live = [...runs.values()].filter(run => run.endedAt === null).map(run => run.agentId)
  const ours = new Set([...workerWatches.keys(), ...live])
  const agents = await $.agent.list()
  for (const id of [...waitingSince.keys()]) {
    if (!agents.some(agent => agent.id === id && agent.status === 'waiting')) waitingSince.delete(id)
  }
  for (const agent of agents) {
    if (!ours.has(agent.id) || agent.status !== 'waiting') continue
    const since = waitingSince.get(agent.id)
    if (since === undefined) {
      waitingSince.set(agent.id, now)
      continue
    }
    if (now - since < WAITING_NUDGE_MS) continue
    waitingSince.set(agent.id, now)
    await logFault($, `${agent.description} (${agent.id}) waited ${Math.round((now - since) / 60_000)} min: messaged`)
    await sendAsBand($, agent.id, WAITING_NUDGE)
  }
}

// Only the relaying session's band writes it: any other session's would put its own agents in the lanes' view.
// The lanes have no ListAgents: this file is their view of the session's agents, one per line.
async function writeAgentsFile($: EngineInterface, agents: readonly AgentInfo[]): Promise<void> {
  const dir = await logsDir($)
  if (dir === null) return
  const header = ['id', 'type', 'description', 'status'].join('\t')
  const rows = agents.map(agent => [agent.id, agent.type, agent.description, agent.status].join('\t'))
  await $.fs.write(`${dir}/${AGENTS_FILE}`, [header, ...rows].map(row => `${row}\n`).join('')).catch(() => {})
}

async function openGoals($: EngineInterface): Promise<Goal[]> {
  const hasLane = (await read($, liveLanes)).length > 0
  const open = withLiveAgents(
    await read($, goals),
    await read($, agentIds),
    await read($, finishedIds),
    hasLane,
    await read($, liveSessions),
  )
  if (isShared()) return open
  const now = await $.clock.now()
  // A running goal first seen now counts from now: a reload never shows a stall it did not watch.
  for (const goal of open) {
    if (goal.state === 'running' && !laneActivity.has(laneKey(goal.name))) laneActivity.set(laneKey(goal.name), now)
  }
  return withStalls(open, goal => laneActivity.get(laneKey(goal.name)), now, timeOf)
}

// Anything a lane's coordinator or one of its workers does keeps its goal from showing as stalled.
async function noteActivity($: EngineInterface, agentId: string | undefined): Promise<void> {
  if (agentId === undefined) return
  const lane = runOfAgent(agentId)?.lane ?? workerWatches.get(agentId)?.lane
  if (lane !== undefined) laneActivity.set(laneKey(lane), await $.clock.now())
}

async function loadCoordinator($: EngineInterface): Promise<void> {
  const isThisSession = !isShared() && (await coordinatorSession($)) === (await $.session.id())
  if (isThisSession !== (await read($, isCoordinator))) {
    await update($, isCoordinator, () => isThisSession)
  }
  if (!isThisSession && (await read($, sloppy)) !== null) await setSloppy($, null)
}

async function load($: EngineInterface): Promise<void> {
  await loadCoordinator($)
  if (isShared()) await beat($)
  await loadGoals($)
  await loadAgents($)
  await syncSlashPoll($)
  const stalled = (await openGoals($)).filter(isStalled).map(goal => `${goal.name} ${goal.state}`)
  if (stalled.join('\n') !== (await read($, stalls)).join('\n')) await update($, stalls, () => stalled)
  if (!(await read($, isCoordinator))) return
  await stopStuck($)
  await tellSilentWorkers($)
  await nudgeWaiting($)
  await saveRuns($)
  await settleUnread($)
  await settleOrphans($)
  await pumpWaiting($)
}

async function noteSlashCommand($: EngineInterface, text: string, cursor: number): Promise<void> {
  const typing = isTypingSlashCommand(text, cursor)
  if (typing !== (await read($, isTypingCommand))) {
    await update($, isTypingCommand, () => typing)
  }
}

// VS Code never reports typing to the engine, so prompt.change misses a typed "/" there.
async function syncSlashPoll($: EngineInterface): Promise<void> {
  const hasBand = (await isBandShown($)) && (await read($, goals)).length > 0
  const shouldPoll = hasBand && (await $.session.surfaces()).includes('vscode')
  if (shouldPoll && slashPoll === null) {
    slashPoll = $.clock.every(SLASH_POLL_MS, () => {
      $.prompt.read().then(box => noteSlashCommand($, box.text, box.cursor)).catch(() => {})
    })
  } else if (!shouldPoll && slashPoll !== null) {
    slashPoll.cancel()
    slashPoll = null
  }
}

async function coordinatorSession($: EngineInterface): Promise<string | null> {
  const dir = await logsDir($)
  const file = `${dir}/${COORDINATOR_SESSION_FILE}`
  if (dir === null || !(await $.fs.exists(file))) return null
  return (await $.fs.read(file)).trim() || null
}

// The band draws in the relaying session; in shared mode, in each session that joined the day's work or works a goal.
async function isBandShown($: EngineInterface): Promise<boolean> {
  if (!isShared()) return read($, isCoordinator)
  return (await read($, hasJoined)) || worksGoal(await read($, goals), await $.session.id())
}

// Shared mode: this session's heartbeat, <logs>/.sessions/<id>, written each poll; the sessions that beat within the
// last minute are the live ones, whose goals stay running on every band.
async function beat($: EngineInterface): Promise<void> {
  const dir = await logsDir($)
  if (dir === null) return
  const now = await $.clock.now()
  await $.fs.write(`${dir}/${SESSIONS_FOLDER}/${await $.session.id()}`, `${new Date(now).toISOString()}\n`)
    .catch(() => {})
  const beats = (await $.fs.list(`${dir}/${SESSIONS_FOLDER}`).catch(() => []))
    .filter(entry => entry.kind === 'file')
  const live = liveSessionIds(beats, now)
  const known = await read($, liveSessions)
  if (JSON.stringify(live) !== JSON.stringify(known)) await update($, liveSessions, () => live)
}

// day-claim.sh for this session: today's claim, taken when nobody holds it. Null when the script failed.
async function claimDay($: EngineInterface, action: 'claim' | 'reopen'): Promise<DayClaim | null> {
  const argv = ['bash', `${$.plugin.root}/scripts/day-claim.sh`, (await logsDir($)) ?? '', action, await $.session.id()]
  const ran = await $.process.run(argv).catch((error: unknown) => ({ exitCode: -1, stdout: '', stderr: String(error) }))
  if (ran.exitCode !== 0) {
    await logFault($, `day not claimed: ${ran.stderr.trim()}`)
    return null
  }
  const field = (name: string) => new RegExp(`^${name}: (.*)$`, 'm').exec(ran.stdout)?.[1]?.trim() ?? null
  return {
    result: field('day') ?? 'none',
    holder: field('session'),
    isLogOpen: field('log') === 'open',
    closedAt: field('closed'),
  }
}

// What the session's model is told about the day: whether it picks it up first, waits for the session that does,
// or finds it closed. Nothing once the day is open in another session.
function dayLine(claim: DayClaim | null): string | null {
  if (claim === null) return null
  if (claim.closedAt !== null) return `Day: closed at ${claim.closedAt} by /coordinator:end; /coordinator:start reopens it`
  const isMine = ['claimed', 'mine'].includes(claim.result)
  if (isMine && !claim.isLogOpen) {
    return 'Day: you are the day session: run the Day pickup in the rules first, then this message'
  }
  if (isMine) return 'Day: you are the day session; today\'s log is open'
  if (!claim.isLogOpen) {
    return `Day: session ${claim.holder ?? 'another'} is picking the day up; write goals once today's log exists`
  }
  return null
}

// The session that takes the day (shared mode) or ran /coordinator:start (relay) is named for it, as /rename would,
// when that turn ends: the host refuses command.run from prompt.submit, whose turn it would wait on. Refused there
// too, the band says the line to type.
async function renameDaySession($: EngineInterface): Promise<void> {
  renameDue = dayTitle(new Date(await $.clock.now()))
}

function runDueRename($: EngineInterface): void {
  const title = renameDue
  if (title === null) return
  renameDue = null
  $.command.run({ command: 'rename', args: title }).catch(async (error: unknown) => {
    await logFault($, `day session not renamed: ${String(error)}`)
    $.ui.toast(`Name this day session: /rename ${title}`)
  })
}

// The daily log is edited by hand only by the day session, or in a turn /coordinator:start or :end started.
function canEditLog(): boolean {
  const isDaySession = dayClaim !== null && ['claimed', 'mine'].includes(dayClaim.result)
  return isDaySession || turnCommand === START_COMMAND || turnCommand === END_COMMAND
}

// Shared mode: the session's own model takes every message. The band only claims the day and says, beside the
// prompt, where the rules are, which goal is picked, the priorities and the goals whose session is gone.
async function sharedSubmit(
  $: EngineInterface,
  e: PromptSubmitInput,
  next: (e: PromptSubmitInput) => Promise<PromptSubmitResult>,
): Promise<PromptSubmitResult> {
  if (e.origin.kind === 'task-notification' || e.origin.kind === 'peer') return next(e)
  turnCommand = e.command?.name ?? null
  const id = await $.session.id()
  if (turnCommand === LIST_COMMAND) {
    await update($, hasJoined, () => true)
    await loadGoals($)
    answersNext.push(goalsList(bandOrder(await openGoals($))))
    return next(e)
  }
  if (bringsBand(e.text, await read($, goals))) await update($, hasJoined, () => true)
  dayClaim = (await claimDay($, 'claim')) ?? dayClaim
  const isTaken = dayClaim?.result === 'claimed'
  const closedAt = dayClaim?.closedAt ?? null
  const isReopened = turnCommand === START_COMMAND && closedAt !== null
  if (isReopened) dayClaim = (await claimDay($, 'reopen')) ?? dayClaim
  if (isTaken || isReopened) {
    await renameDaySession($)
    await update($, hasJoined, () => true)
  }
  await loadGoals($)
  const isFirst = !toldRules.has(id)
  toldRules.add(id)
  const rules = `${$.plugin.root}/${SESSION_RULES}`
  const ended = (await openGoals($)).filter(hasNoAgent).map(goal => goal.name)
  const lines = [
    `Coordinator: shared mode · your goal agent: session:${id} · rules: ${rules}` +
      (isFirst ? ' (read them before your first write)' : ''),
    `Logs: ${(await logsDir($)) ?? 'none'} · today's log: ${(await todayLog($)) ?? 'none'}`,
    pickedGoalLine(await read($, goals)),
    prioritiesLine(await read($, goals)),
    ...(ended.length === 0 ? [] : [`${NO_AGENT_PREFIX}${ended.join(', ')} (running, but its session ended)`]),
    ...[dayLine(dayClaim)].filter(line => line !== null),
  ]
  return next({ ...e, context: [...(e.context ?? []), ...lines] })
}

// Reads the kill switch from the store, where any session may have flipped it, and keeps this session's copy in step.
async function isOff($: EngineInterface): Promise<boolean> {
  const off = (await $.store.get(OFF_KEY)) === true
  if (off !== (await read($, isOffNow))) await update($, isOffNow, () => off)
  return off
}

async function setOff($: EngineInterface, off: boolean): Promise<void> {
  if (off) await $.store.set(OFF_KEY, true)
  else await $.store.delete(OFF_KEY)
  await update($, isOffNow, () => off)
  if (off) await setSloppy($, null)
  if (off && slashPoll !== null) {
    slashPoll.cancel()
    slashPoll = null
  }
}

const countOf = (n: number, one: string, many: string) => (n === 0 ? null : `${n} ${n === 1 ? one : many}`)

// The status line while the relaying session works directly: since when, and what its lanes left waiting.
function sloppyStatus(held: Sloppy): string {
  const waiting = [countOf(held.replies, 'reply', 'replies'), countOf(held.asks.length, 'question', 'questions')]
    .filter(part => part !== null)
  const parts = [`Sloppy since ${held.since}`, ...(waiting.length === 0 ? [] : [`${waiting.join(', ')} waiting`])]
  return [...parts, `/${SLOPPY_COMMAND} returns to relay`].join(' · ')
}

async function setSloppy($: EngineInterface, held: Sloppy | null): Promise<void> {
  await update($, sloppy, () => held)
  $.ui.status(held === null ? undefined : sloppyStatus(held))
}

async function changeSloppy($: EngineInterface, change: (held: Sloppy) => Sloppy): Promise<void> {
  await update($, sloppy, held => (held === null ? null : change(held)))
  const held = await read($, sloppy)
  $.ui.status(held === null ? undefined : sloppyStatus(held))
}

// What goes beside a prompt typed while sloppy: the model works on it itself, with the band's goal lines.
async function sloppyLines($: EngineInterface, held: Sloppy): Promise<string[]> {
  const rules = `${$.plugin.root}/${SLOPPY_RULES}`
  return [
    `Sloppy since ${held.since} (/${SLOPPY_COMMAND}): work directly on what the user types, with any tool or subagent; `
      + `"this session only relays" holds again once the user leaves sloppy · rules: ${rules}`
      + (held.isToldRules ? '' : ' (read them before your first write)'),
    `Logs: ${(await logsDir($)) ?? 'none'} · today's log: ${(await todayLog($)) ?? 'none'}`,
    pickedGoalLine(await read($, goals)),
    prioritiesLine(await read($, goals)),
  ]
}

// What goes beside the prompt that leaves sloppy: each goal worked on hears what happened through its lane, then the
// lanes' reply that waited is printed.
async function sloppyEndLines($: EngineInterface, held: Sloppy, isOwnTurn: boolean): Promise<string[]> {
  const log = (await todayLog($)) ?? "<today's log>"
  const send = `bash ${$.plugin.root}/scripts/lanes.sh ${log} send "<goal>" --text "<what happened>"`
  const reply = held.replies > 0 ? await renderReply($, false) : null
  if (reply !== null) await markShown($, isOwnTurn, true)
  return [
    `Sloppy ending (on since ${held.since}): tell each goal this session worked on since then what was done, decided `
      + `and left open, one message a goal, each alone on its line: ${send}. Work no goal covers goes to general. `
      + 'Then answer in one line naming the lanes told, or "Nothing to tell." Relay is back when this turn ends.',
    ...(reply === null ? [] : [`Then end the answer with the lanes' reply that waited, word for word:\n${reply}`]),
  ]
}

// The end of the turn that left sloppy: the band relays again and the lanes' questions that waited open now. A turn
// cut short leaves sloppy on, so the write-back it never finished can be asked for again.
async function endSloppy($: EngineInterface, reason: string): Promise<void> {
  const held = await read($, sloppy)
  if (held === null || !held.isEnding) return
  if (reason !== 'answer') return changeSloppy($, current => ({ ...current, isEnding: false }))
  await setSloppy($, null)
  for (const ask of held.asks) await askLane($, ask.lane, ask.questions)
}

async function copyGoal($: EngineInterface, goal: Goal, surface: RenderSurface): Promise<void> {
  const result = await $.ui.copy({ text: goalText(goal), surface })
  if (!result.isCopied) {
    $.ui.toast(`Not copied: ${result.reason}`)
    return
  }

  await update($, copied, () => goal.name)
  $.clock.after(COPIED_MS, () => {
    update($, copied, name => (name === goal.name ? null : name)).catch(() => {})
  })
}

function capOf(value: string | undefined, fallback: number): number {
  const cap = Number(value)
  return Number.isFinite(cap) && cap >= 0 ? cap : fallback
}

async function replyCap($: EngineInterface): Promise<number> {
  return capOf(await $.env.get('ORCHESTRATOR_REPLY_CAP'), DEFAULT_REPLY_CAP)
}

async function ownPathsOf($: EngineInterface): Promise<OwnPaths> {
  return ownPaths({
    logsDir: await logsDir($),
    home: await $.env.get('HOME'),
    builds: await $.env.get('ORCHESTRATOR_BUILDS'),
    refs: await $.env.get('ORCHESTRATOR_REFS'),
    paths: await $.env.get('ORCHESTRATOR_OWN_PATHS'),
  })
}

async function pickGoal($: EngineInterface, name: string): Promise<void> {
  await runGoals($, 'goal not picked', ['pick', name])
  await loadGoals($)
}

async function logFault($: EngineInterface, reason: string): Promise<void> {
  const dir = await logsDir($)
  if (dir === null) return
  const file = `${dir}/${FAULT_FILE}`
  const source = (await $.fs.exists(file)) ? file : `${dir}/${OLD_FAULT_FILE}`
  const earlier = (await $.fs.exists(source)) ? await $.fs.read(source) : ''
  const stamp = new Date(await $.clock.now()).toISOString()
  await $.fs.write(file, `${earlier}${stamp} ${reason}\n`).catch(() => {})
}

// goals.sh on the newest log. Never throws: a refusal, or a failure to run it, goes to the fault log.
async function runGoals($: EngineInterface, notDone: string, args: readonly string[]): Promise<void> {
  const script = `${$.plugin.root}/scripts/goals.sh`
  const ran = await besideNewestLog($, logName => logName)
    .then(log => (log === null ? null : $.process.run(['bash', script, log.path, ...args])))
    .catch((error: unknown) => ({ exitCode: -1, stderr: String(error) }))
  if (ran !== null && ran.exitCode !== 0) await logFault($, `${notDone}: ${ran.stderr.trim()}`).catch(() => {})
}

// A reply's threads count toward seen only when it was on screen before you began the message you send: pasted
// whole while the prompt was empty. Any other reply leaves them unseen, so the next reply carries them again.
async function markShown($: EngineInterface, isOwnTurn: boolean, isPasted: boolean): Promise<void> {
  const isShown = isOwnTurn && isPasted && (await $.prompt.read()).text.trim() === ''
  if (isShown) await runGoals($, 'reply not marked shown', ['shown', await $.session.id()])
}

// Seen only on today's log: before the start opens it, a seen on the evening's log clears a reply shown there before
// carry takes it to the new day. Each prompt's origin goes to the fault log, to learn what each surface stamps.
async function markSeen($: EngineInterface, origin: string): Promise<void> {
  const today = `${dayOf(await $.clock.now())}.md`
  const log = await besideNewestLog($, logName => (logName === today ? logName : '')).catch(() => null)
  const unmarked = !TYPED.includes(origin) ? 'not typed' : log === null ? "today's log is not open yet" : null
  await logFault($, `prompt from ${origin}: ${unmarked === null ? 'seen' : `not seen, ${unmarked}`}`)
  if (unmarked === null) await runGoals($, 'replies not marked seen', ['seen', await $.session.id()])
}

// Each question through the dialog the AskUserQuestion tool opens; a dismissed one answers `dismissed`.
async function askEach($: EngineInterface, ask: Ask): Promise<string[]> {
  const answers: string[] = []
  for (const question of ask.questions) {
    const options = (question.options ?? []).map(option => option.label)
    const header = question.header?.slice(0, MAX_HEADER)
    const multiSelect = question.multiSelect === true ? { multiSelect: true as const } : {}
    answers.push(await $.ui.ask(question.question, { options, header, ...multiSelect }).catch(() => 'dismissed'))
  }
  return answers
}

async function viewAgent($: EngineInterface, agentId: string, surface: RenderSurface): Promise<void> {
  const shown = await $.ui.view({ agentId })
  if (shown.deny === undefined) return

  await update($, viewNotice, () => agentId)
  await update($, viewDenied, denied => [...denied, agentId])
  await logFault($, `${surface} agent ${agentId} view: ${shown.deny}`)
  $.clock.after(COPIED_MS, () => {
    update($, viewNotice, notice => (notice === agentId ? null : notice)).catch(() => {})
  })
}

// Where the ref lands, every link resolved, when that is a file inside the references folder resolved the same way.
async function refFile($: EngineInterface, ref: string): Promise<string | null> {
  const dir = resolveRefsDir(await $.env.get('ORCHESTRATOR_REFS'), await logsDir($), await $.env.get('HOME'))
  if (dir === null) return null
  const resolved = (path: string) => $.fs.stat(path, { resolve: true }).catch(() => null)
  const [root, file] = await Promise.all([resolved(dir), resolved(`${dir}/${ref}`)])
  if (root?.realPath === undefined || file?.realPath === undefined || file.kind !== 'file') return null
  return isInFolder(file.realPath, root.realPath) ? file.realPath : null
}

async function openRef($: EngineInterface, name: string, ref: string, surface: RenderSurface): Promise<void> {
  const file = await refFile($, ref)
  const failures = file === null ? ['no file in the references folder'] : []
  for (const argv of file === null ? [] : openCommands(file, surface, await $.env.get('__CFBundleIdentifier'))) {
    const ran = await $.process.run(argv).catch((error: unknown) => ({ exitCode: -1, stderr: String(error) }))
    if (ran.exitCode === 0) return
    failures.push(`${argv.slice(0, -1).join(' ')}: ${ran.stderr.trim()}`)
  }

  await update($, openFailed, () => name)
  await logFault($, `${surface} open ${ref}: ${failures.join('; ')}`)
  $.clock.after(COPIED_MS, () => {
    update($, openFailed, failed => (failed === name ? null : failed)).catch(() => {})
  })
}

async function imagesFolderOf($: EngineInterface): Promise<string | null> {
  const session = await $.session.id()
  if (pictures.session !== session) pictures = { session, folder: null, seen: 0 }
  if (pictures.folder !== null) return pictures.folder
  const base = tmpBase(await $.env.get('CLAUDE_CODE_TMPDIR'))
  const folders = async (path: string) => (await $.fs.list(path).catch(() => [])).filter(entry => entry.kind === 'dir')
  for (const user of (await folders(base)).filter(entry => isUserFolder(entry.name))) {
    for (const project of await folders(`${base}/${user.name}`)) {
      const folder = imagesFolder(base, user.name, project.name, session)
      if (await $.fs.exists(folder)) return (pictures.folder = folder)
    }
  }
  return null
}

async function pictureNames($: EngineInterface, folder: string | null): Promise<string[]> {
  const entries = folder === null ? [] : await $.fs.list(folder).catch(() => [])
  return entries.filter(entry => entry.kind === 'file').map(entry => entry.name)
}

async function notePicturesSaved($: EngineInterface): Promise<void> {
  const folder = await imagesFolderOf($)
  pictures.seen = highestPicture(await pictureNames($, folder))
}

// The pictures saved since the last prompt, as the lines of its USER message. A count that differs from what the
// prompt reports goes to the fault log, to learn what each surface reports.
async function newPictureLines($: EngineInterface, attachments: readonly PromptSubmitAttachment[] | undefined) {
  const attached = (attachments ?? []).filter(attachment => attachment.type === 'image').length
  const folder = await imagesFolderOf($)
  const saved = picturesAfter(await pictureNames($, folder), pictures.seen)
  pictures.seen = saved.at(-1)?.number ?? pictures.seen
  if (attached !== saved.length) {
    await logFault($, `pictures: ${attached} attached, ${saved.length} saved in ${folder ?? 'no images folder'}`)
  }
  return pictureLines(saved.map(picture => `${folder}/${picture.name}`), attached, folder)
}

async function todayLog($: EngineInterface): Promise<string | null> {
  const dir = await logsDir($)
  return dir === null ? null : `${dir}/${dayOf(await $.clock.now())}.md`
}

// lanes.sh on today's log: its output, or null when it failed, the reason in the fault log.
async function lanesOut($: EngineInterface, args: readonly string[], stdin?: string): Promise<string | null> {
  const log = await todayLog($)
  if (log === null) return null
  const argv = ['bash', `${$.plugin.root}/scripts/lanes.sh`, log, ...args]
  const ran = await $.process.run(argv, stdin === undefined ? undefined : { stdin })
    .catch((error: unknown) => ({ exitCode: -1, stdout: '', stderr: String(error) }))
  if (ran.exitCode === 0) return ran.stdout.trim()
  await logFault($, `lanes.sh ${args.slice(0, 2).join(' ')}: ${ran.stderr.trim()}`)
  return null
}

const linesOf = (text: string | null) => (text ?? '').split('\n').filter(line => line !== '')

// Before today's log exists only the day lane can take a user's message: it opens the log. One that names no goal
// goes to every goal a model reads it as answering; the picked goal only when the model cannot say.
async function lanesFor($: EngineInterface, kind: 'user' | 'tell', words: string, picked: string | null) {
  const log = await todayLog($)
  if (kind === 'tell') return [(log === null ? null : await lanesOut($, ['route', kind, '--text', words])) || GENERAL]
  if (log === null || !(await $.fs.exists(log))) return [DAY]
  const named = await lanesOut($, ['route', kind, '--text', words])
  if (named !== null && named !== '' && named !== GENERAL) return [named]
  const read = named === GENERAL ? await modelLanes($, log, words) : null
  if (read !== null) return read
  const lane = await lanesOut($, ['route', kind, ...(picked === null ? [] : ['--picked', picked]), '--text', words])
  return [lane || GENERAL]
}

// pick-lane.sh's lanes, or the user's clicks among its options when the model is unsure; null when it failed.
async function modelLanes($: EngineInterface, log: string, words: string): Promise<string[] | null> {
  const ran = await $.process.run(['bash', `${$.plugin.root}/scripts/pick-lane.sh`, log, '--text', words])
    .catch((error: unknown) => ({ exitCode: -1, stdout: '', stderr: String(error) }))
  if (ran.exitCode !== 0) {
    await logFault($, `pick-lane.sh: ${ran.stderr.trim()}`)
    return null
  }
  const [picks = '', offered = ''] = ran.stdout.trim().split('\n')
  const [sureness, ...lanes] = picks.split('\t')
  const options = offered === '' ? [] : offered.split('\t')
  if (lanes.length === 0 || lanes.includes('')) return null
  if (sureness === 'sure' || options.length < 2) return lanes
  const labels = options.map(option => (option === GENERAL ? NOT_A_GOAL_OPTION : option))
  const quoted = words.length > MAX_QUOTED_WORDS ? `${words.slice(0, MAX_QUOTED_WORDS)}…` : words
  const question = `Which goals does "${quoted}" speak to?`
  const answer = await $.ui.ask(question, { options: labels, header: WHICH_GOAL_HEADER, multiSelect: true })
    .catch(() => 'dismissed')
  const chosen = chosenLabels(answer, labels).map(label => options[labels.indexOf(label)] ?? label)
  // Dismissed, or only words typed, the model's picks stand: the question is there to be clicked away.
  return chosen.length > 0 ? chosen : lanes
}

// Files the message in its lane's inbox, then has it delivered. False when it could not be filed.
async function deliver($: EngineInterface, lane: string, text: string): Promise<boolean> {
  const time = String(await $.clock.now())
  if ((await lanesOut($, ['inbox', 'add', lane, '--time', time], text)) === null) return false
  await pump($, lane)
  return true
}

function pump($: EngineInterface, lane: string): Promise<void> {
  const key = laneKey(lane)
  const queued = (laneQueues.get(key) ?? Promise.resolve())
    .then(() => pumpNow($, lane))
    .catch((error: unknown) => logFault($, `lane ${lane} not delivered: ${String(error)}`).catch(() => {}))
  laneQueues.set(key, queued)
  return queued
}

async function pumpWaiting($: EngineInterface): Promise<void> {
  for (const lane of await waitingLanes($)) await pump($, lane)
}

// The lanes with a message not delivered yet (lanes.sh inbox waiting), read without a process: the band polls it.
async function waitingLanes($: EngineInterface): Promise<string[]> {
  const dir = await logsDir($)
  const folders = dir === null ? [] : await $.fs.list(`${dir}/${LANES_FOLDER}`).catch(() => [])
  const waiting: string[] = []
  for (const folder of folders.filter(entry => entry.kind === 'dir')) {
    const inbox = await $.fs.list(`${dir}/${LANES_FOLDER}/${folder.name}/inbox`).catch(() => [])
    if (!inbox.some(entry => entry.kind === 'file' && entry.name.endsWith('.md'))) continue
    const name = (await $.fs.read(`${dir}/${LANES_FOLDER}/${folder.name}/name`).catch(() => '')).trim()
    if (name !== '') waiting.push(name)
  }
  return waiting
}

const liveLaneNames = () =>
  [...[...runs.values()].filter(run => run.endedAt === null).map(run => run.lane), ...starting]

// The band's own send: the resume it may cause passes the launch guard, and its SendMessage the relay guard.
async function sendAsBand($: EngineInterface, agentId: string, text: string) {
  bandSends.set(agentId, (bandSends.get(agentId) ?? 0) + 1)
  return $.session.send({ to: { agentId }, text }).finally(() => {
    const count = (bandSends.get(agentId) ?? 1) - 1
    if (count > 0) bandSends.set(agentId, count)
    else bandSends.delete(agentId)
  })
}

// An ended worker its coordinator messages is woken by the band, memory intact: the resume that SendMessage
// would start is refused like a launch.
async function wakeWorker($: EngineInterface, worker: AgentInfo, text: string): Promise<ToolCallResult> {
  const sent = await sendAsBand($, worker.id, text)
  if (!sent.isDelivered) {
    return { deny: `${$.plugin.name}: ${worker.description} not reached (${sent.reason ?? 'no reason'})` }
  }
  const message = `${worker.description} had ended: the band woke it with your message; its hand-back reaches you`
  return { result: { success: true, message } }
}

// The lane's undelivered messages go to its coordinator: the running one, the one that ended (resumed with
// its memory), or a fresh one, whose first message carries them. Each message travels by one channel only.
async function pumpNow($: EngineInterface, lane: string): Promise<void> {
  const key = laneKey(lane)
  if (starting.has(key) || (await stoppedAt($, lane)) !== null) return
  const files = linesOf(await lanesOut($, ['inbox', 'list', lane, '--unsent']))
  if (files.length === 0) return
  const isDayWaiting = key !== DAY && (dayEnd !== null || (await waitingLanes($)).includes(DAY))
  const now = await $.clock.now()
  const run = runs.get(key)
  const listed = run === undefined ? undefined : (await $.agent.list()).find(agent => agent.id === run.agentId)
  const tokens = listed?.tokenCount ?? 0
  const plan = laneDelivery(lane, run, liveLaneNames(), isDayWaiting, tokens)
  if (plan.kind === 'hold') return
  if (plan.kind === 'spawn' || run === undefined) return startLane($, lane, files, now)
  // Claimed before the next await, so the day barrier sees this lane running from here on.
  const endedAt = run.endedAt
  run.endedAt = null
  const texts = await Promise.all(files.map(file => $.fs.read(file)))
  const sent = await sendAsBand($, plan.agentId, texts.join('\n\n'))
  if (sent.isDelivered) {
    await markSent($, plan.agentId, files, now)
    Object.assign(run, { handled: run.handled + files.length, activeAt: now })
    return
  }
  await logFault($, `lane ${lane}: ${plan.agentId} not reached (${sent.reason ?? 'no reason'})`)
  // A running coordinator is never joined by a second one: the next poll tries it again.
  if (plan.kind === 'send') return
  Object.assign(run, { endedAt: endedAt ?? now, isRetired: true as const })
  return pumpNow($, lane)
}

async function startLane($: EngineInterface, lane: string, files: readonly string[], now: number): Promise<void> {
  const key = laneKey(lane)
  starting.add(key)
  const texts = await Promise.all(files.map(file => $.fs.read(file)))
  const paths = {
    root: $.plugin.root,
    workspace: workspaceSetting,
    logs: (await logsDir($)) ?? '',
    log: (await todayLog($)) ?? '',
  }
  const started = await bandSpawn($, {
    subagentType: `${$.plugin.name}:${COORDINATOR_TYPE}`,
    description: coordinatorDescription(lane),
    prompt: lanePrompt(lane, paths, texts),
  }).finally(() => starting.delete(key))
  if (started.agentId === undefined) {
    await logFault($, `lane ${lane} not started: ${started.deny}`)
    $.ui.toast(`The ${lane} lane did not start; its messages wait in its inbox`)
    return
  }
  trackRun({ lane, agentId: started.agentId, endedAt: null, handled: files.length, activeAt: now })
  await markSent($, started.agentId, files, now)
  // What arrived while it started waited in the inbox; it goes to the coordinator now, after this delivery.
  pump($, lane).catch(() => {})
}

async function markSent($: EngineInterface, agentId: string, files: readonly string[], at: number): Promise<void> {
  for (const file of files) sentFiles.set(file, { agentId, at })
  await lanesOut($, ['inbox', 'sent', agentId, ...files])
}

// Settles what was sent to an agent: done, back to the inbox, or every file of it when the band lost count.
async function settle($: EngineInterface, action: 'done' | 'back', agentId: string, files?: readonly string[]) {
  for (const file of files ?? [...sentFiles.keys()]) {
    if (sentFiles.get(file)?.agentId === agentId) sentFiles.delete(file)
  }
  const out = await lanesOut($, ['inbox', action, agentId, ...(files ?? [])])
  for (const dropped of linesOf(out).filter(line => line.startsWith('dropped: '))) {
    await logFault($, `a message failed three runs and was dropped: ${dropped.slice('dropped: '.length)}`)
    $.ui.toast('A message failed three times in its lane; it is in the lane\'s done folder as .failed')
  }
}

// A turn that ended on its answer read what was sent before its last request; anything later waits for the turn
// the engine resumes it for (settleUnread). One stopped or failed gives back all it was sent, and its lane starts
// afresh. Then whatever waits, the day lane's turn or messages held behind it, is delivered.
async function endRun($: EngineInterface, run: LaneRun, isDone: boolean): Promise<void> {
  run.endedAt = await $.clock.now()
  const sent = [...sentFiles].filter(([, to]) => to.agentId === run.agentId)
  if (!isDone) {
    run.isRetired = true
    await settle($, 'back', run.agentId)
  } else if (sent.length === 0) {
    await settle($, 'done', run.agentId)
  } else {
    const lastStep = stepStarts.get(run.agentId) ?? Number.POSITIVE_INFINITY
    const read = sent.filter(([, to]) => to.at <= lastStep).map(([file]) => file)
    if (read.length > 0) await settle($, 'done', run.agentId, read)
  }
  await loadAgents($)
  await pumpWaiting($)
}

// Messages sent after an ended coordinator's last request, with no turn resumed for them, go back to the inbox.
async function settleUnread($: EngineInterface): Promise<void> {
  const now = await $.clock.now()
  for (const run of runs.values()) {
    if (run.endedAt === null || now - run.endedAt < UNREAD_GRACE_MS) continue
    const unread = [...sentFiles].filter(([, to]) => to.agentId === run.agentId).map(([file]) => file)
    if (unread.length > 0) await settle($, 'back', run.agentId, unread)
  }
}

// After a reload the band no longer knows what it sent: a file sent to an agent no lane runs is settled by that
// agent's end, done when it completed, else back in the inbox.
async function settleOrphans($: EngineInterface): Promise<void> {
  const dir = await logsDir($)
  if (dir === null) return
  const known = new Set([...runs.values()].map(run => run.agentId))
  const agents = await $.agent.list()
  const orphans = new Set<string>()
  const folders = (await $.fs.list(`${dir}/${LANES_FOLDER}`).catch(() => [])).filter(entry => entry.kind === 'dir')
  for (const folder of folders) {
    for (const entry of await $.fs.list(`${dir}/${LANES_FOLDER}/${folder.name}/inbox`).catch(() => [])) {
      const agentId = /\.sent-([^.]+)$/.exec(entry.name)?.[1]
      if (agentId !== undefined && !known.has(agentId)) orphans.add(agentId)
    }
  }
  for (const agentId of orphans) {
    const status = agents.find(agent => agent.id === agentId)?.status
    if (status !== undefined && isLiveStatus(status)) continue
    await settle($, status === 'completed' ? 'done' : 'back', agentId)
  }
}

async function stopStuck($: EngineInterface): Promise<void> {
  const now = await $.clock.now()
  for (const run of runs.values()) {
    if (!isStuck(run, now)) continue
    run.activeAt = now
    await logFault($, `lane ${run.lane}: ${run.agentId} made no tool call for 15 minutes, stopping it`)
    const stopped = await $.tool.call({ tool: 'TaskStop', task_id: run.agentId } as never)
      .catch((error: unknown) => ({ isError: true, text: String(error) }))
    if ('isError' in stopped && stopped.isError === true) await endRun($, run, true)
  }
}

// When /coordinator:stop held this lane, or null once the user has written to it since, or /coordinator:start ran.
async function stoppedAt($: EngineInterface, lane: string): Promise<string | null> {
  const hold = ((await $.store.get(STOP_KEY).catch(() => undefined)) as StopHold | undefined) ?? null
  return hold === null || hold.released.includes(laneKey(lane)) ? null : hold.at
}

async function releaseLane($: EngineInterface, lane: string): Promise<void> {
  const hold = ((await $.store.get(STOP_KEY).catch(() => undefined)) as StopHold | undefined) ?? null
  if (hold === null || hold.released.includes(laneKey(lane))) return
  await $.store.set(STOP_KEY, { ...hold, released: [...hold.released, laneKey(lane)] }).catch(() => {})
}

// Stops every lane coordinator and worker that runs, and holds every lane until the user writes to it: without the
// hold a stopped coordinator's messages would start its lane afresh at once. Each stopped lane gets a note it reads
// first when it starts again. Gives back the answer.
async function stopAll($: EngineInterface): Promise<string> {
  const at = timeOf(await $.clock.now())
  await $.store.set(STOP_KEY, { at, released: [] } satisfies StopHold).catch(() => {})
  const agents = await $.agent.list()
  const isLive = (agentId: string) => agents.some(agent => agent.id === agentId && isLiveStatus(agent.status))
  const stopTask = (agentId: string) => $.tool.call({ tool: 'TaskStop', task_id: agentId } as never)
    .catch((error: unknown) => ({ isError: true, text: String(error) }))
  const workersOf = new Map<string, string[]>()
  const stoppedWorkers: string[] = []
  for (const [agentId, watch] of workerWatches) {
    if (watch.endedAt !== null || !isLive(agentId)) continue
    // Its end is the user's doing: no ENDED WITHOUT REPORT goes to its lane.
    watch.isTold = true
    await stopTask(agentId)
    const name = /^W\d+/.exec(watch.description)?.[0] ?? watch.description
    stoppedWorkers.push(name)
    workersOf.set(watch.lane, [...(workersOf.get(watch.lane) ?? []), name])
  }
  const stoppedLanes: string[] = []
  for (const run of runs.values()) {
    if (run.endedAt !== null || !isLive(run.agentId)) continue
    const stopped = await stopTask(run.agentId)
    if ('isError' in stopped && stopped.isError === true) await endRun($, run, false)
    stoppedLanes.push(run.lane)
  }
  for (const lane of new Set([...stoppedLanes, ...workersOf.keys()])) {
    await deliver($, lane, stopNote(at, workersOf.get(lane) ?? []))
  }
  await logFault($, `/coordinator:stop at ${at}: lanes ${stoppedLanes.join(', ') || 'none'}, workers `
    + `${stoppedWorkers.join(', ') || 'none'}`)
  return stopAnswer(at, stoppedLanes, stoppedWorkers)
}

const runOfAgent = (agentId: string) => [...runs.values()].find(run => run.agentId === agentId)

function trackRun(run: LaneRun): void {
  runs.set(laneKey(run.lane), run)
  laneOfAgent.set(run.agentId, run.lane)
}

// A lane's coordinator: the lane's current one, or an earlier one a fresh one replaced, whose hand-back or signal
// can arrive minutes after it ended. The earlier one is never resumed or settled again; it only speaks for its lane.
async function laneRunOf($: EngineInterface, agentId: string): Promise<LaneRun | undefined> {
  const current = runOfAgent(agentId)
  if (current !== undefined) return current
  const listed = (await $.agent.list()).find(agent => agent.id === agentId)
  const lane = laneOfAgent.get(agentId)
    ?? (listed === undefined ? null : laneOfCoordinator(listed, `${$.plugin.name}:${COORDINATOR_TYPE}`))
  return lane === null || lane === undefined
    ? undefined
    : { lane, agentId, endedAt: 0, handled: 0, activeAt: 0, isRetired: true }
}

// The engine's agents, then each launched worker it no longer lists, as ended.
async function listedOrLaunched($: EngineInterface): Promise<AgentInfo[]> {
  const listed = await $.agent.list()
  const unlisted = [...launchedWorkers.values()].filter(worker => !listed.some(agent => agent.id === worker.id))
  return [...listed, ...unlisted]
}

async function workerLanes($: EngineInterface): Promise<Map<string, string>> {
  const type = workerTypesOf($)
  const lanes = new Map<string, string>()
  for (const agent of await listedOrLaunched($)) {
    const lane = laneOfWorker(agent, type)
    if (lane !== null) lanes.set(agent.id, lane)
  }
  return lanes
}

// A worker's lane: its description, W<n> <lane>, while it is listed; else the goal that names it as its agent.
async function workerLaneOf($: EngineInterface, agentId: string): Promise<string | null> {
  const listed = (await workerLanes($)).get(agentId)
  return listed ?? (await read($, goals)).find(goal => goal.agentId === agentId)?.name ?? null
}

// The reply the user reads, printed by goals.sh: null when there is nothing new to show.
async function renderReply($: EngineInterface, isStatus: boolean): Promise<string | null> {
  const log = await besideNewestLog($, logName => logName)
  const picked = pickedGoal(await read($, goals))?.name ?? null
  const args = ['reply', ...(picked === null ? [] : ['--picked', picked]), isStatus ? '--status' : '--new']
  const ran = log === null ? null : await $.process.run(['bash', `${$.plugin.root}/scripts/goals.sh`, log.path, ...args])
    .catch((error: unknown) => ({ exitCode: -1, stdout: '', stderr: String(error) }))
  if (ran === null || ran.exitCode !== 0) {
    const isNothingNew = ran?.stderr.includes('nothing new') === true
    if (ran !== null && !isNothingNew) await logFault($, `reply not printed: ${ran.stderr.trim()}`)
    return null
  }
  const reply = ran.stdout.trim()
  if (reply === '' || reply === lastRendered) return null
  lastRendered = reply
  return reply
}

// Each SPAWN line's worker, named W<n> <its lane> so its result finds the lane, put on the lane's goal.
async function launchWorkers($: EngineInterface, run: LaneRun, spawns: WorkerSpawn[]) {
  if (dayEnd !== null) {
    const line = dayEndLine(dayEnd)
    await deliver($, run.lane, spawns.map(spawn => `SPAWN FAILED ${spawn.brief}: ${line}`).join('\n'))
    return 0
  }
  const stopped = await stoppedAt($, run.lane)
  if (stopped !== null) {
    const line = `Stopped at ${stopped} (/coordinator:stop): nothing starts until the user writes to this lane`
    await deliver($, run.lane, spawns.map(spawn => `SPAWN FAILED ${spawn.brief}: ${line}`).join('\n'))
    return 0
  }
  const failed: string[] = []
  const logs = (await logsDir($)) ?? ''
  let launched = 0
  for (const spawn of spawns) {
    if (launchedBriefs.has(spawn.brief)) {
      await logFault($, `the ${run.lane} lane sent SPAWN ${spawn.brief} again; its worker runs already`)
      continue
    }
    launchedBriefs.add(spawn.brief)
    const worker = { type: `${$.plugin.name}:${spawn.type ?? WORKER_TYPE}`, description: `W${spawn.brief} ${run.lane}` }
    const started = await bandSpawn($, {
      subagentType: worker.type,
      description: worker.description,
      prompt: `Your brief: ${logs}/briefs/${spawn.brief}.md`,
      ...(spawn.model === undefined ? {} : { model: spawn.model }),
    })
    if (started.agentId === undefined) {
      launchedBriefs.delete(spawn.brief)
      failed.push(`SPAWN FAILED ${spawn.brief}: ${started.deny}`)
      continue
    }
    launchedWorkers.set(started.agentId, { ...worker, id: started.agentId, status: 'completed' })
    if (!workerWatches.has(started.agentId)) watchWorker(started.agentId, worker.description, run.lane)
    launched += 1
    if (![GENERAL, DAY].includes(laneKey(run.lane))) {
      await runGoals($, `W${spawn.brief} not put on ${run.lane}`, ['set', run.lane, '--state', 'running', '--agent',
        started.agentId])
    }
  }
  if (failed.length > 0) await deliver($, run.lane, failed.join('\n'))
  return launched
}

// A lane's questions in the dialog under the day's Q number, the answers filed in the lane: what happened, in a few words.
async function askLane($: EngineInterface, lane: string, questions: AskQuestion[]): Promise<string> {
  const id = await lanesOut($, ['ask', 'add', lane, '--questions', JSON.stringify({ questions })])
  if (id === null) return `the ${lane} lane's question was not recorded`
  const ask: Ask = { id, questions }
  const answers = await askEach($, ask)
  await lanesOut($, ['ask', 'answered', id])
  await deliver($, lane, answerForward(ask, answers))
  return `${id} asked and answered`
}

// A lane's questions, kept only when question-shape.sh takes every one; else the ASK goes back unread with what is
// wrong. A check that could not run leaves them as they are.
async function shapeQuestions($: EngineInterface, lane: string, signal: LaneSignal): Promise<void> {
  if (signal.questions.length === 0) return
  const argv = ['bash', `${$.plugin.root}/scripts/question-shape.sh`, ...signal.questions.map(q => q.question)]
  const ran = await $.process.run(argv).catch((error: unknown) => ({ exitCode: -1, stdout: '', stderr: String(error) }))
  if (ran.exitCode === 0) return
  const wrong = ran.stdout.trim()
  if (ran.exitCode !== 1 || wrong === '') {
    await logFault($, `the ${lane} lane's questions went unchecked: ${ran.stderr.trim()}`)
    return
  }
  signal.unread.push(`ASK: ${wrong.split('\n').join('; ')}`)
  signal.questions = []
}

// One notification or agent's message: a lane's signal, a worker's result for its lane, or another session's tell.
async function answerDelivery(
  $: EngineInterface,
  e: PromptSubmitInput,
  isOwnTurn: boolean,
  answering: Answering,
  next: (e: PromptSubmitInput) => Promise<PromptSubmitResult>,
): Promise<PromptSubmitResult> {
  const delivery = deliveryOf(e.text)
  if (delivery === null) {
    const tell = tellForward(e.text)
    if (tell === null) return next(e)
    const [lane = GENERAL] = await lanesFor($, 'tell', tell, null)
    return (await deliver($, lane, tell)) ? { drop: `${$.plugin.name}: told the ${lane} lane` } : next(e)
  }
  if (isRepeated(delivery)) return { drop: `${$.plugin.name}: its report came as a message` }
  const run = await laneRunOf($, delivery.from)
  if (run === undefined) {
    // While the day lane runs it owns every goal, and the others are held: a result waiting for them would
    // never reach the /coordinator:end that asked its worker to wrap up.
    const workerLane = await workerLaneOf($, delivery.from)
    const lane = workerLane !== null && runs.get(DAY)?.endedAt === null ? DAY : workerLane
    if (lane === null) return next(e)
    // Credited before the filing, so the watch never takes a slow delivery for a silent end.
    const watch = workerWatches.get(delivery.from)
    const undo = watch !== undefined && isHandBack(delivery, e.text) ? creditHandBack(watch) : () => {}
    if (await deliver($, lane, workerForward(delivery, e.text))) {
      return { drop: `${$.plugin.name}: ${delivery.from}'s result went to the ${lane} lane` }
    }
    undo()
    return next(e)
  }
  const signal = laneSignal(delivery.kind === 'notification' ? delivery.report : coordinatorBody(e.text))
  await shapeQuestions($, run.lane, signal)
  if (signal.unread.length > 0) {
    await logFault($, `the ${run.lane} lane's ${signal.unread.join('; ')}`)
    await deliver($, run.lane, signal.unread.map(part => `UNREAD ${part}; send it again`).join('\n'))
  }
  const hasParts = signal.reply !== null || signal.questions.length > 0 || signal.spawns.length > 0
  if (!hasParts && signal.unread.length > 0) {
    return { drop: `${$.plugin.name}: the ${run.lane} lane's message went back unread` }
  }
  if (!hasParts && isHandBack(delivery, e.text)) {
    return { drop: `${$.plugin.name}: the ${run.lane} lane ended its turn` }
  }
  if (!hasParts) {
    await logFault($, `the ${run.lane} lane sent neither REPLY, ASK nor SPAWN`)
    return { drop: `${$.plugin.name}: the ${run.lane} lane's message was not a signal` }
  }
  const launched = signal.spawns.length > 0 ? await launchWorkers($, run, signal.spawns) : 0
  // While sloppy, nothing a lane says reaches the model's work: its reply stays unprinted, so its threads stay unseen.
  if ((signal.reply !== null || signal.questions.length > 0) && (await read($, sloppy)) !== null) {
    await changeSloppy($, held => ({
      ...held,
      replies: held.replies + (signal.reply === null ? 0 : 1),
      asks: signal.questions.length === 0 ? held.asks : [...held.asks, { lane: run.lane, questions: signal.questions }],
    }))
    const what = signal.reply === null ? 'question' : 'reply'
    return { drop: `${$.plugin.name}: the ${run.lane} lane's ${what} waits until sloppy ends` }
  }
  const reply = signal.reply === null ? null : await renderReply($, signal.reply.isStatus)
  if (reply !== null) answering.isReplyPrinted = true
  if (signal.questions.length > 0) {
    if (!answering.isReplyPrinted) return { drop: `${$.plugin.name}: ${await askLane($, run.lane, signal.questions)}` }
    answering.asks.push({ run, questions: signal.questions })
  }
  if (signal.reply === null) {
    return { drop: `${$.plugin.name}: ${launched} workers launched for the ${run.lane} lane` }
  }
  if (reply === null) return { drop: `${$.plugin.name}: nothing new to reply from the ${run.lane} lane` }
  await markShown($, isOwnTurn, true)
  if (!isOwnTurn) return next({ ...e, text: `${REPLY_ROW}\n${reply}` })
  await loadGoals($)
  const cap = await replyCap($)
  await update($, replyCheck, () => replyWarnings(reply, cap, reply))
  answersNext.push(reply)
  return next({ ...e, text: REPLY_ROW })
}

export const register: Register = (on, options) => {
  logsSetting = typeof options.logs === 'string' ? options.logs : ''
  workspaceSetting = typeof options.workspace === 'string' ? options.workspace : ''
  mode = resolveMode(typeof options.mode === 'string' ? options.mode : '', undefined)

  on('session.start', async ($, e, next) => {
    await update($, isFolded, () => true)
    await update($, showsAll, () => false)
    // The poll runs while off too, so a /coordinator:on in another session brings this one back.
    $.clock.every(POLL_MS, () => {
      isOff($).then(off => (off ? undefined : load($))).catch(() => {})
    })
    if (await isOff($)) return next(e)
    await notePicturesSaved($).catch(() => {})
    await load($)
    const held = await read($, sloppy)
    if (held !== null) $.ui.status(sloppyStatus(held))

    return next(e)
  })

  on('prompt.submit', async ($, e, next) => {
    const name = e.command?.name
    if (name === OFF_COMMAND || name === ON_COMMAND) {
      await setOff($, name === OFF_COMMAND)
      if (name === ON_COMMAND) await load($).catch(() => {})
      answersNext.push(name === OFF_COMMAND ? OFF_ANSWER : ON_ANSWER)
      return next(e)
    }
    if (await isOff($)) return next(e)
    if (name === SLOPPY_COMMAND && isShared()) {
      answersNext.push(SLOPPY_SHARED)
      return next(e)
    }
    if (isShared()) return sharedSubmit($, e, next)
    const dir = await logsDir($)
    const isStart = e.command?.name === START_COMMAND
    if (dir !== null && isStart) {
      await $.fs.write(`${dir}/${COORDINATOR_SESSION_FILE}`, await $.session.id()).catch(() => {})
      await update($, isCoordinator, () => true)
      await syncSlashPoll($).catch(() => {})
      await renameDaySession($)
    }

    if (!(await read($, isCoordinator))) {
      if (name === SLOPPY_COMMAND) answersNext.push(SLOPPY_ELSEWHERE)
      return next(e)
    }

    await loadAgents($).catch(() => {})
    // A delivery into a running turn (e.turnId set) is the model's to read: only a turn of its own is answered here.
    const isOwnTurn = e.turnId === undefined

    if (e.command?.name === STOP_COMMAND) {
      const answer = await stopAll($)
      if (!isOwnTurn) return { drop: `${$.plugin.name}: ${answer}` }
      answersNext.push(answer)
      return next(e)
    }

    if (name === SLOPPY_COMMAND) {
      const atWork = await read($, sloppy)
      if (atWork === null) {
        const since = timeOf(await $.clock.now())
        await setSloppy($, { since, replies: 0, asks: [], isToldRules: false, isEnding: false })
        if (!isOwnTurn) return { drop: `${$.plugin.name}: sloppy on` }
        answersNext.push(SLOPPY_ON)
        return next(e)
      }
      await changeSloppy($, current => ({ ...current, isEnding: true }))
      return next({ ...e, context: [...(e.context ?? []), ...(await sloppyEndLines($, atWork, isOwnTurn))] })
    }

    if (e.origin.kind === 'task-notification' || e.origin.kind === 'peer') {
      const messages = agentMessages(e.text)
      const answering: Answering = { isReplyPrinted: false, asks: [] }
      if (messages.length < 2) {
        const answered = await answerDelivery($, e, isOwnTurn, answering, next)
        asksAfterReply.push(...answering.asks)
        return answered
      }
      // Messages queued while main was busy arrive as one prompt: each is answered as if it came alone, or a
      // SPAWN or ASK sent after a REPLY is lost. Those with a reply go first, so an ASK waits for it.
      const hasReply = (text: string) => laneSignal(coordinatorBody(text)).reply !== null
      const passed: string[] = []
      const dropped: string[] = []
      for (const text of [...messages].sort((a, b) => Number(hasReply(b)) - Number(hasReply(a)))) {
        const answered = await answerDelivery($, { ...e, text }, isOwnTurn, answering, async event => ({
          text: event.text,
        }))
        if (answered.drop === undefined) passed.push(answered.text)
        else dropped.push(answered.drop)
      }
      asksAfterReply.push(...answering.asks)
      if (passed.length === 0) return { drop: dropped.join('; ') }
      return next({ ...e, text: [...new Set(passed)].join('\n') })
    }

    // While sloppy, what you type is the model's to work on, but for the plugin's own commands, which go on as ever.
    const atWork = await read($, sloppy)
    if (atWork !== null && e.command?.name.startsWith(`${$.plugin.name}:`) !== true) {
      await markSeen($, e.origin.kind)
      const lines = await sloppyLines($, atWork)
      await changeSloppy($, current => ({ ...current, isToldRules: true }))
      return next({ ...e, context: [...(e.context ?? []), ...lines] })
    }

    await markSeen($, e.origin.kind)
    const pictured = await newPictureLines($, e.attachments).catch(() => [])
    const picked = pickedGoalLine(await read($, goals))
    const ended = (await openGoals($)).filter(hasNoAgent).map(goal => goal.name)
    const noAgent = ended.length === 0 ? [] : [`${NO_AGENT_PREFIX}${ended.join(', ')}${NO_AGENT_ASK}`]
    const lastReply = await read($, replyCheck)
    await update($, replyCheck, () => [])
    const checked = lastReply.length === 0 ? [] : [lastReplyLine(lastReply)]
    if (lastReply.length > 0) await runGoals($, 'extra turn not logged', ['turn', 'add', ...bandTurnArgs(lastReply)])
    if (isStart) {
      dayEnd = null
      await $.store.delete(STOP_KEY).catch(() => {})
    }
    const dayLines = dayEnd === null ? [] : [dayEndLine(dayEnd)]
    const bandLines = [picked, prioritiesLine(await read($, goals)), ...noAgent, ...checked, ...dayLines]
    const command = e.command
    const words = command === undefined ? e.text : `/${command.name} ${command.args}`.trim()
    if (isStart) canLaunchDay = liveLaneNames().length === 0
    if (isStart && canLaunchDay) {
      // Held as starting until the model's launch or its turn's end, so no lane starts beside the pickup.
      starting.add(DAY)
      return next({ ...e, context: [...(e.context ?? []), ...bandLines, LAUNCH_DAY_LINE] })
    }
    const lanes = isStart ? [DAY] : await lanesFor($, 'user', words, pickedGoal(await read($, goals))?.name ?? null)
    const isDay = (lane: string) => laneKey(lane) === DAY
    if (lanes.some(isDay) && END_WORDS.test(words)) dayEnd = { since: timeOf(await $.clock.now()), closedAt: null }
    const time = timeOf(await $.clock.now())
    const filed: string[] = []
    for (const lane of lanes) {
      // Each lane hears where else the message went, so it answers only its own goal's part.
      const others = lanes.filter(other => other !== lane)
      const laneLines = [`${LANE_PREFIX}${lane}`, ...(others.length === 0 ? [] : [`${ALSO_PREFIX}${others.join(', ')}`])]
      await releaseLane($, lane)
      if (await deliver($, lane, userForward(time, words, pictured, [...bandLines, ...laneLines]))) filed.push(lane)
    }
    if (filed.length === 0) return next({ ...e, context: [...(e.context ?? []), ...bandLines] })
    const went = `${filed.join(' and ')} lane${filed.length === 1 ? '' : 's'}`
    // Typed while the session's own turn runs: the lane has it, and the model would only end its turn on it.
    if (!isOwnTurn) return { drop: `${$.plugin.name}: went to the ${went}` }
    const heldLanes = filed.filter(lane => !isDay(lane))
    const held = dayEnd === null || heldLanes.length === 0 ? '' : ` ${heldLanes.join(', ')}, held. ${dayEndLine(dayEnd)}`
    answersNext.push(`${FORWARDED_MARK}${held}`)
    return next(e)
  }).catch(($, e, next) => next(e))

  // A lane's coordinator resumed by a message starts a turn again: what it is given from now on is that turn's.
  on('turn.start', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    await noteActivity($, e.agentId)
    const run = e.agentId === undefined ? undefined : runOfAgent(e.agentId)
    if (run !== undefined) Object.assign(run, { endedAt: null, activeAt: await $.clock.now() })
    // A worker's new run, woken by its lane, is watched afresh.
    const watch = e.agentId === undefined ? undefined : workerWatches.get(e.agentId)
    if (watch !== undefined) startWorkerRun(watch)
    return next(e)
  })

  // Every turn end of a lane's coordinator settles what it was sent, a turn the engine resumed it for included;
  // the end of the main loop's turn after /coordinator:start without a launch frees the day lane's place.
  on('turn.complete', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    if (e.agentId === undefined) runDueRename($)
    for (const ask of e.agentId === undefined ? asksAfterReply.splice(0) : []) {
      await askLane($, ask.run.lane, ask.questions)
    }
    if (e.agentId === undefined) await endSloppy($, e.reason)
    const run = e.agentId === undefined ? undefined : runOfAgent(e.agentId)
    if (run !== undefined && laneKey(run.lane) === DAY && e.reason === 'answer' && dayEnd?.closedAt === null) {
      dayEnd = { ...dayEnd, closedAt: timeOf(await $.clock.now()) }
    }
    if (run !== undefined) await endRun($, run, e.reason === 'answer')
    if (e.agentId !== undefined) await endWorker($, e.agentId, e.reason)
    if (e.agentId === undefined && canLaunchDay) {
      canLaunchDay = false
      starting.delete(DAY)
      await pumpWaiting($)
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  // The band starts every lane but the day one, which the model launches at /coordinator:start for the session's
  // name, and every worker; a launch of either by a model is refused, so no lane ever has two coordinators.
  on('agent.spawn', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    // A resume of a finished agent reaches this hook too: one the band's own send causes passes like its spawns.
    const resumed = e.resume?.agentId
    const isBands = bandSpawns.has(e.description ?? '') || (resumed !== undefined && bandSends.has(resumed))
    if (!(await read($, isCoordinator)) || isBands) return next(e)
    // A resume continues an agent the band started, a worker or its lane's current coordinator, whoever wakes it:
    // it starts no second agent. Refused, the agent stays parked for good, as W11 did overnight on 21 Nov.
    const isOurs = (id: string) => launchedWorkers.has(id) || workerWatches.has(id) || runOfAgent(id) !== undefined
    if (resumed !== undefined && isOurs(resumed)) return next(e)
    if (workerTypesOf($).includes(e.subagentType ?? '')) {
      if (resumed !== undefined) {
        await logFault($, `resume of ${e.description ?? 'a worker'} (${resumed}) refused: not paused, not the band's`)
      }
      return { deny: `${$.plugin.name}: the band launches workers from a lane's SPAWN lines` }
    }
    if (e.subagentType !== `${$.plugin.name}:${COORDINATOR_TYPE}`) return next(e)
    const isDayRunning = runs.get(DAY)?.endedAt === null
    const others = liveLaneNames().filter(lane => laneKey(lane) !== DAY)
    if (e.description !== coordinatorDescription(DAY) || !canLaunchDay || isDayRunning || others.length > 0) {
      return { deny: `${$.plugin.name}: the band starts lanes itself; the day lane only after /coordinator:start` }
    }
    canLaunchDay = false
    const started = await next(e).finally(() => starting.delete(DAY))
    if (started.agentId !== undefined) {
      trackRun({ lane: DAY, agentId: started.agentId, endedAt: null, handled: 0, activeAt: await $.clock.now() })
    }
    pumpWaiting($).catch(() => {})
    return started
  }).catch(($, e, next) => (next.called ? next(e) : { deny: `${$.plugin.name}: the lane guard failed` }))

  // A forwarded prompt or a pasted reply needs no model: the band answers the turn's first request itself.
  // For a lane's coordinator it notes when each request began, where the engine runs this hook for it.
  on('turn.step', async function* ($, e, next) {
    if (e.agentId !== undefined && runOfAgent(e.agentId) !== undefined) stepStarts.set(e.agentId, await $.clock.now())
    await noteActivity($, e.agentId)
    if (e.agentId !== undefined || answersNext.length === 0 || e.index !== 0) return yield* next(e)
    const text = answersNext.shift() ?? ''
    yield { kind: 'text', index: 0, text }
    return { turnId: e.turnId, index: e.index, answer: text, toolUses: [], stopReason: 'end_turn', usage: null }
  })

  // A lane's agents run the plugin's scripts with their lane, which the scripts check each write against; every
  // other shell line goes on as written, or the user's permission rules would no longer match it.
  on('tool.call', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    await noteActivity($, e.agentId)
    if (isShared()) {
      const denial = sharedDenial(e, $.plugin.name, e.agentId === undefined && canEditLog())
      return denial === null ? next(e) : { deny: `${$.plugin.name}: ${denial}` }
    }
    if (!(await read($, isCoordinator))) return next(e)
    if (e.agentId !== undefined) {
      const watch = workerWatches.get(e.agentId)
      if (watch !== undefined && e.tool === HAND_BACK_TOOL && !watch.calledHandBack) {
        watch.calledHandBack = true
        watch.queuedHandBacks.push(watch.run)
      }
      // Before the lane is looked up: an agent a worker launched has none, and a topic's page is no agent's to write.
      const paged = pageDenial(e)
      if (paged !== null) return { deny: `${$.plugin.name}: ${paged}` }
      const run = runOfAgent(e.agentId)
      const workers = await workerLanes($)
      const lane = run?.lane ?? workers.get(e.agentId)
      if (lane === undefined) return next(e)
      if (run !== undefined) run.activeAt = await $.clock.now()
      if (run !== undefined && e.tool === 'SendMessage' && typeof e.to === 'string') {
        const worker = addressedWorker(await listedOrLaunched($), workerTypesOf($), run.lane, e.to)
        if (worker !== undefined && !isLiveStatus(worker.status)) return wakeWorker($, worker, e.message)
        // Never rewritten: auto mode refuses a call changed after it reviewed it ("no verdict").
        if (worker !== undefined && e.to !== worker.id) {
          return { deny: `${$.plugin.name}: ${worker.description} is running: SendMessage to "${worker.id}"` }
        }
      }
      const denial = run === undefined ? scriptDenial(e, lane) : laneDenial(e, run.lane, workers)
      if (denial !== null) return { deny: `${$.plugin.name}: ${denial}` }
      return next(e)
    }
    if (e.tool === 'Agent' && bandSpawns.has(String(e.description))) return next(e)
    await loadAgents($).catch(() => {})
    const laneAgents = [...runs.values()].map(run => run.agentId)
    const guard = { laneAgents, canLaunchDay, bandSendsTo: [...bandSends.keys()] }
    const isSloppy = (await read($, sloppy)) !== null
    const denial = isSloppy ? sloppyDenial(e, $.plugin.name, guard) : relayDenial(e, $.plugin.name, guard)
    return denial === null ? next(e) : { deny: `${$.plugin.name}: ${denial}` }
  }).catch(($, e, next) => (next.called ? next(e) : { deny: `${$.plugin.name}: the relay guard failed` }))

  // No skill grant covers a lane coordinator's bookkeeping, nor a shared-mode or sloppy session's, so its scripts and
  // its own files pass here.
  // The call's arguments sit under `input` here, unlike at tool.call.
  on('tool.check', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    const isOwnWork = e.agentId === undefined && (isShared() || (await read($, sloppy)) !== null)
    if (!isOwnWork && (e.agentId === undefined || runOfAgent(e.agentId) === undefined)) return next(e)
    const call = { tool: e.tool, ...(typeof e.input === 'object' && e.input !== null ? e.input : {}) }
    return isCoordinatorsOwn(call, await ownPathsOf($)) ? { decision: 'allow' } : next(e)
  }).catch(($, e, next) => (next.called ? next(e) : { decision: 'deny' }))

  on('ui.fault', async ($, e, next) => {
    const reason = `${e.surface} ${e.element} ${e.phase}: ${e.reason}`
    await update($, clientFault, () => reason)
    await logFault($, reason)

    return next(e)
  })

  on('ui.message', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    if (e.element.startsWith(PICK_KEY_PREFIX)) {
      await pickGoal($, e.element.slice(PICK_KEY_PREFIX.length))
    }
    if (e.element === MORE_KEY || e.element === LESS_KEY) {
      await update($, showsAll, () => e.element === MORE_KEY)
    }
    const name = e.element.startsWith(COPY_KEY_PREFIX) ? e.element.slice(COPY_KEY_PREFIX.length) : null
    const goal = (await read($, goals)).find(each => each.name === name)
    if (goal !== undefined) {
      await copyGoal($, goal, e.surface)
    }

    return next(e)
  })

  on('prompt.change', async ($, e, next) => {
    if (await read($, isOffNow)) return next(e)
    await noteSlashCommand($, e.text, e.cursor)

    return next(e)
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const stored = await read($, goals)
    const live = await read($, agentIds)
    await read($, stalls) // read so the band redraws when a goal stalls
    const open = await openGoals($)
    const isHidden = (await read($, isOffNow)) || !(await isBandShown($)) || (await read($, isTypingCommand))
    if (e.props.hasSurvey || open.length === 0 || isHidden) {
      return next(e)
    }

    const elements = $.ui.resolve(e)
    const { Box, Button, Link, Text } = elements
    const isTerminal = e.surface === 'terminal'
    const canDraw = e.surface === 'desktop' && (await read($, clientFault)) === null
    const Client = canDraw && 'Client' in elements ? elements.Client : null
    const palette = isTerminal ? TERMINAL : DESKTOP
    const isFoldedNow = await read($, isFolded)
    const spacing = isTerminal ? {} : ({ rowGap: 'xs' } as const)
    const rowSpacing = isTerminal ? {} : { paddingY: ROW_PADDING }
    const foldLabel = isFoldedNow ? EXPAND_LABEL : COLLAPSE_LABEL

    const picked = pickedGoal(open)
    const linked = (parts: NotePart[]) => parts.every(part => part.href === null)
      ? parts.map(part => part.text).join('')
      : parts.map((part, index) =>
          part.href === null ? part.text : <Link key={`link-${index}`} href={part.href}>{part.text}</Link>)
    const failedOpen = await read($, openFailed)
    const openButton = ({ name, ref }: Goal, key: string) => ref === undefined ? [] : [
      <Button
        key={key}
        label={failedOpen === name ? CANT_OPEN_LABEL : OPEN_LABEL}
        plain
        dimColor
        onPress={() => openRef($, name, ref, e.surface)}
      />,
    ]
    // Only the terminal's bodyColumns is the drawn width; a cut from it elsewhere leaves most of the row empty.
    const roomBeside = (fixed: readonly string[]) => !isTerminal
      ? Infinity
      : e.props.bodyColumns - fixed.reduce((cells, text) => cells + [...text].length + GAP_CELLS, 0)
    const muted = (key: string, text: string, beside: readonly string[]) => (
      <Box key={key} flexShrink={1} minWidth={0} overflow="hidden">
        <Text size="caption" color={palette.muted} wrap="truncate-end">
          {linked(fitNote(text, roomBeside(beside)))}
        </Text>
      </Box>
    )
    const summary = (namesInProgress = false) => goalSummary(open, namesInProgress)
    const pickedLead = (goal: Goal) => {
      const action = goal.note ?? goal.name
      const beside = [noteText(action), ...(goal.ref === undefined ? [] : [OPEN_LABEL]), foldLabel]
      const pieces = goal.note === null ? [summary()] : [linkLabel(goal), summary()]
      const context = fitWhole(pieces, roomBeside(beside))
      return [
        <Box key="action" flexShrink={1} minWidth={0} overflow="hidden">
          <Text size="caption" color={palette.title} wrap="truncate-end">{linked(noteParts(action))}</Text>
        </Box>,
        ...(context === '' ? [] : [
          <Box key="context" width={0} flexGrow={1} minWidth={0} overflow="hidden">
            <Text size="caption" color={palette.muted} wrap="truncate-end">{context}</Text>
          </Box>,
        ]),
      ]
    }
    const lead = picked === null
      ? [muted('summary', summary(isFoldedNow), [foldLabel])]
      : pickedLead(picked)
    const header = (
      <Box key="header" flexDirection="row" flexWrap="nowrap" alignItems="center" gap="md" {...rowSpacing}>
        <Box
          key="lead"
          flexDirection="row"
          flexWrap="nowrap"
          alignItems="center"
          gap="sm"
          flexGrow={1}
          flexShrink={1}
          minWidth={0}
        >
          {lead}
        </Box>
        {picked === null ? [] : openButton(picked, HEADER_OPEN_KEY)}
        <Button
          key="fold"
          label={foldLabel}
          plain
          dimColor
          onPress={() => update($, isFolded, folded => !folded)}
        />
      </Box>
    )
    if (isFoldedNow) {
      return <Box key="goals" flexDirection="column">{header}</Box>
    }

    const denied = await read($, viewDenied)
    const notice = await read($, viewNotice)
    const justCopied = await read($, copied)
    const isRefused = (agentId: string) => denied.includes(agentId) && notice !== agentId
    const thisSession = await $.session.id()
    const goalRow = (goal: Goal) => {
      const session = goal.state === 'running' ? sessionOfAgent(goal.agentId) : null
      const sessionLabel = session === null ? null : session === thisSession ? THIS_SESSION_LABEL : OTHER_SESSION_LABEL
      const isCopied = justCopied === goal.name
      const copyKey = `${COPY_KEY_PREFIX}${goal.name}`
      const pickKey = `${PICK_KEY_PREFIX}${goal.name}`
      const radio = picked?.name === goal.name ? RADIO_ON : RADIO_OFF
      const radioProps = { text: radio, color: palette.muted, size: 'body' }
      const pick = Client === null
        ? <Button key={pickKey} label={radio} plain dimColor onPress={() => pickGoal($, goal.name)} />
        : <Client key={pickKey} module="./pressable-text.tsx" props={radioProps} />
      const name = <Text weight="bold">{linkLabel(goal)}</Text>
      const comma = goal.note === null ? null : ','
      const isLinked = hasLinks(goal.note)
      const hasCopyButton = Client === null || isLinked
      const agentId = goal.agentId !== null && live.includes(goal.agentId) && !isRefused(goal.agentId)
        ? goal.agentId
        : null
      const agentLabel = agentId !== null && notice === agentId ? CANT_OPEN_LABEL : AGENT_LABEL
      // A goal that needs you draws no label: only a goal on someone else, or one in trouble, says so.
      const status = needsYou(goal) ? null : statusLabel(goal.state)
      const beside = [
        radio,
        `${linkLabel(goal)}${comma ?? ''}`,
        hasCopyButton ? COPY_LABEL : '',
        goal.ref === undefined ? '' : OPEN_LABEL,
        agentId === null ? '' : agentLabel,
        sessionLabel ?? '',
        status ?? '',
      ].filter(text => text !== '')
      const title = [
        <Box key="name" flexShrink={0}>
          {goal.link === null
            ? <Text size="body" color={needsYou(goal) ? palette.title : palette.titleWaiting}>{name}{comma}</Text>
            : <Text size="body"><Link href={goal.link}>{name}</Link>{comma}</Text>}
        </Box>,
      ]
      if (goal.note !== null && !hasCopyButton) {
        const props = { text: isCopied ? COPIED_LABEL : goal.note, color: palette.muted, size: 'caption' }
        title.push(
          <Box key="note" flexShrink={1} minWidth={0} overflow="hidden">
            <Client key={copyKey} module="./pressable-text.tsx" props={props} width="100%" />
          </Box>,
        )
      } else if (goal.note !== null) {
        title.push(muted('note', goal.note, beside))
      }
      if (hasCopyButton) {
        title.push(
          <Button
            key={copyKey}
            label={isCopied ? COPIED_LABEL : COPY_LABEL}
            plain
            dimColor
            onPress={() => copyGoal($, stored.find(each => each.name === goal.name) ?? goal, e.surface)}
          />,
        )
      }
      // Beside the copy button, not at the row's end, where the eye pairs it with the wrong goal.
      title.push(...openButton(goal, `${OPEN_KEY_PREFIX}${goal.name}`))
      const actions: ReturnType<typeof openButton> = []
      if (agentId !== null) {
        actions.push(
          <Button
            key={`agent-${goal.name}`}
            label={agentLabel}
            plain
            dimColor
            onPress={() => viewAgent($, agentId, e.surface)}
          />,
        )
      }
      if (sessionLabel !== null) {
        actions.push(<Text key={`session-${goal.name}`} size="caption" color={palette.muted}>{sessionLabel}</Text>)
      }
      return (
        <Box
          key={`goal-${goal.name}`}
          flexDirection="row"
          flexWrap="nowrap"
          alignItems="center"
          gap="md"
          hover={isTerminal ? undefined : { backgroundColor: ROW_HOVER }}
          {...rowSpacing}
        >
          {pick}
          <Box
            key="title"
            flexDirection="row"
            flexWrap="nowrap"
            alignItems="center"
            gap="sm"
            flexGrow={1}
            flexShrink={1}
            minWidth={0}
          >
            {title}
          </Box>
          <Box key="end" flexDirection="row" alignItems="center" gap="md" flexShrink={0}>
            {[
              ...actions,
              ...(status === null ? [] : [
                <Text
                  key="status"
                  size="caption"
                  weight={needsAction(goal) ? 'medium' : 'regular'}
                  color={needsAction(goal) ? palette.title : palette.muted}
                >
                  {status}
                </Text>,
              ]),
            ]}
          </Box>
        </Box>
      )
    }

    const pressable = (key: string, text: string, shows: boolean) => Client === null
      ? <Button key={key} label={text} plain dimColor onPress={() => update($, showsAll, () => shows)} />
      : <Client key={key} module="./pressable-text.tsx" props={{ text, color: palette.muted, size: 'caption' }} />
    const listRow = ({ name, text, file }: (typeof LIST_ROWS)[number]) => {
      const key = `${LIST_KEY_PREFIX}${name}`
      return (
        <Box key={key} flexDirection="row" flexWrap="nowrap" alignItems="center" gap="md" {...rowSpacing}>
          <Box key="title" flexDirection="row" flexGrow={1} flexShrink={1} minWidth={0}>
            {muted('text', text, [OPEN_LABEL])}
          </Box>
          <Button
            key={`${OPEN_KEY_PREFIX}${key}`}
            label={failedOpen === key ? CANT_OPEN_LABEL : OPEN_LABEL}
            plain
            dimColor
            onPress={() => openRef($, key, file, e.surface)}
          />
        </Box>
      )
    }
    const showsAllNow = await read($, showsAll)
    const ordered = bandOrder(open)
    const rows = [header, ...(showsAllNow ? ordered : ordered.slice(0, MAX_SHOWN)).map(goalRow)]
    if (showsAllNow || open.length <= MAX_SHOWN) {
      rows.push(...LIST_ROWS.map(listRow))
    }
    if (open.length > MAX_SHOWN) {
      rows.push(showsAllNow
        ? pressable(LESS_KEY, LESS_LABEL, false)
        : pressable(MORE_KEY, `+${open.length - MAX_SHOWN} more in the log`, true))
    }

    return <Box key="goals" flexDirection="column" {...spacing}>{rows}</Box>
  })
}
