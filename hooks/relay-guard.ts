import { DAY, coordinatorDescription, laneKey, withLane } from './lanes'

/** The folders and files the coordinator agent writes itself: logs, builds, references and ORCHESTRATOR_OWN_PATHS. */
export type OwnPaths = readonly string[]

export type OwnPathSettings = {
  logsDir: string | null
  home: string | undefined
  builds: string | undefined
  refs: string | undefined
  paths: string | undefined
}

type Call = { tool: string } & Record<string, unknown>
type ShellWords = { words: string[]; isAlone: boolean }

export const COORDINATOR_TYPE = 'coordinator'
export const WORKER_TYPE = 'worker'
/** The agent types the band launches from a lane's SPAWN lines: a worker, or a reviewer that only reads. */
export const WORKER_TYPES = [WORKER_TYPE, 'reviewer']
const RELAY_TOOLS = ['SendMessage', 'AskUserQuestion', 'ListAgents', 'TaskStop', 'ToolSearch']
const SIDEBAR_GROUP = 'orchestrator'
const FILE_TOOLS = ['Read', 'Edit', 'Write']
const WRITE_TOOLS = ['Edit', 'Write']
// What the band puts before a lane coordinator's shell line (lanes.ts withLane), quotes escaped as bash's.
const LANE_PREFIX = /^export ORCHESTRATOR_LANE='(?:[^']|'\\'')*'; /
const MAIN = 'main'
const DAILY_LOG = /\/\d{4}-\d{2}-\d{2}\.md$/
// The files only the scripts and the band write: goals, threads, replies, topics, asks, the lanes' inboxes, shared
// mode's day claim and session heartbeats.
const SCRIPTS_ONLY = /\.tsv$|\/\.lanes\/|\/\.coordinator-session$|\/\.day-session$|\/\.sessions\//
// A topic's page in the references folder (scripts/topics.sh): the user's file, which that script writes whole. An
// agent's own notes on the topic carry the same name in the notes folder, which this does not match. Any case: the
// folder may sit on a file system that takes Topics/ for topics/.
const TOPIC_PAGE = /\/topics\/\d{4}-\d{2}-\d{2}-topic-[^/]+\.md$/i
const EMPTY_STEPS = /\/(\.?\/)+/g
const PAGE_DENIAL = "the page is the user's and only topics.sh writes it: change it with topics.sh change, " +
  'resource or question; what you keep for yourself goes in your notes, the file of the same name in the notes folder'
