import type { Goal } from '../types'

const NEEDS_YOU = 'needs you'
const WAITING = 'waiting'
const RUNNING = 'running'
const NO_AGENT = 'no agent'
const STALLED = 'stalled since '

export function needsYou(goal: Goal): boolean {
  return goal.state.startsWith(NEEDS_YOU)
}

export function hasNoAgent(goal: Goal): boolean {
  return goal.state === NO_AGENT
}

/** A running goal nothing has happened on for STALL_MS: `stalled since HH:MM`. */
export function isStalled(goal: Goal): boolean {
  return goal.state.startsWith(STALLED)
}

export function needsAction(goal: Goal): boolean {
  return needsYou(goal) || hasNoAgent(goal) || isStalled(goal)
}

/** A running goal whose lane coordinator and workers have done nothing for this long shows as stalled. */
export const STALL_MS = 30 * 60_000

/**
 * A running goal shows as `stalled since HH:MM` once nothing has happened on it for STALL_MS: no turn, step or
 * tool call by its lane's coordinator or workers, whatever they wait on. `lastActive` gives a goal's last moment,
 * undefined when unknown; `time` writes it as HH:MM.
 */
export function withStalls(
  goals: Goal[],
  lastActive: (goal: Goal) => number | undefined,
  now: number,
  time: (ms: number) => string,
): Goal[] {
  return goals.map(goal => {
    if (goal.state !== RUNNING) return goal
    const at = lastActive(goal)
    return at !== undefined && now - at >= STALL_MS ? { ...goal, state: `${STALLED}${time(at)}` } : goal
  })
}

/**
 * A running goal whose agent is gone shows as `no agent`: it names none, its agent is listed as finished, or it
 * is unlisted while no coordinator is live. An agent's own foreground look-ups are never listed, so a live
 * coordinator vouches for an unlisted agent.
 */
export function withLiveAgents(
  goals: Goal[],
  live: readonly string[],
  finished: readonly string[],
  hasCoordinator: boolean,
  liveSessions: readonly string[] = [],
): Goal[] {
  return goals.map(goal => {
    if (goal.state !== RUNNING) return goal
    const id = goal.agentId
    const session = sessionOfAgent(id)
    const isGone = session !== null
      ? !liveSessions.includes(session)
      : id === null || finished.includes(id) || (!live.includes(id) && !hasCoordinator)
    return isGone ? { ...goal, state: NO_AGENT } : goal
  })
}

/** In shared mode a session works its goal itself: the goal's agent is `session:<its id>`. */
export const SESSION_AGENT_PREFIX = 'session:'

/** The session a goal's agent names, or null when the agent is an agent. */
export function sessionOfAgent(agentId: string | null): string | null {
  return agentId?.startsWith(SESSION_AGENT_PREFIX) === true ? agentId.slice(SESSION_AGENT_PREFIX.length) || null : null
}

/** How long a session's heartbeat counts it as open: twelve of the band's 5 s polls. */
export const SESSION_LIVE_MS = 60_000

/** The sessions whose heartbeat file was written within SESSION_LIVE_MS of now. */
export function liveSessionIds(beats: readonly { name: string; mtimeMs: number }[], now: number): string[] {
  return beats.filter(beat => now - beat.mtimeMs < SESSION_LIVE_MS).map(beat => beat.name)
}

export function bandOrder(goals: Goal[]): Goal[] {
  return [...goals].sort((a, b) => b.priority - a.priority)
}

export function goalSummary(goals: Goal[], namesInProgress = false): string {
  const needs = goals.filter(needsYou).length
  const noAgent = goals.filter(hasNoAgent).length
  const stalled = goals.filter(isStalled).length
  const waiting = goals.filter(goal => goal.state.startsWith(WAITING)).length
  const inProgress = goals.filter(goal => !needsAction(goal) && !goal.state.startsWith(WAITING))
  const progress = namesInProgress
    ? `in progress: ${inProgress.map(goal => goal.name).join(', ')}`
    : `${inProgress.length} in progress`
  return [
    needs > 0 ? `${needs} need you` : '',
    noAgent > 0 ? `${noAgent} ${NO_AGENT}` : '',
    stalled > 0 ? `${stalled} stalled` : '',
    waiting > 0 ? `${waiting} waiting` : '',
    inProgress.length > 0 ? progress : '',
  ]
    .filter(part => part !== '')
    .join(' · ')
}