const SETS_ORCHESTRATOR = /\bORCHESTRATOR_[A-Z_]*=|\bunset\b[^;&|]*\bORCHESTRATOR_/
const WRITE_SCRIPT = /(^|[\s/'"])scripts\/(goals|topics|lanes)\.sh\b/
const SCRIPTS = [
  'goals', 'open-log', 'pickup', 'waiting', 'causes', 'machine-state', 'clean-worktrees', 'additions', 'lanes',
  'topics', 'day-claim',
]
const SCRIPT = new RegExp(`(^|/)scripts/(${SCRIPTS.join('|')})\\.sh$`)
const OPERATORS = ';&|<>()\n`'
const DOUBLE_QUOTE_ESCAPES = '$`"\\\n'
const ANSI_QUOTE_ESCAPES = "'\\"
const BLANKS = ' \t'

const listOf = (value: string | undefined, separator: string) =>
  (value ?? '').split(separator).map(entry => entry.trim()).filter(entry => entry !== '')

/** The coordinator agent's own paths from its settings, `~/` expanded, trailing slashes dropped. */
export function ownPaths(settings: OwnPathSettings): OwnPaths {
  const expand = (path: string) =>
    path.startsWith('~/') && settings.home !== undefined ? `${settings.home}${path.slice(1)}` : path
  return [settings.logsDir ?? '', settings.builds ?? '', settings.refs ?? '', ...listOf(settings.paths, ':')]
    .filter(path => path !== '')
    .map(path => expand(path).replace(/\/+$/, ''))
}

/**
 * The words of a shell line as bash reads them, quotes and escapes resolved. Not alone once it chains, pipes,
 * redirects, substitutes a command or leaves a quote open: then it runs more than its first command.
 */
export function shellWords(line: string): ShellWords {
  const command = line.trim()
  const words: string[] = []
  let word = ''
  let isInWord = false
  let i = 0
  const endWord = () => {
    if (isInWord) words.push(word)
    word = ''
    isInWord = false
  }
  // Reads a quoted span from the opening quote at i; false when it runs a command or never closes.
  const readQuoted = (close: string, escapes: string): boolean => {
    for (i += 1; i < command.length && command[i] !== close; i += 1) {
      const char = command[i] ?? ''
      const next = command[i + 1]
      if (char === '\\' && next !== undefined && escapes.includes(next)) {
        i += 1
        if (command[i] !== '\n') word += command[i]
      } else if (close === '"' && (char === '`' || (char === '$' && command[i + 1] === '('))) {
        return false
      } else {
        word += char
      }
    }
    i += 1
    isInWord = true
    return i <= command.length
  }

  while (i < command.length) {
    const char = command[i] ?? ''
    const isAnsiQuote = char === '$' && command[i + 1] === "'"
    if (char === "'" || isAnsiQuote || char === '"') {
      if (isAnsiQuote) i += 1
      const escapes = char === '"' ? DOUBLE_QUOTE_ESCAPES : isAnsiQuote ? ANSI_QUOTE_ESCAPES : ''
      if (!readQuoted(isAnsiQuote ? "'" : char, escapes)) return { words, isAlone: false }
    } else if (char === '\\') {
      if (command[i + 1] !== '\n') {
        word += command[i + 1] ?? ''
        isInWord = true
      }
      i += 2
    } else if (BLANKS.includes(char)) {
      endWord()
      i += 1
    } else if (OPERATORS.includes(char) || (char === '$' && command[i + 1] === '(')) {
      endWord()
      return { words, isAlone: false }
    } else {
      word += char
      isInWord = true
      i += 1
    }
  }
  endWord()
  return { words, isAlone: true }
}

export function isBookkeeping(line: string): boolean {
  const { words, isAlone } = shellWords(line.replace(LANE_PREFIX, ''))
  const [first = '', second = ''] = words
  const isScript = SCRIPT.test(first) || (first === 'bash' && SCRIPT.test(second))
  return isAlone && (isScript || first === 'date')
}

/** Whether a coordinator agent's call is its bookkeeping: a lone plugin script, the time, or a file of its own. */
export function isCoordinatorsOwn(e: Call, own: OwnPaths): boolean {
  if (e.tool === 'Bash') return typeof e.command === 'string' && isBookkeeping(e.command)
  if (!FILE_TOOLS.includes(e.tool) || typeof e.file_path !== 'string') return false
  const path = e.file_path
  return own.some(mine => path === mine || path.startsWith(`${mine}/`))
}

const agentTypeOf = (plugin: string, name: string) => `${plugin}:${name}`

/** Whether the call files this session, and only it, under the desktop sidebar group `orchestrator`. */
export function isFilingItself(e: Call): boolean {
  switch (e.tool) {
    case 'mcp__ccd_session_mgmt__get_session':
      return e.session_id === 'self'
    case 'mcp__ccd_sidebar__list_groups':
      return true
    case 'mcp__ccd_sidebar__create_group':
      return e.name === SIDEBAR_GROUP
    case 'mcp__ccd_sidebar__move_sessions':
      return Array.isArray(e.session_ids) && e.session_ids.length === 1 && e.session_ids[0] === 'self'
    default:
      return false
  }
}

/**
 * What the guards know of the lanes: the agents of the live ones, whether a day launch is due here, and the agents
 * the band is sending to now (its send reaches the engine as a SendMessage, which this guard sees too).
 */
export type LaneGuard = { laneAgents: readonly string[]; canLaunchDay: boolean; bandSendsTo?: readonly string[] }

const isLaneAddress = (to: unknown, guard: LaneGuard) =>
  typeof to === 'string' && (guard.laneAgents.includes(to) || to.startsWith(coordinatorDescription('')))

/**
 * Why the relaying session may not make this call, or null when it may: ask, file itself in the desktop sidebar,
 * and launch the day lane once /coordinator:start asked for it. The band delivers to lanes and launches every other
 * lane and every worker itself, so nothing else is the model's here.
 */
export function relayDenial(e: Call, plugin: string, guard: LaneGuard): string | null {
  const isBandSend = typeof e.to === 'string' && (guard.bandSendsTo ?? []).includes(e.to)
  if (e.tool === 'SendMessage' && isLaneAddress(e.to, guard) && !isBandSend) {
    return 'the band delivers to the lanes itself: there is nothing to send'
  }
  if (RELAY_TOOLS.includes(e.tool) || isFilingItself(e)) return null
  if (e.tool !== 'Agent') return 'this session only relays: the band takes what you type to its lane'
  const isDay = e.subagent_type === agentTypeOf(plugin, COORDINATOR_TYPE)
    && e.description === coordinatorDescription(DAY)
  if (isDay && guard.canLaunchDay) return null
  return isDay
    ? 'the day lane runs or was not asked for: end the turn'
    : 'the band launches lanes and workers itself; launch only the day lane, as /coordinator:start says'
}

/**
 * Why the relaying session, put to direct work by /coordinator:sloppy, may not make this call, or null when it may.
 * Its lanes run on beside it, so what is theirs stays theirs: the band delivers to them and launches their
 * coordinators and workers, the plugin's scripts run alone and as no lane, and the files only the scripts write, the
 * daily log (the day lane's to edit by hand) and a topic's page are not written by hand.
 */
export function sloppyDenial(e: Call, plugin: string, guard: LaneGuard): string | null {
  const isBandSend = typeof e.to === 'string' && (guard.bandSendsTo ?? []).includes(e.to)
  if (e.tool === 'SendMessage' && isLaneAddress(e.to, guard) && !isBandSend) {
    return 'a lane hears from this session through lanes.sh send <goal> --text, which the band delivers'
  }
  if (e.tool === 'Agent') {
    const type = typeof e.subagent_type === 'string' ? e.subagent_type : ''
    const isLaneType = [COORDINATOR_TYPE, ...WORKER_TYPES].map(name => agentTypeOf(plugin, name)).includes(type)
    return isLaneType ? 'the band launches lanes and workers itself: work here, or launch another subagent type' : null
  }
  const scripted = scriptDenial(e)
  if (scripted !== null) return scripted
  const path = typeof e.file_path === 'string' ? e.file_path : ''
  if (!WRITE_TOOLS.includes(e.tool)) return null
  if (SCRIPTS_ONLY.test(path)) return 'only the scripts write this file: change it through goals.sh, topics.sh or lanes.sh'
  if (DAILY_LOG.test(path)) return 'the daily log is shared: write it with lanes.sh task add|line or decision add'
  return pageDenial(e)
}

/**
 * Why an agent of a lane, its coordinator or a worker, may not make this shell line. A plugin script that writes
 * shared files runs alone, and with its lane given at the line's start (lanes.ts withLane), so the scripts refuse
 * another lane's writes. The band never rewrites a line: auto mode refuses a call changed after it reviewed it, so a
 * line without its lane is refused with the exact line to run. Any other line is left alone.
 */
export function scriptDenial(e: Call, lane?: string): string | null {
  if (e.tool !== 'Bash' || typeof e.command !== 'string') return null
  const prefix = lane === undefined ? null : withLane('', lane)
  const hasOwnLane = prefix !== null && e.command.startsWith(prefix)
  const rest = hasOwnLane && prefix !== null ? e.command.slice(prefix.length) : e.command
  if (SETS_ORCHESTRATOR.test(rest)) {
    return prefix === null
      ? 'set or unset no ORCHESTRATOR_ variable yourself'
      : `start a plugin script's line with ${prefix.trim()} and set or unset no other ORCHESTRATOR_ variable`
  }
  if (!WRITE_SCRIPT.test(rest)) return null
  if (!isBookkeeping(rest)) return 'run goals.sh, topics.sh and lanes.sh alone, one per call'
  return prefix === null || hasOwnLane ? null : `run it with your lane, exactly: ${withLane(rest, lane ?? '')}`
}

/** Why an agent may not write this file itself, or null when it may: a topic's page is the user's. */
export function pageDenial(e: Call): string | null {
  const path = typeof e.file_path === 'string' ? e.file_path.replace(EMPTY_STEPS, '/') : ''
  return WRITE_TOOLS.includes(e.tool) && TOPIC_PAGE.test(path) ? PAGE_DENIAL : null
}

/**
 * Why a lane's coordinator may not make this call, or null when it may. An Agent call inside an agent would block
 * it until its child finished, so workers come from SPAWN lines; it messages main and its own lane's workers (day:
 * any);
 * the daily log is shared, so only the day lane edits it by hand; a topic's page is the user's, so no lane does.
 */
export function laneDenial(e: Call, lane: string, workerLanes: ReadonlyMap<string, string>): string | null {
  if (e.tool === 'Agent') return 'send SPAWN to main instead: the band launches your workers'
  if (e.tool === 'SendMessage') {
    const to = typeof e.to === 'string' ? e.to : ''
    const workerLane = workerLanes.get(to)
    const isOwnWorker = workerLane !== undefined && [laneKey(workerLane), DAY].includes(laneKey(lane))
    if (to === MAIN || isOwnWorker) return null
    return `message only main and your own workers; another lane's goes through lanes.sh send <lane> --text`
  }
  const scripted = scriptDenial(e, lane)
  if (scripted !== null) return scripted
  const path = typeof e.file_path === 'string' ? e.file_path : ''
  if (WRITE_TOOLS.includes(e.tool) && SCRIPTS_ONLY.test(path)) {
    return 'only the scripts write this file: change it through goals.sh, topics.sh or lanes.sh'
  }
  if (WRITE_TOOLS.includes(e.tool) && DAILY_LOG.test(path) && laneKey(lane) !== DAY) {
    return 'the daily log is shared: write it with lanes.sh task add|line or decision add'
  }
  return pageDenial(e)
}

/**
 * Why a shared-mode session may not make this call, or null when it may. Every session works on its own and writes
 * the same goals, so the files only the scripts write stay theirs, the daily log is edited by hand only where
 * `canEditLog` (the day session, or a /coordinator:start or :end turn), and the plugin's lane coordinators and
 * workers, which only the relay launches, are not started.
 */
export function sharedDenial(e: Call, plugin: string, canEditLog: boolean): string | null {
  if (e.tool === 'Agent') {
    const type = typeof e.subagent_type === 'string' ? e.subagent_type : ''
    const isLaneType = [COORDINATOR_TYPE, ...WORKER_TYPES].map(name => agentTypeOf(plugin, name)).includes(type)
    return isLaneType ? 'shared mode has no lanes: do the work in this session, or launch another subagent type' : null
  }
  const path = typeof e.file_path === 'string' ? e.file_path : ''
  if (!WRITE_TOOLS.includes(e.tool)) return null
  if (SCRIPTS_ONLY.test(path)) return 'only the scripts write this file: change it through goals.sh, topics.sh or lanes.sh'
  if (DAILY_LOG.test(path) && !canEditLog) {
    return 'the daily log is shared: write it with lanes.sh task add|line or decision add; only the day session ' +
      'edits it by hand'
  }
  return pageDenial(e)
}