export function goalText(goal: Goal): string {
  const status = goal.note === null ? goal.state : `${goal.state}: ${goal.note}`
  return [goal.name, status, goal.link ?? ''].filter(part => part !== '').join(' · ')
}

/** The goal the user picked: goals.sh pick leaves it alone on the highest priority; a tie there is no pick. */
export function pickedGoal(goals: Goal[]): Goal | null {
  const [first, second] = bandOrder(goals)
  return first !== undefined && first.priority !== second?.priority ? first : null
}

export function pickedGoalLine(goals: Goal[]): string {
  return `Picked goal: ${pickedGoal(goals)?.name ?? 'none'}`
}

export function prioritiesLine(goals: Goal[]): string {
  const ranked = bandOrder(goals).map(goal => `${goal.name} ${goal.priority}`)
  return `Priorities: ${ranked.length === 0 ? 'none' : ranked.join(' · ')}`
}

export function statusLabel(state: string): string {
  return state.charAt(0).toUpperCase() + state.slice(1)
}

const GITHUB_ITEM = /^https:\/\/github\.com\/[^/]+\/[^/]+\/(pull|issues)\/(\d+)/
const GITHUB_COMPARE = /^https:\/\/github\.com\/[^/]+\/[^/]+\/compare\//

/** What a goal's link is, read off the URL: `PR #97`, `issue #8` or `compare`; null for any other, a ticket's too. */
export function linkKind(link: string | null): string | null {
  if (link === null) return null
  const item = GITHUB_ITEM.exec(link)
  if (item !== null) return `${item[1] === 'pull' ? 'PR' : 'issue'} #${item[2]}`
  return GITHUB_COMPARE.test(link) ? 'compare' : null
}

/** The name as the band and the reply draw it: led by what its link is, so the target is known before the click. */
export function linkLabel(goal: Goal): string {
  const kind = linkKind(goal.link)
  return kind === null ? goal.name : `${kind}: ${goal.name}`
}

const GITHUB_ITEM_IN_TEXT = /https:\/\/github\.com\/[^/\s]+\/[^/\s]+\/(pull|issues)\/\d+/
const URL_IN_TEXT = /https:\/\/[^\s<>()"'`]+/g

/**
 * Whether a message brings the goals band into a shared-mode session: it holds a GitHub PR or issue link, or the
 * link of an open goal (a ticket the day already follows). Any other link, a doc's, does not.
 */
export function bringsBand(text: string, goals: readonly Goal[]): boolean {
  if (GITHUB_ITEM_IN_TEXT.test(text)) return true
  const links = goals.flatMap(goal => (goal.link === null ? [] : [goal.link.replace(/\/+$/, '')]))
  const urls = (text.match(URL_IN_TEXT) ?? []).map(url => url.replace(/[.,;:!?]+$/, '').replace(/\/+$/, ''))
  return urls.some(url => links.includes(url))
}

/** Whether a goal names this session as the one working it. */
export function worksGoal(goals: readonly Goal[], sessionId: string): boolean {
  return goals.some(goal => sessionOfAgent(goal.agentId) === sessionId)
}

/** The goals as /coordinator:list prints them: one line each, highest priority first, with its link. */
export function goalsList(goals: Goal[]): string {
  if (goals.length === 0) return 'No goals today.'
  return bandOrder(goals)
    .map(goal => {
      const name = goal.link === null ? goal.name : `[${linkLabel(goal)}](${goal.link})`
      return `- ${name} · ${goal.state}${goal.note === null ? '' : `: ${goal.note}`}`
    })
    .join('\n')
}
