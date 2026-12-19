import { describe, expect, mock, test } from 'claude-code/testing'
import type { Engine, Mounted } from 'claude-code/testing'
import type {
  AgentInfo,
  AgentSpawnInput,
  AgentStatus,
  FsEntry,
  On,
  PromptSubmitInput,
  RenderElement,
  TurnCompleteInput,
  UiCopyResult,
  UiViewResult,
} from 'claude-code'

import { EXPANDED_BAND, FOLDED_BAND } from './fixtures/band-trees'
import {
  GOALS,
  GOALS_NAME,
  LIVE_AGENT,
  LOG_NAME,
  LOGS_DIR,
  PINNED_GOALS,
  REPLY_NAME,
  SESSION_FILE,
  TICKET,
  goalsFile,
} from './fixtures/goals-file'
import type { GoalRow } from './fixtures/goals-file'

const SURFACES = ['terminal', 'desktop', 'vscode'] as const
type Surface = (typeof SURFACES)[number]
type Band = Mounted<Surface, 'AbovePrompt'>
type DesktopBand = Mounted<'desktop', 'AbovePrompt'>

const PLUGIN = 'coordinator'
const THIS_SESSION = 'session-this'
const COORDINATOR_TYPE = `${PLUGIN}:coordinator`
const WORKER_TYPE = `${PLUGIN}:worker`
const AGENTS_FILE = `${LOGS_DIR}/.agents.tsv`
const FAULT_LOG = `${LOGS_DIR}/.coordinator-faults.log`
const RUNS_FILE = `${LOGS_DIR}/.lanes/runs.json`
const ON_LOG_DAY = new Date(2026, 9, 20, 10, 42).getTime()
const DAY_AFTER_LOG = new Date(2026, 9, 21, 8, 5).getTime()
const OLD_FAULT_LOG = `${LOGS_DIR}/.coordinator-goals-faults.log`
const ENGINE_BAND: RenderElement = { type: 'Box', props: { key: 'engine-band' }, children: [] }
const HEADER = ['2 need you · 1 waiting · 2 in progress']
const PRIORITIES = 'Priorities: Pricing page 5 · Order export 5 · Reminder emails 3 · Release notes 2 · Tier rows 1'
const BAND_LINES = `Picked goal: none\n${PRIORITIES}`
const FOLDED_HEADER = '2 need you · 1 waiting · in progress: Reminder emails, Release notes'
const PR_445 = 'https://github.com/acme/orders-service/pull/445'
const PR_286 = 'https://github.com/acme/list-service/pull/286'
const LINKED_WHY = `review [#445](${PR_445}), [#286](${PR_286})`
const LINKED_GOAL: GoalRow = { name: 'Release 2', state: 'waiting on Dave', why: LINKED_WHY, link: TICKET }
const LINKED_COPY = `Release 2 · waiting on Dave: ${LINKED_WHY} · ${TICKET}`
const TIED_GOAL: GoalRow = { name: 'Tier rows', state: 'waiting on Zoe' }
const MALFORMED_GOAL: GoalRow = { name: 'Release 2', state: 'waiting on Dave', why: `review [#445](${PR_445} first` }
const COMPARE = 'https://github.com/acme/frontend/compare/quality/x...feature/x?expand=1'
const RELEASE_2: GoalRow = {
  name: 'Release 2',
  state: 'needs you',
  why: `open [fulfillment](${PR_445}), [frontend](${COMPARE}) PRs`,
  link: TICKET,
}
const ORDERED_ROWS = [
  'goal-Pricing page',
  'goal-Order export',
  'goal-Reminder emails',
  'goal-Release notes',
  'goal-Tier rows',
]
const firstThen = (name: string) => [`goal-${name}`, ...ORDERED_ROWS.filter(row => row !== `goal-${name}`)]
const EIGHT_GOALS: GoalRow[] = [
  ...Array.from({ length: 7 }, (_, index) => ({ name: `Goal ${index + 1}`, state: 'running' })),
  { name: 'Goal 8', state: 'needs you', priority: 1 },
]
const SIX_ROWS = ['goal-Goal 8', 'goal-Goal 1', 'goal-Goal 2', 'goal-Goal 3', 'goal-Goal 4', 'goal-Goal 5']
const ALL_ROWS = [...SIX_ROWS, 'goal-Goal 6', 'goal-Goal 7']

type World = {
  goals?: readonly GoalRow[]
  liveAgents?: readonly string[]
  finishedAgents?: readonly string[]
  unlistedAgents?: readonly string[]
  // lanes.sh route: the lane for each text routed, else the picked goal, else general
  routes?: Readonly<Record<string, string>>
  // pick-lane.sh's output for each text; a text missing fails it. Unset, it prints nothing
  picks?: Readonly<Record<string, string>>
  // the dialog's answer to each question, beside the fixed ones
  answers?: Readonly<Record<string, string>>
  // goals.sh reply's output
  reply?: string
  // lanes.sh fails every call, as when the logs folder cannot be written
  lanesFail?: boolean
  delivers?: boolean
  now?: number
  view?: UiViewResult
  coordinator?: string | null
  copy?: UiCopyResult
  faultLog?: string
  oldFaultLog?: string
  hasSurvey?: boolean
  folded?: boolean
  env?: Readonly<Record<string, string>>
  columns?: number
  runExitCode?: number
  // question-shape.sh refuses the questions with this output
  shapeRefusal?: string
  listings?: ReadonlyMap<string, readonly FsEntry[]>
  // day-claim.sh's output, shared mode
  dayClaim?: string
  runsFile?: string
}

type Calls = {
  sent: { to: string; text: string }[]
  toasts: string[]
  submitted: { text: string; context?: readonly string[] }[]
  copied: { text: string; surface: unknown }[]
  viewed: (string | undefined)[]
  promptReads: number
  ran: (readonly string[])[]
  spawned: { type: string; description: string; prompt: string; model?: string; agentId: string }[]
  stopped: string[]
  tools: unknown[]
  // each status line the band pinned, undefined where it cleared it
  status: (string | undefined)[]
}

type InboxMessage = { file: string; lane: string; sentTo: string | null }

const BAND_PROPS = {
  hasSurvey: false,
  isWorking: false,
  maxRows: 20,
  bodyColumns: 80,
  scroll: { offset: 0, bodyRows: 20 },
  view: {},
}

async function startBand($: Engine, on: On, surface: Surface, world: World = {}) {
  const calls: Calls = {
    sent: [], toasts: [], submitted: [], copied: [], viewed: [], promptReads: 0, ran: [], spawned: [], stopped: [],
    tools: [], status: [],
  }
  const denied = new Set<string>()
  const source = { mtimeMs: 1 }
  const prompt = { text: '', cursor: 0 }
  const coordinator = world.coordinator === undefined ? THIS_SESSION : world.coordinator
  const rows = world.goals ?? GOALS
  const files = new Map([[`${LOGS_DIR}/${GOALS_NAME}`, goalsFile(rows)], [`${LOGS_DIR}/${LOG_NAME}`, '# log\n']])
  const listings = new Map(world.listings ?? [])
  if (coordinator !== null) files.set(SESSION_FILE, `${coordinator}\n`)
  if (world.faultLog !== undefined) files.set(FAULT_LOG, world.faultLog)
  if (world.oldFaultLog !== undefined) files.set(OLD_FAULT_LOG, world.oldFaultLog)
  if (world.runsFile !== undefined) files.set(RUNS_FILE, world.runsFile)
  const agentOf = (status: AgentStatus) => (id: string) => ({ id, description: id, type: 'general-purpose', status })
  const finished = world.finishedAgents ?? []
  const unlisted = world.unlistedAgents ?? []
  const running = rows.filter(row => row.state === 'running').flatMap(row => row.agent ?? [])
  const agents: AgentInfo[] = [
    ...[...(world.liveAgents ?? []), ...running]
      .filter(id => !finished.includes(id) && !unlisted.includes(id))
      .map(agentOf('running')),
    ...finished.map(agentOf('completed')),
  ]

  mock.env(on, world.env ?? { ORCHESTRATOR_LOGS: LOGS_DIR })
  const clock = mock.clock(on, { now: world.now ?? 0 })
  on('session.start', async (_$, e) => ({ cwd: e.cwd }))
  on('ui.render', async () => ENGINE_BAND)
  on('fs.exists', async (_$, e) => ({ value: e.path === LOGS_DIR || files.has(e.path) || listings.has(e.path) }))
  const listed = (name: string, mtimeMs = 1) => ({ name, kind: 'file' as const, size: 1, mtimeMs, isLink: false })
  on('fs.list', async (_$, e) => denied.has('fs.list') ? { deny: 'unreadable' } : ({
    value: [...listings.get(e.path ?? '') ?? [
      listed(LOG_NAME),
      listed(GOALS_NAME, source.mtimeMs),
      ...[...files.keys()].filter(path => path === `${LOGS_DIR}/${REPLY_NAME}`).map(() => listed(REPLY_NAME)),
    ]],
  }))
  const stored = new Map<string, unknown>()
  on('store.get', async (_$, e) => ({ value: stored.get(e.key) }))
  on('store.set', async (_$, e) => {
    stored.set(e.key, e.value)
    return { value: undefined }
  })
  on('store.delete', async (_$, e) => {
    stored.delete(e.key)
    return { value: undefined }
  })
  on('fs.read', async (_$, e) => ({ value: files.get(e.path) ?? '' }))
  on('fs.write', async (_$, e) => {
    files.set(e.path, e.text)
    return { value: undefined }
  })
  on('agent.list', async () => ({ value: agents }))
  on('session.id', async () => ({ value: THIS_SESSION }))
  on('session.send', async (_$, e) => {
    calls.sent.push({ to: e.to, text: e.text })
    return world.delivers === true ? { isDelivered: true } : { isDelivered: false, reason: 'not delivered here' }
  })
  on('session.surfaces', async () => ({ value: [surface] }))
  on('prompt.read', async () => {
    calls.promptReads += 1
    return { value: { ...prompt } }
  })
  on('ui.toast', async (_$, e) => {
    calls.toasts.push(e.text)
    return { value: undefined }
  })
  on('ui.status', async (_$, e) => {
    calls.status.push(e.text)
    return { value: undefined }
  })
  on('ui.view', async (_$, e) => {
    calls.viewed.push(e.agentId)
    return { value: world.view ?? {} }
  })
  on('ui.copy', async (_$, e) => {
    calls.copied.push({ text: e.text, surface: e.surface })
    return { value: world.copy ?? { isCopied: true } }
  })
  on('prompt.submit', async (_$, e) => {
    calls.submitted.push({ text: e.text, context: e.context })
    return { text: e.text }
  })
  const inbox: InboxMessage[] = []
  const printed = { reply: world.reply ?? '' }
  let asked = 0
  const optionOf = (args: readonly string[], name: string) => {
    const at = args.indexOf(name)
    return at < 0 ? undefined : args[at + 1]
  }
  const relist = () => {
    const lanes = [...new Set(inbox.map(message => message.lane))]
    listings.set(`${LOGS_DIR}/.lanes`, lanes.map(lane => ({ ...listed(lane), kind: 'dir' as const })))
    for (const lane of lanes) {
      files.set(`${LOGS_DIR}/.lanes/${lane}/name`, `${lane}\n`)
      listings.set(`${LOGS_DIR}/.lanes/${lane}/inbox`, inbox.filter(message => message.lane === lane)
        .map(message => listed(message.sentTo === null ? 'm.md' : `m.md.sent-${message.sentTo}`)))
    }
  }
  const pickInFile = (name: string) => {
    const path = `${LOGS_DIR}/${GOALS_NAME}`
    const [header = '', ...lines] = (files.get(path) ?? '').split('\n').filter(line => line !== '')
    const rows = lines.map(line => line.split('\t'))
    const at = header.split('\t').indexOf('priority')
    const highest = Math.max(...rows.map(row => Number(row[at])))
    for (const row of rows) if (row[0] === name) row[at] = String(highest + 1)
    files.set(path, [header, ...rows.map(row => row.join('\t'))].map(line => `${line}\n`).join(''))
    source.mtimeMs += 1
    return ''
  }
  // lanes.sh, its inboxes kept here; goals.sh reply prints world.reply; any other script exits runExitCode
  const fakeRun = (argv: readonly string[], stdin: string | undefined): string | null | undefined => {
    const [command, action, lane = '', ...rest] = argv.slice(3)
    if (argv[1]?.endsWith('/goals.sh') && command === 'reply') return printed.reply
    if (argv[1]?.endsWith('/goals.sh') && command === 'pick') return pickInFile(action ?? '')
    if (argv[1]?.endsWith('/day-claim.sh')) return world.dayClaim ?? `day: claimed\nsession: ${THIS_SESSION}\nlog: missing\n`
    if (argv[1]?.endsWith('/pick-lane.sh')) {
      return world.picks === undefined ? null : world.picks[optionOf(argv, '--text') ?? '']
    }
    if (!argv[1]?.endsWith('/lanes.sh')) return null
    if (world.lanesFail === true) return undefined
    const lanesOf = (wanted: string, unsent: boolean) => inbox
      .filter(message => message.lane === wanted && (!unsent || message.sentTo === null))
      .map(message => message.file)
    if (command === 'route') {
      const words = optionOf(argv, '--text') ?? ''
      return world.routes?.[words] ?? optionOf(argv, '--picked') ?? 'general'
    }
    if (command === 'ask' && action === 'add') return `Q${(asked += 1)}`
    if (command !== 'inbox') return ''
    if (action === 'add') {
      const file = `${LOGS_DIR}/.lanes/${lane}/inbox/${inbox.length + 1}.md`
      inbox.push({ file, lane, sentTo: null })
      files.set(file, stdin ?? '')
      relist()
      return file
    }
    if (action === 'list') return lanesOf(lane, rest.includes('--unsent')).join('\n')
    for (const message of inbox) {
      if (action === 'sent' && rest.includes(message.file)) message.sentTo = lane
      if (action === 'back' && message.sentTo === lane) message.sentTo = null
    }
    if (action === 'done') inbox.splice(0, inbox.length, ...inbox.filter(message => message.sentTo !== lane))
    relist()
    return ''
  }
  on('process.run', async (_$, e) => {
    calls.ran.push(e.argv)
    if (e.argv[1]?.endsWith('/question-shape.sh') && world.shapeRefusal !== undefined) {
      return { value: { exitCode: 1, stdout: world.shapeRefusal, stderr: '', isStdoutTruncated: false,
        isStderrTruncated: false } }
    }
    const faked = fakeRun(e.argv, e.init?.stdin)
    const exitCode = faked === undefined ? 1 : faked === null ? (world.runExitCode ?? 0) : 0
    const stderr = exitCode === 0 ? '' : 'goals.sh: refused\n'
    return { value: { exitCode, stdout: faked ?? '', stderr, isStdoutTruncated: false, isStderrTruncated: false } }
  })
  // A plugin's spawn reaches this hook with the Agent tool's field names; the band finds its id in the list.
  type SpawnFields = { subagentType?: string; subagent_type?: string; description: string; prompt?: string }
  const spawnOf = (e: SpawnFields & { model?: string }) => {
    const type = e.subagentType ?? e.subagent_type ?? ''
    const agentId = `${type === WORKER_TYPE ? 'w' : 'c'}${calls.spawned.length + 1}`
    const model = e.model
    calls.spawned.push({ type, description: e.description, prompt: e.prompt ?? '', agentId,
      ...(model === undefined ? {} : { model }) })
    agents.push({ id: agentId, type, description: e.description, status: 'running' })
    return agentId
  }
  on('agent.spawn', async (_$, e) => ({ model: e.model ?? 'opus', agentId: spawnOf(e) }))
  on('tool.call', async (_$, e) => {
    calls.tools.push(e)
    if (e.tool === 'TaskStop') {
      calls.stopped.push(String((e as { task_id?: unknown }).task_id))
      return { result: { message: 'stopped' } }
    }
    if (e.tool !== 'AskUserQuestion') return { result: {} }
    const questions = (e as { questions?: { question: string }[] }).questions ?? []
    const picked: Record<string, string> = { 'Push now?': 'Yes', 'Which base?': 'main', ...world.answers }
    return { result: { answers: Object.fromEntries(questions.map(q => [q.question, picked[q.question]])) } }
  })
  on('turn.start', async (_$, e) => ({ turnId: e.turnId }))
  on('turn.complete', async (_$, e) => ({ text: e.answer }))

  await $.session.start({ cwd: '/work', surface, isInteractive: true })
  const rewriteGoals = async (goals: readonly GoalRow[]) => {
    files.set(`${LOGS_DIR}/${GOALS_NAME}`, goalsFile(goals))
    source.mtimeMs += 1
    await clock.advance(5000)
  }
  const typeInPrompt = async (text: string) => {
    prompt.text = text
    prompt.cursor = text.length
    await clock.advance(300)
  }
  const setStatus = async (id: string, status: AgentStatus) => {
    const agent = agents.find(each => each.id === id)
    if (agent !== undefined) agent.status = status
    await clock.advance(5000)
  }
  const listWorker = async (id: string, status: AgentStatus) => {
    agents.splice(agents.findIndex(agent => agent.id === id), 1, agentOf(status)(id))
    await clock.advance(5000)
  }
  const setReply = (reply: string) => {
    printed.reply = reply
  }
  return {
    calls, files, listings, denied, rewriteGoals, clock, typeInPrompt, setStatus, listWorker, inbox, agents, setReply,
  }
}

const mountOn = ($: Engine, surface: Surface, hasSurvey = false, bodyColumns = BAND_PROPS.bodyColumns) =>
  $.ui.mount({ plugin: PLUGIN, surface, component: 'AbovePrompt', props: { ...BAND_PROPS, hasSurvey, bodyColumns } })

async function mountBand($: Engine, on: On, surface: Surface, world: World = {}) {
  const started = await startBand($, on, surface, world)
  const ui = await mountOn($, surface, world.hasSurvey, world.columns)
  if (world.folded !== true && (await ui.find({ key: 'fold' }))?.props.label === '▾') {
    await ui.press({ key: 'fold' })
  }
  return { ui, ...started }
}

type Drawn = { type: string; props?: Record<string, unknown>; children?: readonly unknown[] }

const childrenOf = (node: Drawn | undefined) => (node?.children ?? []) as Drawn[]

const keyed = (nodes: readonly Drawn[], key: string) => nodes.find(node => node.props?.key === key)

const shownText = (node: unknown): string =>
  typeof node === 'string' ? node : childrenOf(node as Drawn).map(shownText).join('')

async function copyShown(ui: Band, key: string) {
  const target = (await ui.find({ key })) as Drawn | undefined
  if (target?.type !== 'Client') return target?.props?.label
  return shownText((await ui.drawn({ in: key })) as Drawn)
}

async function noteOf(ui: Band, note: Drawn | undefined) {
  if (note === undefined) return undefined
  const key = note.props?.key
  const drawn = note.type === 'Client' && typeof key === 'string' ? ((await ui.drawn({ in: key })) as Drawn) : note
  return { type: note.type, text: shownText(drawn), color: drawn.props?.color, wrap: drawn.props?.wrap }
}

async function rowOf(ui: Band, goalName: string) {
  const cells = childrenOf(await ui.find({ key: `goal-${goalName}` }))
  const title = childrenOf(keyed(cells, 'title'))
  const end = childrenOf(keyed(cells, 'end'))
  const [name] = childrenOf(keyed(title, 'name'))
  const [held] = childrenOf(name)
  const [label] = held?.type === 'Link' ? childrenOf(held) : [held]
  const [status] = end.filter(cell => cell.type === 'Text')
  return {
    layout: cells.map(cell => cell.props?.key),
    name: name && { type: held?.type, text: shownText(name), weight: label?.props?.weight },
    note: await noteOf(ui, childrenOf(keyed(title, 'note'))[0]),
    status: status && { text: shownText(status), color: status.props?.color, weight: status.props?.weight },
    title: title.map(cell => (cell.type === 'Button' ? `Button ${cell.props?.key}` : cell.props?.key)),
    end: end.map(cell => (cell.type === 'Button' ? `Button ${cell.props?.key}` : 'status')),
  }
}

async function act(ui: Band, key: string) {
  if ((await ui.find({ key }))?.type !== 'Client') {
    await ui.press({ key })
    return
  }
  const desktop = ui as DesktopBand
  await desktop.pointer({ type: 'down', x: 0, y: 0, button: 'left', in: key })
  await desktop.pointer({ type: 'up', x: 0, y: 0, button: 'left', in: key })
}

const textsIn = (node: Drawn): Drawn[] =>
  node.type === 'Text' ? [node] : childrenOf(node).flatMap(child => (typeof child === 'string' ? [] : textsIn(child)))

async function headerCells(ui: Band) {
  const header = (await ui.find({ key: 'header' })) as Drawn | undefined
  return header === undefined ? [] : textsIn(header)
}

async function goalRows(ui: Band) {
  return (await ui.findAll({ type: 'Box' })).map(box => box.key).filter(key => key?.startsWith('goal-'))
}

async function propsOf(ui: Band, key: string) {
  return (await ui.find({ key }))?.props ?? {}
}

const withoutHandles = (tree: RenderElement): unknown =>
  JSON.parse(JSON.stringify(tree, (key, value) => (key === 'handle' ? undefined : value)))

// The kit stacks every plugin's AbovePrompt part in one column: this band's is the one keyed goals.
async function ownBand(ui: Band): Promise<RenderElement> {
  const drawn = (await ui.drawn()) as Drawn
  return (childrenOf(drawn).find(part => part.props?.key === 'goals') ?? drawn) as unknown as RenderElement
}

function colorsIn(tree: RenderElement): string[] {
  const colors = new Set<string>()
  JSON.stringify(tree, (key, value) => {
    if (key === 'color') colors.add(value)
    return value
  })
  return [...colors].sort()
}

for (const surface of SURFACES) {
  const isTerminal = surface === 'terminal'
  const drawsClients = surface === 'desktop'
  const copyTarget = drawsClients ? 'a click on the note' : '⿻'
  const titleOf = (name: string) => ['name', 'note', ...(drawsClients ? [] : [`Button copy:${name}`])]

  describe(surface, () => {
    test('draws a goal with a link as a Link to that href around its bold name, then a comma', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const links = await ui.findAll({ type: 'Link' })

      expect(links).toHaveLength(1)
      expect(links[0]?.props).toEqual({ href: TICKET })
      expect((await rowOf(ui, 'Order export')).name).toEqual({ type: 'Link', text: 'Order export,', weight: 'bold' })
    })

    test('leads a name whose link is a PR, an issue or a compare with what the URL says it is', async ($, on) => {
      const monorepo: GoalRow = { name: 'Monorepo', state: 'needs you', why: 'mark ready', link: PR_445 }
      const { ui } = await mountBand($, on, surface, { goals: [monorepo] })

      expect((await rowOf(ui, 'Monorepo')).name).toEqual({ type: 'Link', text: 'PR #445: Monorepo,', weight: 'bold' })
    })

    test('draws a goal without a link as its name in bold Text, then a comma', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      expect((await rowOf(ui, 'Tier rows')).name).toEqual({ type: 'Text', text: 'Tier rows,', weight: 'bold' })
    })

    test('draws a goal without a reason as its bold name alone, no comma after it', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      expect((await rowOf(ui, 'Reminder emails')).name).toEqual({
        type: 'Text',
        text: 'Reminder emails',
        weight: 'bold',
      })
    })

    test(`lays each row out as name, note${drawsClients ? '' : ', ⿻'} and the status flush right`, async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const tier = await rowOf(ui, 'Tier rows')

      expect(tier.layout).toEqual(['pick:Tier rows', 'title', 'end'])
      expect(tier.title).toEqual(titleOf('Tier rows'))
      expect(tier.end).toEqual(['status'])
    })

    test(`draws a note ${drawsClients ? 'as pressable text' : 'as a caption'}, muted and truncated`, async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const order = await rowOf(ui, 'Order export')
      const tier = await rowOf(ui, 'Tier rows')

      expect(order.note).toEqual({
        type: drawsClients ? 'Client' : 'Text',
        text: 'approve the CSV columns',
        color: tier.status?.color,
        wrap: 'truncate-end',
      })
      expect(tier.note?.text).toBe('column order')
      expect((await rowOf(ui, 'Reminder emails')).note).toBeUndefined()
    })

    const longNoteShown = isTerminal ? 'cut to the band width' : 'whole, for the surface to cut at its edge'
    test(`keeps a long note on the row's one line, ${longNoteShown}, no status on a goal that needs you`, async ($, on) => {
      const note = 'approve the CSV columns before the invoice export runs again tonight '.repeat(4).trim()
      const { ui } = await mountBand($, on, surface, {
        goals: [{ name: 'Order export', state: 'needs you', why: note }],
      })

      const order = await rowOf(ui, 'Order export')

      expect(order.layout).toEqual(['pick:Order export', 'title', 'end'])
      const shown = isTerminal ? 'approve the CSV columns before the invoice export runs aga…' : note
      expect(order.note).toMatchObject({ text: shown, wrap: 'truncate-end' })
      expect(order.status).toBeUndefined()
      expect(order.title).toEqual(titleOf('Order export'))
      expect(order.end).toEqual([])
      expect(await propsOf(ui, 'goal-Order export')).toMatchObject({ flexWrap: 'nowrap' })
      expect(await propsOf(ui, 'title')).toMatchObject({ flexWrap: 'nowrap', flexGrow: 1, flexShrink: 1, minWidth: 0 })
      expect(await propsOf(ui, 'name')).toMatchObject({ flexShrink: 0 })
      expect(await propsOf(ui, 'note')).toMatchObject({ flexShrink: 1, minWidth: 0, overflow: 'hidden' })
      expect(await propsOf(ui, 'end')).toMatchObject({ flexShrink: 0 })
    })

    test(`${copyTarget} copies the goal line without its agent and shows "copied" instead of a toast`, async ($, on) => {
      const { ui, calls, clock } = await mountBand($, on, surface, { liveAgents: [LIVE_AGENT] })
      const atRest = await copyShown(ui, 'copy:Order export')

      await act(ui, 'copy:Order export')

      expect(calls.copied).toEqual([
        { text: `Order export · needs you: approve the CSV columns · ${TICKET}`, surface },
      ])
      expect(calls.toasts).toEqual([])
      expect(await copyShown(ui, 'copy:Order export')).toBe('copied')
      await clock.advance(2000)
      expect(await copyShown(ui, 'copy:Order export')).toBe(atRest)
    })

    test(`${copyTarget} whose copy is refused toasts why`, async ($, on) => {
      const { ui, calls } = await mountBand($, on, surface, { copy: { isCopied: false, reason: 'no-clipboard' } })

      await act(ui, 'copy:Tier rows')

      expect(calls.copied).toEqual([{ text: 'Tier rows · waiting on Zoe: column order', surface }])
      expect(calls.toasts).toEqual(['Not copied: no-clipboard'])
    })

    test('draws each link in a reason as a Link showing only its text, with a ⿻ beside the reason', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [LINKED_GOAL, TIED_GOAL] })

      const release = await rowOf(ui, 'Release 2')
      const links = (await ui.findAll({ type: 'Link' })) as Drawn[]

      expect(release.note).toMatchObject({ type: 'Text', text: 'review #445, #286', wrap: 'truncate-end' })
      expect(release.title).toEqual(['name', 'note', 'Button copy:Release 2'])
      expect(links.map(link => [link.props?.href, shownText(link) || link.props?.label])).toEqual([
        [TICKET, 'Release 2'],
        [PR_445, '#445'],
        [PR_286, '#286'],
      ])
    })

    test('draws a malformed link in a reason as the plain text it was written as', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [MALFORMED_GOAL], columns: 160 })

      const release = await rowOf(ui, 'Release 2')

      expect(release.note?.text).toBe(`review [#445](${PR_445} first`)
      expect(release.title).toEqual(titleOf('Release 2'))
      expect(await ui.findAll({ type: 'Link' })).toEqual([])
    })

    test('⿻ on a reason with links copies the goal line with its links as written', async ($, on) => {
      const { ui, calls } = await mountBand($, on, surface, { goals: [{ ...LINKED_GOAL, agent: LIVE_AGENT }] })

      await ui.press({ key: 'copy:Release 2' })

      expect(calls.copied).toEqual([{ text: LINKED_COPY, surface }])
      expect(await copyShown(ui, 'copy:Release 2')).toBe('copied')
    })

    test('a picked goal whose reason has links leads the top line with it, then its name', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [LINKED_GOAL] })

      await act(ui, 'pick:Release 2')

      expect((await headerCells(ui)).map(shownText)).toEqual(['review #445, #286', 'Release 2 · 1 waiting'])
      expect((await ui.findAll({ type: 'Link' })).length).toBe(5)
    })

    test("a picked goal's reason is the top line whole, each link in it live", async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [RELEASE_2] })

      await act(ui, 'pick:Release 2')
      await ui.press({ key: 'fold' })

      const [reason, tail] = await headerCells(ui)
      expect(shownText(reason)).toBe('open fulfillment, frontend PRs')
      expect((await ui.findAll({ type: 'Link' })).map(link => link.props.href)).toEqual([PR_445, COMPARE])
      expect(reason?.props?.wrap).toBe('truncate-end')
      expect(reason?.props?.color).not.toBe(tail?.props?.color)
    })

    const longName = isTerminal ? 'leaving out a name that does not fit' : 'the name taking the room left'
    test(`a long name never pushes the picked reason off the top line, ${longName}`, async ($, on) => {
      const name = 'Reconciliation dashboard'
      const { ui } = await mountBand($, on, surface, { goals: [{ ...RELEASE_2, name }], columns: 50 })

      await act(ui, `pick:${name}`)

      const shown = (await headerCells(ui)).map(shownText)
      expect(shown).toEqual(['open fulfillment, frontend PRs', ...(isTerminal ? [] : [`${name} · 1 need you`])])
      expect((await rowOf(ui, name)).name?.text).toBe(`${name},`)
    })

    test('draws the same top line on each render of the same goals file, whatever Next says', async ($, on) => {
      const { ui, rewriteGoals } = await mountBand($, on, surface, { goals: [RELEASE_2] })
      const answered = (answer: string): TurnCompleteInput =>
        ({ answer, durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' })

      await act(ui, 'pick:Release 2')
      await ui.press({ key: 'fold' })
      await $.turn.complete(answered('Next: Release 2 — say merge the fulfillment PR now'))
      const first = withoutHandles(await ui.drawn())
      await rewriteGoals([RELEASE_2])
      await $.turn.complete(answered('Next: Release 2 — open both PRs, then ping Dave'))
      await ui.redraw()

      expect(withoutHandles(await ui.drawn())).toEqual(first)
      expect((await headerCells(ui)).map(shownText)).toEqual([
        'open fulfillment, frontend PRs',
        'Release 2 · 1 need you',
      ])
    })

    test('heads the band with how many need you, wait and are in progress, and no label', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const [summary] = await headerCells(ui)

      expect((await headerCells(ui)).map(shownText)).toEqual(HEADER)
      expect(summary?.props?.size).toBe('caption')
      expect(await ui.find({ type: 'Text', text: 'Goals' })).toBeUndefined()
    })

    test('orders the rows by priority, highest first, whatever the state', async ($, on) => {
      const goals = [
        { name: 'Pricing page', state: 'needs you', why: 'pick a base', priority: -1 },
        { name: 'Tier rows', state: 'waiting on Zoe', why: 'column order', priority: 2 },
        { name: 'Release notes', state: 'running', agent: 'c3d4e5', priority: 7 },
      ]
      const { ui } = await mountBand($, on, surface, { goals })

      expect(await goalRows(ui)).toEqual(['goal-Release notes', 'goal-Tier rows', 'goal-Pricing page'])
    })

    test('a pick puts the goal on top at once through goals.sh pick', async ($, on) => {
      const { ui, calls } = await mountBand($, on, surface)

      await act(ui, 'pick:Tier rows')

      expect(await goalRows(ui)).toEqual(firstThen('Tier rows'))
      expect(scriptCalls(calls, 'goals.sh').filter(args => args[0] === 'pick')).toEqual([['pick', 'Tier rows']])
    })

    const narrowReason = isTerminal
      ? 'cuts a long reason to the band width, an ellipsis last, never inside a link'
      : 'draws a long reason whole with every link, however few columns the band reports'
    test(narrowReason, async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [RELEASE_2, TIED_GOAL], columns: 39 })

      const links = (await ui.findAll({ type: 'Link' })) as Drawn[]

      expect((await rowOf(ui, 'Release 2')).note).toMatchObject({
        text: isTerminal ? 'open fulfillment,…' : 'open fulfillment, frontend PRs',
        wrap: 'truncate-end',
      })
      expect(links.map(link => link.props?.href)).toEqual(isTerminal ? [TICKET, PR_445] : [TICKET, PR_445, COMPARE])
    })

    test('shows a reason that fits the band whole, every link in it', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [RELEASE_2, TIED_GOAL] })

      const links = (await ui.findAll({ type: 'Link' })) as Drawn[]

      expect((await rowOf(ui, 'Release 2')).note?.text).toBe('open fulfillment, frontend PRs')
      expect(links.map(link => link.props?.href)).toEqual([TICKET, PR_445, COMPARE])
    })

    const narrowTail = isTerminal ? 'its name only, as the counts do not fit' : 'its name and the counts'
    test(`draws the picked reason whole in few columns, then ${narrowTail}`, async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [RELEASE_2], columns: 50 })

      await act(ui, 'pick:Release 2')

      const tail = isTerminal ? 'Release 2' : 'Release 2 · 1 need you'
      expect((await headerCells(ui)).map(shownText)).toEqual(['open fulfillment, frontend PRs', tail])
    })

    test('keeps the top line on one row, the name and counts taking only the room the reason leaves', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await act(ui, 'pick:Order export')
      await ui.press({ key: 'fold' })

      expect(await propsOf(ui, 'header')).toMatchObject({ flexWrap: 'nowrap' })
      expect(await propsOf(ui, 'lead')).toMatchObject({ flexWrap: 'nowrap', flexGrow: 1, flexShrink: 1, minWidth: 0 })
      expect(await propsOf(ui, 'action')).toMatchObject({ flexShrink: 1, minWidth: 0, overflow: 'hidden' })
      expect(await propsOf(ui, 'context')).toMatchObject({ width: 0, flexGrow: 1, minWidth: 0, overflow: 'hidden' })
      expect(await ui.find({ key: 'counts' })).toBeUndefined()
    })

    test('keeps a reason wider than the band on one row, cut at its edge, the ▾ still on it', async ($, on) => {
      const why = `merge [#445](${PR_445}) after the orders-service rollout window`
      const { ui } = await mountBand($, on, surface, { goals: [{ ...RELEASE_2, why }], columns: 30 })

      await act(ui, 'pick:Release 2')
      await ui.press({ key: 'fold' })

      const header = (await ui.find({ key: 'header' })) as Drawn | undefined
      const [reason] = await headerCells(ui)
      expect(childrenOf(header).map(cell => cell.props?.key)).toEqual(['lead', 'fold'])
      expect(shownText(reason)).toBe('merge #445 after the orders-service rollout window')
      expect(reason?.props?.wrap).toBe('truncate-end')
      expect(await propsOf(ui, 'action')).toMatchObject({ flexShrink: 1, minWidth: 0, overflow: 'hidden' })
      expect((await ui.find({ key: 'context' })) === undefined).toBe(isTerminal)
    })

    test('draws no divider between the needs-you rows and the rest', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      expect(await ui.find({ key: 'divider' })).toBeUndefined()
      expect(await ui.findAll({ type: 'Svg' })).toEqual([])
    })

    test(`draws the band without a frame${isTerminal ? ' or row gap' : ', rows spaced apart'}`, async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const props = await propsOf(ui, 'goals')
      const frame = Object.keys(props).filter(name => /border|background|padding/.test(name))

      expect(frame).toEqual([])
      expect(props.rowGap === undefined).toBe(isTerminal)
    })

    test('draws no status on a goal whose state starts with "needs you", and the state on any other', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const order = await rowOf(ui, 'Order export')
      const running = await rowOf(ui, 'Reminder emails')

      expect(order.status).toBeUndefined()
      expect(running.status?.text).toBe('Running')
    })

    test('paints every text in a theme colour, so it reads in a light theme as in a dark one', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await act(ui, 'pick:Pricing page')

      expect(colorsIn(await ui.drawn())).toEqual(isTerminal ? ['subtle', 'text'] : ['inactive', 'text'])
    })

    test('shows every other state capitalised in the muted colour', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const muted = (await rowOf(ui, 'Reminder emails')).status?.color
      const statuses = await Promise.all(
        ['Reminder emails', 'Tier rows', 'Release notes'].map(async name => (await rowOf(ui, name)).status),
      )

      expect(statuses).toEqual([
        { text: 'Running', color: muted, weight: 'regular' },
        { text: 'Waiting on Zoe', color: muted, weight: 'regular' },
        { text: 'Running', color: muted, weight: 'regular' },
      ])
    })

    test('draws the agent button only on a goal whose agent is running', async ($, on) => {
      const { ui } = await mountBand($, on, surface, {
        liveAgents: [LIVE_AGENT, 'unrelated'],
        finishedAgents: ['gone9'],
      })

      expect((await rowOf(ui, 'Order export')).end).toEqual(['Button agent-Order export'])
      expect((await ui.find({ key: 'agent-Order export' }))?.props.label).toBe('agent')
      expect(await ui.find({ key: 'agent-Reminder emails' })).toBeUndefined()
    })

    test('the agent button puts that agent in the main view', async ($, on) => {
      const { ui, calls } = await mountBand($, on, surface, { liveAgents: [LIVE_AGENT] })

      await ui.press({ key: 'agent-Order export' })

      expect(calls.viewed).toEqual([LIVE_AGENT])
      expect(await ui.find({ key: 'agent-Order export' })).toBeDefined()
    })

    test('draws no agent button for an agent that has finished', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { finishedAgents: [LIVE_AGENT] })

      expect((await rowOf(ui, 'Order export')).end).toEqual([])
    })

    test("says so on an agent button the surface cannot open, then hides that agent's alone", async ($, on) => {
      const view = { deny: 'the session draws none' }
      const { ui, files, clock } = await mountBand($, on, surface, { liveAgents: [LIVE_AGENT], view })

      await ui.press({ key: 'agent-Order export' })
      expect((await ui.find({ key: 'agent-Order export' }))?.props.label).toBe("can't open")
      await clock.advance(2000)

      expect(await ui.find({ key: 'agent-Order export' })).toBeUndefined()
      expect(await ui.find({ key: 'agent-Reminder emails' })).toBeDefined()
      const logged = new RegExp(`^\\S+ ${surface} agent ${LIVE_AGENT} view: the session draws none\\n$`)
      expect(files.get(FAULT_LOG)).toMatch(logged)
    })

    test('shows a running goal whose agent finished as "No agent", after the goals that need you', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { finishedAgents: ['gone9'] })

      const reminder = await rowOf(ui, 'Reminder emails')

      expect(reminder.status).toEqual({ text: 'No agent', weight: 'medium', color: 'text' })
      expect(reminder.end).toEqual(['status'])
      expect(await goalRows(ui)).toEqual([
        'goal-Pricing page',
        'goal-Order export',
        'goal-Reminder emails',
        'goal-Release notes',
        'goal-Tier rows',
      ])
    })

    test('shows a running goal that names no agent as "No agent"', async ($, on) => {
      const goals = [{ name: 'Docs site', state: 'running', why: 'write it' }]
      const { ui } = await mountBand($, on, surface, { goals })

      expect((await rowOf(ui, 'Docs site')).status?.text).toBe('No agent')
    })

    test('shows a running goal nothing has happened on for 30 minutes as stalled, and counts it', async ($, on) => {
      const goals = [{ name: 'Docs site', state: 'running', why: 'write it', agent: LIVE_AGENT }]
      const { ui, clock } = await mountBand($, on, surface, { goals, liveAgents: [LIVE_AGENT], now: ON_LOG_DAY })
      expect((await rowOf(ui, 'Docs site')).status?.text).toBe('Running')

      await clock.advance(29 * 60_000)
      expect((await rowOf(ui, 'Docs site')).status?.text).toBe('Running')
      await clock.advance(60_000)
      expect((await rowOf(ui, 'Docs site')).status?.text).toBe('Stalled since 10:42')
      expect((await headerCells(ui)).map(shownText).at(-1)).toBe('Docs site · 1 stalled')
    })

    test('counts the goals whose agent ended apart from those in progress', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { finishedAgents: ['gone9'] })

      expect((await headerCells(ui)).map(shownText)).toEqual(['2 need you · 1 no agent · 1 waiting · 1 in progress'])
    })

    test('collapse folds the band to its header', async ($, on) => {
      const { ui } = await mountBand($, on, surface)
      expect((await ui.find({ key: 'fold' }))?.props.label).toBe('▴')

      await ui.press({ key: 'fold' })

      expect(await goalRows(ui)).toEqual([])
      expect((await headerCells(ui)).map(shownText)).toEqual([FOLDED_HEADER])
      expect((await ui.find({ key: 'fold' }))?.props.label).toBe('▾')
      expect((await ui.findAll({ type: 'Button' })).map(button => button.key)).toEqual(['fold'])
    })

    test('expand restores the goal rows', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await ui.press({ key: 'fold' })
      await ui.press({ key: 'fold' })

      expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
      expect((await ui.find({ key: 'fold' }))?.props.label).toBe('▴')
    })

    test('starts folded, naming the goals in progress', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { folded: true })

      expect(await goalRows(ui)).toEqual([])
      expect((await ui.find({ key: 'fold' }))?.props.label).toBe('▾')
      expect((await headerCells(ui)).map(shownText)).toEqual([FOLDED_HEADER])
    })

    test('starts every row with an empty radio', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const radios = await Promise.all(ORDERED_ROWS.map(row => copyShown(ui, `pick:${row.slice('goal-'.length)}`)))

      expect(radios).toEqual(ORDERED_ROWS.map(() => '○'))
    })

    const pickedTail = isTerminal ? 'Order export' : `Order export · ${HEADER[0]}`
    test('a picked goal fills its radio and leads the collapsed line with its reason, then its name', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await act(ui, 'pick:Order export')
      expect(await copyShown(ui, 'pick:Order export')).toBe('◉')
      await ui.press({ key: 'fold' })

      expect((await headerCells(ui)).map(shownText)).toEqual(['approve the CSV columns', pickedTail])
    })

    test('a picked goal shows on the top line at once, the rows still open', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await act(ui, 'pick:Order export')

      expect((await headerCells(ui)).map(shownText)).toEqual(['approve the CSV columns', pickedTail])
      expect(await goalRows(ui)).toEqual(firstThen('Order export'))
      expect((await ui.find({ key: 'fold' }))?.props.label).toBe('▴')
    })

    test('picking the same goal again keeps it', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await act(ui, 'pick:Order export')
      await act(ui, 'pick:Order export')

      expect(await copyShown(ui, 'pick:Order export')).toBe('◉')
    })

    test('draws the goal alone on the highest priority as picked, from the file alone', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [RELEASE_2, { ...TIED_GOAL, priority: -1 }] })

      expect(await copyShown(ui, 'pick:Release 2')).toBe('◉')
      expect(await copyShown(ui, 'pick:Tier rows')).toBe('○')
    })

    test('shows six goals, the highest priority first, and a pressable "+N more in the log" past six', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })

      expect(await goalRows(ui)).toEqual(SIX_ROWS)
      expect(await copyShown(ui, 'more')).toBe('+2 more in the log')
      expect(await ui.find({ key: 'less' })).toBeUndefined()
    })

    test('"+N more in the log" shows every goal, then "show less" in its place', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })

      await act(ui, 'more')

      expect(await goalRows(ui)).toEqual(ALL_ROWS)
      expect(await copyShown(ui, 'less')).toBe('show less')
      expect(await ui.find({ key: 'more' })).toBeUndefined()
    })

    test('"show less" brings back the first six and "+N more in the log"', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })
      await act(ui, 'more')

      await act(ui, 'less')

      expect(await goalRows(ui)).toEqual(SIX_ROWS)
      expect(await copyShown(ui, 'more')).toBe('+2 more in the log')
      expect(await ui.find({ key: 'less' })).toBeUndefined()
    })

    test('holds the topics and releases rows back with the goals past six', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })

      expect(await ui.find({ key: 'list-topics' })).toBeUndefined()
      expect(await ui.find({ key: 'list-releases' })).toBeUndefined()
    })

    test('"+N more in the log" shows the topics and releases rows after every goal, then "show less"', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })

      await act(ui, 'more')

      const rows = childrenOf((await ownBand(ui)) as Drawn).map(row => row.props?.key)
      expect(rows.slice(-4)).toEqual(['goal-Goal 7', 'list-topics', 'list-releases', 'less'])
    })

    test('"show less" hides the topics and releases rows again', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: EIGHT_GOALS })
      await act(ui, 'more')

      await act(ui, 'less')

      expect(await ui.find({ key: 'list-topics' })).toBeUndefined()
      expect(await ui.find({ key: 'list-releases' })).toBeUndefined()
    })

    test('passes to the engine in a session that is not the coordinator', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { coordinator: 'session-coordinator' })

      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
    })

    test('passes to the engine before any coordinator session is recorded', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { coordinator: null })

      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
    })

    test('passes to the engine when the goals file has no goals', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: [] })

      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
    })

    test('passes to the engine while a survey holds the band', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { hasSurvey: true })

      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
    })

    test('draws the pinned expanded band', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: PINNED_GOALS, liveAgents: [LIVE_AGENT] })

      expect(withoutHandles(await ownBand(ui))).toEqual(EXPANDED_BAND[surface])
    })

    test('draws the pinned folded band', async ($, on) => {
      const { ui } = await mountBand($, on, surface, { goals: PINNED_GOALS, liveAgents: [LIVE_AGENT] })

      await ui.press({ key: 'fold' })

      expect(withoutHandles(await ownBand(ui))).toEqual(FOLDED_BAND[surface])
    })
  })
}

type Extra = Partial<PromptSubmitInput>
const typed = (text: string, extra: Extra = {}) =>
  ({ text, wait: false, origin: { kind: 'composer' }, ...extra }) as PromptSubmitInput
const fromAgent = (from: string, body: string, extra: Extra = {}) => ({
  text: `<agent-message from="${from}">\n${body}\n</agent-message>`,
  wait: false,
  origin: { kind: 'peer' },
  ...extra,
}) as PromptSubmitInput
const queuedTogether = (from: string, ...bodies: string[]) => fromAgent(from, '', {
  text: `Another Claude session sent a message:\n${bodies.map(body => fromAgent(from, body).text).join('\n')}`,
})
const notified = (from: string, result: string): PromptSubmitInput => ({
  text: `<task-notification>\n<task-id>${from}</task-id>\n<status>completed</status>\n<result>${result}</result>\n`
    + '</task-notification>',
  wait: false,
  origin: { kind: 'task-notification' },
})
const ended = (agentId: string, reason: TurnCompleteInput['reason'] = 'answer') =>
  ({ answer: 'idle', durationMs: 1, isAborted: reason === 'aborted', turnId: `t-${agentId}`, reason, agentId }) as
    TurnCompleteInput
const mainEnded = (answer: string): TurnCompleteInput =>
  ({ answer, durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' }) as TurnCompleteInput
const dialogs = (calls: Calls) => calls.tools.filter(call => (call as { tool?: string }).tool === 'AskUserQuestion')
const modelTurn = async ($: Engine, turnId = 'turn-1') => {
  const stream = $.turn.step({ turnId, index: 0, model: 'claude-test', messageCount: 1 })
  let step = await stream.next()
  while (step.done !== true) step = await stream.next()
  return step.value.answer
}
const withModel = (on: On, log: string[]) => {
  on('turn.step', async function* (_$, e) {
    log.push('model asked')
    yield { kind: 'text', index: 0, text: 'from the model' }
    return {
      turnId: e.turnId, index: e.index, answer: 'from the model', toolUses: [], stopReason: 'end_turn', usage: null,
    }
  })
}
const ON_DAY: World = { delivers: true, now: ON_LOG_DAY }
const ROUTES = { 'merge it': 'Order export', 'and the seeder?': 'Order export', 'move the rows': 'Tier rows' }
const coordinators = (calls: Calls) => calls.spawned.filter(spawned => spawned.type === COORDINATOR_TYPE)
const forwardOf = (files: Map<string, string>, inbox: readonly InboxMessage[], at = -1) =>
  files.get(inbox.at(at)?.file ?? '') ?? ''
const scriptCalls = (calls: Calls, script: string) =>
  calls.ran.filter(argv => argv[1]?.endsWith(`/scripts/${script}`)).map(argv => argv.slice(3))
const REPLY = ['Merged.', '', '**Needs you:**', '- [Orders](https://x/1): approve it', '', 'Running: none.', '',
  'Next: Orders — approve it'].join('\n')
const QUESTIONS = JSON.stringify({ questions: [
  { question: 'Push now?', header: 'Push', options: [{ label: 'Yes' }, { label: 'No' }] },
  { question: 'Which base?', header: 'Base', options: [{ label: 'main' }, { label: 'quality' }] },
] })

describe('the band routes each message to one lane, with no model turn', () => {
  test("files what you type in its lane and starts that lane's coordinator, answering the turn itself", async (
    $,
    on,
  ) => {
    const asked: string[] = []
    withModel(on, asked)
    const { calls, files, inbox } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))

    expect(scriptCalls(calls, 'lanes.sh')[0]).toEqual(['route', 'user', '--text', 'merge it'])
    expect(forwardOf(files, inbox)).toBe(`USER 10:42\nmerge it\n${BAND_LINES}\nLane: Order export`)
    expect(coordinators(calls)).toEqual([expect.objectContaining({ description: 'C Order export', agentId: 'c1' })])
    expect(coordinators(calls)[0]?.prompt).toContain('<lane> = "Order export"')
    expect(coordinators(calls)[0]?.prompt)
      .toMatch(/\n\nUSER 10:42\nmerge it\nPicked goal: none\nPriorities: .*\nLane: Order export$/)
    expect(inbox[0]?.sentTo).toBe('c1')
    expect(await modelTurn($)).toBe('→')
    expect(asked).toEqual([])
  })

  test('routes by the goal picked on the band when the model cannot say', async ($, on) => {
    withModel(on, [])
    const { ui, calls } = await mountBand($, on, 'terminal', ON_DAY)

    await act(ui, 'pick:Tier rows')
    await $.prompt.submit(typed('status?'))

    expect(scriptCalls(calls, 'lanes.sh').filter(args => args[0] === 'route')).toEqual([
      ['route', 'user', '--text', 'status?'],
      ['route', 'user', '--picked', 'Tier rows', '--text', 'status?'],
    ])
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Tier rows'])
  })

  // 2 Dec: six follow-ups to other goals' replies went to the picked goal, which answered them as its own.
  test('sends a message naming no goal to the goal the model reads it as answering, not the picked one', async (
    $,
    on,
  ) => {
    withModel(on, [])
    const { ui, calls } = await mountBand($, on, 'terminal', { ...ON_DAY, picks: { 'status?': 'sure\tOrder export' } })

    await act(ui, 'pick:Tier rows')
    await $.prompt.submit(typed('status?'))

    expect(scriptCalls(calls, 'pick-lane.sh')).toEqual([['--text', 'status?']])
    expect(scriptCalls(calls, 'lanes.sh').filter(args => args[0] === 'route')).toEqual([
      ['route', 'user', '--text', 'status?'],
    ])
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export'])
    expect(calls.tools.filter(call => (call as { tool?: string }).tool === 'AskUserQuestion')).toEqual([])
  })

  test('never asks the model about a message that names its goal', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, picks: {} })

    await $.prompt.submit(typed('merge it'))

    expect(scriptCalls(calls, 'pick-lane.sh')).toEqual([])
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export'])
  })

  test('sends a message the model reads as answering two goals to both lanes, each told of the other', async (
    $,
    on,
  ) => {
    withModel(on, [])
    const { calls, files, inbox } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      picks: { 'both merged?': 'sure\tOrder export\tTier rows' },
    })

    await $.prompt.submit(typed('both merged?'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export', 'C Tier rows'])
    expect(forwardOf(files, inbox, 0)).toBe(`USER 10:42\nboth merged?\n${BAND_LINES}\nLane: Order export\nAlso sent to: Tier rows`)
    expect(forwardOf(files, inbox, 1)).toBe(`USER 10:42\nboth merged?\n${BAND_LINES}\nLane: Tier rows\nAlso sent to: Order export`)
    expect(dialogs(calls)).toEqual([])
  })

  test('asks which goals when the model is unsure, several clickable, and the clicks decide', async ($, on) => {
    withModel(on, [])
    const question = 'Which goals does "ok run it" speak to?'
    const { calls } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      picks: { 'ok run it': 'unsure\tOrder export\nOrder export\tTier rows\tgeneral' },
      answers: { [question]: 'Tier rows' },
    })

    await $.prompt.submit(typed('ok run it'))

    type Asked = { questions?: { question: string; multiSelect?: boolean; options: { label: string }[] }[] }
    const asked = calls.tools.flatMap(call => (call as Asked).questions ?? [])
    expect(asked.map(each => each.question)).toEqual([question])
    expect(asked[0]?.multiSelect).toBe(true)
    expect(asked[0]?.options.map(option => option.label)).toEqual(['Order export', 'Tier rows', 'Not a goal'])
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Tier rows'])
  })

  test('two goals clicked, the message goes to both', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      picks: { 'ok run it': 'unsure\tOrder export\nOrder export\tTier rows\tgeneral' },
      answers: { 'Which goals does "ok run it" speak to?': 'Order export, Tier rows' },
    })

    await $.prompt.submit(typed('ok run it'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export', 'C Tier rows'])
  })

  test('the dialog clicked away, the model\'s picks stand', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      picks: { 'ok run it': 'unsure\tOrder export\tTier rows\nOrder export\tTier rows\tgeneral' },
    })

    await $.prompt.submit(typed('ok run it'))

    expect(dialogs(calls)).toHaveLength(1)
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export', 'C Tier rows'])
  })

  test('"Not a goal" sends an unsure message to general', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      picks: { 'ok run it': 'unsure\tOrder export\nOrder export\tgeneral' },
      answers: { 'Which goals does "ok run it" speak to?': 'Not a goal' },
    })

    await $.prompt.submit(typed('ok run it'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C general'])
  })

  test('a model that fails routes as before and logs why', async ($, on) => {
    withModel(on, [])
    const { ui, calls, files } = await mountBand($, on, 'terminal', { ...ON_DAY, picks: {} })

    await act(ui, 'pick:Tier rows')
    await $.prompt.submit(typed('status?'))

    expect(files.get(FAULT_LOG)).toMatch(/ pick-lane\.sh: goals\.sh: refused\n/)
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Tier rows'])
  })

  test('sends a second message for a lane into its running coordinator, never a second one', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))
    await modelTurn($)
    await $.prompt.submit(typed('and the seeder?'))

    expect(coordinators(calls)).toHaveLength(1)
    const forward = `USER 10:42\nand the seeder?\n${BAND_LINES}\nLane: Order export`
    expect(calls.sent).toEqual([{ to: 'c1', text: forward }])
  })

  test('never starts a second coordinator beside a running one it cannot reach', async ($, on) => {
    withModel(on, [])
    const { calls, inbox } = await mountBand($, on, 'terminal', { ...ON_DAY, delivers: false, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))
    await $.prompt.submit(typed('and the seeder?'))

    expect(coordinators(calls)).toHaveLength(1)
    expect(inbox.map(message => message.sentTo)).toEqual(['c1', null])
  })

  test('takes what you type while the session\'s own turn runs to its lane, never to the model', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    const submitted = await $.prompt.submit(typed('merge it', { turnId: 'turn-busy' }))

    expect(submitted.drop).toBe('coordinator: went to the Order export lane')
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export'])
  })

  test('names every lane a message typed during the session\'s own turn went to', async ($, on) => {
    withModel(on, [])
    await mountBand($, on, 'terminal', { ...ON_DAY, picks: { 'both merged?': 'sure\tOrder export\tTier rows' } })

    const submitted = await $.prompt.submit(typed('both merged?', { turnId: 'turn-busy' }))

    expect(submitted.drop).toBe('coordinator: went to the Order export and Tier rows lanes')
  })

  test("runs another goal's lane beside it", async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))
    await modelTurn($)
    await $.prompt.submit(typed('move the rows'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export', 'C Tier rows'])
  })

  test('resumes a lane whose coordinator ended, however long ago; starts it afresh once its context is large',
    async ($, on) => {
      withModel(on, [])
      const { calls, clock, inbox, agents } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

      await $.prompt.submit(typed('merge it'))
      await modelTurn($)
      await $.turn.complete(ended('c1'))
      expect(inbox).toEqual([])
      await clock.advance(60 * 60 * 1000)
      await $.prompt.submit(typed('and the seeder?'))
      await modelTurn($, 'turn-2')
      expect(calls.sent.map(sent => sent.to)).toEqual(['c1'])
      await $.turn.complete(ended('c1'))

      const first = agents.find(agent => agent.id === 'c1')
      if (first !== undefined) Object.assign(first, { tokenCount: 200_000 })
      await $.prompt.submit(typed('merge it'))
      expect(coordinators(calls).map(spawned => spawned.agentId)).toEqual(['c1', 'c2'])
    })

  test("keeps the lane's coordinator on disk, and after a restart resumes it rather than starting a fresh one",
    async ($, on) => {
      withModel(on, [])
      const saved = JSON.stringify([{ lane: 'Order export', agentId: 'c7', endedAt: 1, handled: 3, activeAt: 1 }])
      const { calls, clock, files } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, runsFile: saved })

      await $.prompt.submit(typed('merge it'))
      await modelTurn($)
      expect(calls.sent.map(sent => sent.to)).toEqual(['c7'])
      expect(coordinators(calls)).toEqual([])
      await clock.advance(5000)
      expect(JSON.parse(files.get(RUNS_FILE) ?? '[]')[0]?.agentId).toBe('c7')
    })

  test('keeps one coordinator for a lane however many messages it has had', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    for (let n = 1; n <= 9; n += 1) {
      await $.prompt.submit(typed('merge it'))
      await modelTurn($, `turn-${n}`)
      await $.turn.complete(ended(coordinators(calls).at(-1)?.agentId ?? ''))
    }

    expect(coordinators(calls).map(spawned => spawned.agentId)).toEqual(['c1'])
  })

  test("gives a stopped coordinator's messages back, and starts its lane afresh with them", async ($, on) => {
    withModel(on, [])
    const { calls, inbox } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))
    await $.turn.complete(ended('c1', 'aborted'))

    expect(coordinators(calls).map(spawned => spawned.agentId)).toEqual(['c1', 'c2'])
    expect(inbox.map(message => message.sentTo)).toEqual(['c2'])
  })

  test('holds the day lane until the others end, and every other lane while it runs', async ($, on) => {
    withModel(on, [])
    const routes = { ...ROUTES, '/coordinator:handoff': 'day' }
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes })
    const descriptions = () => coordinators(calls).map(spawned => spawned.description)

    await $.prompt.submit(typed('merge it'))
    await modelTurn($)
    await $.prompt.submit(typed('# Hand off', { command: { name: 'coordinator:handoff', args: '' } }))
    await modelTurn($, 'turn-2')
    expect(descriptions()).toEqual(['C Order export'])

    await $.turn.complete(ended('c1'))
    expect(descriptions()).toEqual(['C Order export', 'C day'])

    await $.prompt.submit(typed('move the rows'))
    expect(descriptions()).toEqual(['C Order export', 'C day'])
    await $.turn.complete(ended('c2'))
    expect(descriptions()).toEqual(['C Order export', 'C day', 'C Tier rows'])
  })

  test('/coordinator:end holds every other lane past the close, each message saying so', async ($, on) => {
    withModel(on, [])
    const routes = { ...ROUTES, '/coordinator:end': 'day' }
    const { calls, files, inbox } = await mountBand($, on, 'terminal', { ...ON_DAY, routes })
    const descriptions = () => coordinators(calls).map(spawned => spawned.description)

    await $.prompt.submit(typed('merge it'))
    await modelTurn($)
    await $.prompt.submit(typed('# End the day', { command: { name: 'coordinator:end', args: '' } }))
    await modelTurn($, 'turn-2')
    await $.prompt.submit(typed('and the seeder?'))
    await modelTurn($, 'turn-3')
    await $.turn.complete(ended('c1'))
    await $.turn.complete(ended('c2'))
    await $.prompt.submit(typed('move the rows'))

    expect(descriptions()).toEqual(['C Order export', 'C day'])
    expect(await modelTurn($, 'turn-4')).toBe(
      '→ Tier rows, held. Day: closed at 10:42 (/coordinator:end): nothing runs until /coordinator:start')
    expect(forwardOf(files, inbox)).toBe(`USER 10:42\nmove the rows\n${BAND_LINES}\n`
      + 'Day: closed at 10:42 (/coordinator:end): nothing runs until /coordinator:start\nLane: Tier rows')
  })

  test('/coordinator:start lifts the hold an end left', async ($, on) => {
    withModel(on, [])
    const routes = { '/coordinator:end': 'day' }
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes })

    await $.prompt.submit(typed('# End the day', { command: { name: 'coordinator:end', args: '' } }))
    await modelTurn($)
    await $.turn.complete(ended('c1'))
    await $.prompt.submit(typed('/coordinator:start', { command: { name: 'coordinator:start', args: '' } }))

    expect(calls.submitted.at(-1)?.context).toEqual(['Picked goal: none', PRIORITIES, 'Lanes: launch day'])
  })

  test("routes a worker's result to its lane by its description, another session's message by route", async (
    $,
    on,
  ) => {
    withModel(on, [])
    const tell = 'TELL from acme-2b\nOrders (abc): merged'
    const { calls, files, inbox, agents } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      routes: { [tell]: 'Order export' },
    })
    agents.push({ id: 'w9', type: WORKER_TYPE, description: 'W9 Tier rows', status: 'completed' })

    const worker = await $.prompt.submit(notified('w9', 'Pushed. 412 passed.'))
    const told = await $.prompt.submit({
      text: '<cross-session-message from="acme-2b">\nOrders (abc): merged\n</cross-session-message>',
      wait: false,
      origin: { kind: 'peer' },
    })

    expect(worker.drop).toBe("coordinator: w9's result went to the Tier rows lane")
    expect(told.drop).toBe('coordinator: told the Order export lane')
    expect(forwardOf(files, inbox, 0)).toMatch(/^WORKER w9\n<task-notification>/)
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Tier rows', 'C Order export'])
  })

  test("routes another session's tell by lanes.sh even before today's log exists, never to day", async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, now: DAY_AFTER_LOG })

    const told = await $.prompt.submit({
      text: '<cross-session-message from="2026-12-16 08:38 [a47ded]">\nx: y\n- Asked: /coordinator:end\n'
        + '</cross-session-message>',
      wait: false,
      origin: { kind: 'peer' },
    })

    expect(scriptCalls(calls, 'lanes.sh').filter(args => args[0] === 'route').map(args => args[1])).toEqual(['tell'])
    expect(told.drop).toBe('coordinator: told the general lane')
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C general'])
  })

  test("takes a worker's result to the day lane while it runs, which has every goal", async ($, on) => {
    withModel(on, [])
    const routes = { '/coordinator:end': 'day' }
    const { calls, files, inbox, agents } = await mountBand($, on, 'terminal', { ...ON_DAY, routes })
    agents.push({ id: 'w9', type: WORKER_TYPE, description: 'W9 Tier rows', status: 'running' })

    await $.prompt.submit(typed('# End the day', { command: { name: 'coordinator:end', args: '' } }))
    await modelTurn($)
    await $.prompt.submit(notified('w9', 'Wrapped up: half-done.'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C day'])
    expect(forwardOf(files, inbox)).toMatch(/^WORKER w9\n/)
    expect(calls.sent.at(-1)?.to).toBe('c1')
  })

  test("finds a worker's lane from the goal that names it once the list dropped it", async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', ON_DAY)

    await $.prompt.submit(notified('gone9', 'Sent.'))

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Reminder emails'])
  })

  test("leaves the delivery of an agent no lane knows to the model", async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', ON_DAY)

    expect((await $.prompt.submit(notified('x1', 'Found it.'))).drop).toBeUndefined()
    expect(calls.spawned).toEqual([])
  })

  test('takes a message to the day lane before the log exists, since it opens it', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, now: DAY_AFTER_LOG, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))

    expect(scriptCalls(calls, 'lanes.sh').some(args => args[0] === 'route')).toBe(false)
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C day'])
  })

  test('adds the running goals whose agent ended to the forward', async ($, on) => {
    withModel(on, [])
    const { files, inbox } = await mountBand($, on, 'terminal', { ...ON_DAY, finishedAgents: ['gone9'] })

    await $.prompt.submit(typed('status?'))

    expect(forwardOf(files, inbox)).toBe(`USER 10:42\nstatus?\n${BAND_LINES}\n`
      + 'No agent: Reminder emails (running, but its agent ended: set each with goals.sh)\nLane: general')
  })

  test('forwards a typed command as its line, not the skill text it expands to', async ($, on) => {
    withModel(on, [])
    const { files, inbox } = await mountBand($, on, 'terminal', ON_DAY)

    const command = { name: 'coordinator:end', args: 'note for tomorrow' }
    await $.prompt.submit(typed('# End the day\n…', { command }))

    expect(forwardOf(files, inbox)).toMatch(/^USER 10:42\n\/coordinator:end note for tomorrow\n/)
  })

  test('falls back to the model, the band lines beside the prompt, when the inbox cannot take it', async ($, on) => {
    const asked: string[] = []
    withModel(on, asked)
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, lanesFail: true })

    await $.prompt.submit(typed('merge it'))

    expect(calls.submitted.at(-1)).toEqual({ text: 'merge it', context: ['Picked goal: none', PRIORITIES] })
    expect(await modelTurn($)).toBe('from the model')
  })

  test('relays nothing in a session that is not the coordinator', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, coordinator: 'session-coordinator' })

    await $.prompt.submit(typed('status?'))
    await $.prompt.submit(notified('w1', 'done'))

    expect(calls.submitted.map(submitted => submitted.context)).toEqual([undefined, undefined])
    expect(calls.spawned).toEqual([])
  })

  const entry = (name: string, kind: FsEntry['kind']): FsEntry => ({ name, kind, size: 1, mtimeMs: 1, isLink: false })
  const IMAGES = `/tmp/claude-501/-work/${THIS_SESSION}/images`
  const savedPictures = (base: string, names: readonly string[]) => new Map([
    [base, [entry('claude-501', 'dir'), entry('claude-pdf-1', 'dir'), entry('notes.txt', 'file')]],
    [`${base}/claude-501`, [entry('-elsewhere', 'dir'), entry('-work', 'dir')]],
    [`${base}/claude-501/-work/${THIS_SESSION}/images`, names.map(name => entry(name, 'file'))],
  ])
  const attached = (count: number) => ({
    attachments: Array.from({ length: count }, (_, index) => ({ type: 'image' as const, id: `image-${index}` })),
  })

  test("adds a line per picture saved for the prompt, its path whole, between the words and the band's", async (
    $,
    on,
  ) => {
    withModel(on, [])
    const { files, inbox, listings } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      listings: savedPictures('/tmp', ['1.png']),
    })

    listings.set(IMAGES, ['1.png', '2.png', '3.png'].map(name => entry(name, 'file')))
    await $.prompt.submit(typed('like this', attached(2)))
    await $.prompt.submit(typed('and merge it'))

    const pictureLines = `Picture: ${IMAGES}/2.png\nPicture: ${IMAGES}/3.png`
    expect(forwardOf(files, inbox, 0)).toBe(`USER 10:42\nlike this\n${pictureLines}\n${BAND_LINES}\nLane: general`)
    expect(forwardOf(files, inbox, 1)).toBe(`USER 10:42\nand merge it\n${BAND_LINES}\nLane: general`)
    expect(files.get(FAULT_LOG) ?? '').not.toMatch(/pictures:/)
  })

  test('looks for the pictures under CLAUDE_CODE_TMPDIR when it is set', async ($, on) => {
    withModel(on, [])
    const env = { ORCHESTRATOR_LOGS: LOGS_DIR, CLAUDE_CODE_TMPDIR: '/scratch/tmp/' }
    const { files, inbox, listings } = await mountBand($, on, 'terminal', {
      ...ON_DAY,
      env,
      listings: savedPictures('/scratch/tmp', []),
    })

    listings.set(`/scratch/tmp/claude-501/-work/${THIS_SESSION}/images`, [entry('1.png', 'file')])
    await $.prompt.submit(typed('like this', attached(1)))

    expect(forwardOf(files, inbox)).toContain(`\nPicture: /scratch/tmp/claude-501/-work/${THIS_SESSION}/images/1.png\n`)
  })

  test('says so when a picture came with the prompt but no saved file is found, and logs what it saw', async (
    $,
    on,
  ) => {
    withModel(on, [])
    const { files, inbox } = await mountBand($, on, 'terminal', ON_DAY)

    await $.prompt.submit(typed('like this', attached(1)))

    expect(forwardOf(files, inbox)).toContain(
      '\nPicture: attached, but not saved where the band looks (no images folder for this session yet)\n',
    )
    expect(files.get(FAULT_LOG)).toContain('pictures: 1 attached, 0 saved in no images folder')
  })
})

describe("a lane's signals", () => {
  const started = async ($: Engine, on: On, world: World = {}) => {
    withModel(on, [])
    const band = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, ...world })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    return band
  }

  test('REPLY pastes what goals.sh reply prints as the answer, its row shortened, once', async ($, on) => {
    const { calls, setReply } = await started($, on)
    setReply(REPLY)

    const submitted = await $.prompt.submit(fromAgent('c1', 'REPLY'))

    expect(submitted.drop).toBeUndefined()
    expect(calls.submitted.at(-1)?.text).toBe('REPLY')
    expect(await modelTurn($)).toBe(REPLY)
    expect(scriptCalls(calls, 'goals.sh').filter(args => args[0] === 'reply')).toEqual([['reply', '--new']])
    expect((await $.prompt.submit(fromAgent('c1', 'REPLY'))).drop)
      .toBe('coordinator: nothing new to reply from the Order export lane')
  })

  test('REPLY --status asks goals.sh for every open goal, the picked one named', async ($, on) => {
    const { ui, calls, setReply } = await started($, on)
    setReply(REPLY)

    await act(ui, 'pick:Order export')
    await $.prompt.submit(fromAgent('c1', 'REPLY --status'))

    expect(scriptCalls(calls, 'goals.sh').filter(args => args[0] === 'reply'))
      .toEqual([['reply', '--picked', 'Order export', '--status']])
  })

  test('a REPLY that lands in a running turn goes to the model with the reply under it', async ($, on) => {
    const { calls, setReply } = await started($, on)
    setReply(REPLY)

    await $.prompt.submit(fromAgent('c1', 'REPLY', { turnId: 'turn-busy' }))

    expect(calls.submitted.at(-1)?.text).toBe(`REPLY\n${REPLY}`)
  })

  test('marks the replies shown when it pastes one, and seen with what you type next', async ($, on) => {
    const { calls, setReply } = await started($, on)
    setReply(REPLY)
    const marks = () => scriptCalls(calls, 'goals.sh').filter(args => ['shown', 'seen'].includes(args[0] ?? ''))
    const before = marks().length

    await $.prompt.submit(fromAgent('c1', 'REPLY'))
    await modelTurn($)
    await $.prompt.submit(typed('ok'))

    expect(marks().slice(before)).toEqual([['shown', THIS_SESSION], ['seen', THIS_SESSION]])
  })

  test('marks nothing shown for a reply that lands while you type, so its threads stay unseen', async ($, on) => {
    const { calls, setReply, typeInPrompt } = await started($, on)
    setReply(REPLY)
    const shown = () => scriptCalls(calls, 'goals.sh').filter(args => args[0] === 'shown')

    await typeInPrompt('and the')
    await $.prompt.submit(fromAgent('c1', 'REPLY'))

    expect(shown()).toEqual([])
  })

  test('ASK opens the dialog under the day\'s Q number and files the answers in the lane', async ($, on) => {
    const { calls, files, inbox } = await started($, on)

    const submitted = await $.prompt.submit(fromAgent('c1', `ASK\n${QUESTIONS}`))

    expect(submitted.drop).toBe('coordinator: Q1 asked and answered')
    expect(scriptCalls(calls, 'lanes.sh').find(args => args[0] === 'ask')?.slice(0, 3))
      .toEqual(['ask', 'add', 'Order export'])
    expect(forwardOf(files, inbox)).toBe('ANSWER Q1\nPush now?: Yes\nWhich base?: main')
    expect(calls.sent.at(-1)).toEqual({ to: 'c1', text: 'ANSWER Q1\nPush now?: Yes\nWhich base?: main' })
  })

  test('launches the SPAWN that came queued with a REPLY, and still prints the reply', async ($, on) => {
    const { calls, setReply } = await started($, on)
    setReply(REPLY)

    const submitted = await $.prompt.submit(queuedTogether('c1', 'REPLY', 'SPAWN 35 · description: W35 x'))

    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.description))
      .toEqual(['W35 Order export'])
    expect(submitted.text).toBe('REPLY')
    expect(await modelTurn($)).toBe(REPLY)
  })

  test('launches the SPAWN under a REPLY in the same message, and still prints the reply', async ($, on) => {
    const { calls, setReply } = await started($, on)
    setReply(REPLY)

    const submitted = await $.prompt.submit(fromAgent('c1', 'REPLY\nSPAWN 35 · description: W35 x · model: opus'))

    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.description))
      .toEqual(['W35 Order export'])
    expect(submitted.text).toBe('REPLY')
    expect(await modelTurn($)).toBe(REPLY)
  })

  test('prints the reply that came queued with an ASK first, and opens the dialog when that turn ends', async (
    $,
    on,
  ) => {
    const { calls, files, inbox, setReply } = await started($, on)
    setReply(REPLY)

    await $.prompt.submit(queuedTogether('c1', 'REPLY', `ASK\n${QUESTIONS}`))

    expect(dialogs(calls)).toEqual([])
    expect(await modelTurn($)).toBe(REPLY)
    await $.turn.complete(mainEnded(REPLY))
    expect(dialogs(calls)).toHaveLength(2)
    expect(scriptCalls(calls, 'lanes.sh').find(args => args[0] === 'ask')?.slice(0, 3))
      .toEqual(['ask', 'add', 'Order export'])
    expect(forwardOf(files, inbox)).toBe('ANSWER Q1\nPush now?: Yes\nWhich base?: main')
  })

  test('acts on the ASK, SPAWN and REPLY of one hand-back: workers, then the reply, then the dialog', async ($, on) => {
    const { calls, files, inbox, setReply } = await started($, on)
    setReply(REPLY)
    const handBack = ['[Subagent hand-back] The report follows:', '  ASK', `  ${QUESTIONS}`,
      '  SPAWN 468 · description: W468 Order export · model: sonnet', '  REPLY'].join('\n')

    const submitted = await $.prompt.submit(fromAgent('c1', handBack))

    expect(submitted.drop).toBeUndefined()
    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.description))
      .toEqual(['W468 Order export'])
    expect(dialogs(calls)).toEqual([])
    expect(await modelTurn($)).toBe(REPLY)
    await $.turn.complete(mainEnded(REPLY))
    expect(dialogs(calls)).toHaveLength(2)
    expect(forwardOf(files, inbox)).toBe('ANSWER Q1\nPush now?: Yes\nWhich base?: main')
    await $.turn.complete(mainEnded(REPLY))
    expect(dialogs(calls)).toHaveLength(2)
  })

  test('asks at once when the ASK comes with a reply that has nothing new', async ($, on) => {
    const { calls } = await started($, on)

    const submitted = await $.prompt.submit(fromAgent('c1', `REPLY\nASK\n${QUESTIONS}`))

    expect(submitted.drop).toBe('coordinator: Q1 asked and answered')
    expect(dialogs(calls)).toHaveLength(2)
  })

  test('sends a part it cannot read back to the lane and logs it, never dropping it as a turn end', async ($, on) => {
    const { files, inbox } = await started($, on)
    const handBack = '[Subagent hand-back] The report follows:\n  ASK\n  {"questions": [\n  REPLY'

    const submitted = await $.prompt.submit(fromAgent('c1', handBack))

    expect(submitted.drop).not.toBe('coordinator: the Order export lane ended its turn')
    expect(forwardOf(files, inbox))
      .toBe("UNREAD ASK: its questions are not JSON in AskUserQuestion's shape; send it again")
    expect(files.get(FAULT_LOG)).toMatch(/the Order export lane's ASK: its questions are not JSON/)
  })

  test('sends an ASK back unread when a question is not one sentence the reader answers in one word (user, 17 Dec)',
    async ($, on) => {
      const refusal = '"Some lost messages reach us without a vendor. Can n8n…": 2 sentences, not one\nAsk it as one sentence.'
      const { calls, files, inbox } = await started($, on, { shapeRefusal: refusal })

      const submitted = await $.prompt.submit(fromAgent('c1', `ASK\n${QUESTIONS}`))

      expect(dialogs(calls)).toEqual([])
      expect(submitted.drop).toBe('coordinator: the Order export lane\'s message went back unread')
      expect(forwardOf(files, inbox)).toBe('UNREAD ASK: "Some lost messages reach us without a vendor. Can n8n…": 2 '
        + 'sentences, not one; Ask it as one sentence.; send it again')
      expect(calls.ran.find(argv => argv[1]?.endsWith('/question-shape.sh'))?.slice(2))
        .toEqual(['Push now?', 'Which base?'])
    })

  test('asks anyway when the shape check itself fails, and logs it', async ($, on) => {
    const { calls, files } = await started($, on, { runExitCode: 1 })

    await $.prompt.submit(fromAgent('c1', `ASK\n${QUESTIONS}`))

    expect(dialogs(calls)).toHaveLength(2)
    expect(files.get(FAULT_LOG)).toMatch(/the Order export lane's questions went unchecked/)
  })

  test('launches a brief once, however often its SPAWN line comes', async ($, on) => {
    const { calls } = await started($, on)

    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))
    const again = await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))

    expect(again.drop).toBe('coordinator: 0 workers launched for the Order export lane')
    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE)).toHaveLength(1)
  })

  test("holds a worker's script lines to its lane too, naming the line", async ($, on) => {
    await started($, on)
    await $.prompt.submit(fromAgent('c1', 'SPAWN 36 · description: W36 x'))
    const line = "export ORCHESTRATOR_LANE='Order export'; bash /plugin/scripts/goals.sh /l/d.md list"

    const bare = await $.tool.call({ tool: 'Bash', command: 'bash /plugin/scripts/goals.sh /l/d.md list', agentId: 'w2' } as never)
    const own = await $.tool.call({ tool: 'Bash', command: line, agentId: 'w2' } as never)

    expect(bare.deny).toBe(`coordinator: run it with your lane, exactly: ${line}`)
    expect(own.deny).toBeUndefined()
  })

  test('answers two turns queued at once in the order they came', async ($, on) => {
    const { setReply } = await started($, on)
    setReply(REPLY)

    await $.prompt.submit(fromAgent('c1', 'REPLY'))
    await $.prompt.submit(typed('and the seeder?'))

    expect(await modelTurn($, 'turn-a')).toBe(REPLY)
    expect(await modelTurn($, 'turn-b')).toBe('→')
  })

  test('SPAWN passes fable on, for a plan or a review', async ($, on) => {
    const { calls } = await started($, on)

    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 plan · model: fable'))

    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.model)).toEqual(['fable'])
  })

  test('SPAWN of a reviewer launches the reviewer type, which the lane addresses as a worker', async ($, on) => {
    const { calls } = await started($, on)

    await $.prompt.submit(fromAgent('c1', 'SPAWN 36 · description: W36 Orders · type: reviewer'))

    expect(calls.spawned.map(spawned => spawned.type)).toContain(`${PLUGIN}:reviewer`)
  })

  test('SPAWN launches each worker as W<n> <lane> on its brief and puts it on the goal', async ($, on) => {
    const { calls } = await started($, on)

    const submitted = await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x · model: sonnet'))

    expect(submitted.drop).toBe('coordinator: 1 workers launched for the Order export lane')
    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE)).toEqual([{
      type: WORKER_TYPE,
      description: 'W35 Order export',
      prompt: `Your brief: ${LOGS_DIR}/briefs/35.md`,
      model: 'sonnet',
      agentId: 'w2',
    }])
    expect(scriptCalls(calls, 'goals.sh').filter(args => args[0] === 'set'))
      .toEqual([['set', 'Order export', '--state', 'running', '--agent', 'w2']])
  })

  test('launches no worker once /coordinator:end is in, and tells the lane why', async ($, on) => {
    const { calls, files, inbox } = await started($, on, { routes: { ...ROUTES, '/coordinator:end': 'day' } })
    await $.prompt.submit(typed('# End the day', { command: { name: 'coordinator:end', args: '' } }))
    await modelTurn($, 'turn-1')

    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x · model: sonnet'))

    expect(calls.spawned.filter(spawned => spawned.type === WORKER_TYPE)).toEqual([])
    expect(forwardOf(files, inbox))
      .toBe('SPAWN FAILED 35: Day: ending since 10:42 (/coordinator:end): finish this turn, start nothing new')
  })

  test("drops a lane's turn end, however it arrives, and a message that is no signal", async ($, on) => {
    const { calls, files } = await started($, on)
    const handBack = '[Subagent hand-back] The report follows:\n  idle'
    const count = calls.submitted.length

    const turnEnd = 'coordinator: the Order export lane ended its turn'
    expect((await $.prompt.submit(notified('c1', 'idle'))).drop).toBe(turnEnd)
    expect((await $.prompt.submit(fromAgent('c1', handBack))).drop).toBe(turnEnd)
    expect((await $.prompt.submit(fromAgent('c1', 'I merged it.'))).drop)
      .toBe("coordinator: the Order export lane's message was not a signal")
    expect(calls.submitted).toHaveLength(count)
    expect(files.get(FAULT_LOG)).toMatch(/the Order export lane sent neither REPLY, ASK nor SPAWN/)
  })

  test("drops a replaced coordinator's late turn end, and still prints its late REPLY", async ($, on) => {
    const { calls, agents, setReply } = await started($, on)
    await $.turn.complete(ended('c1'))
    const first = agents.find(agent => agent.id === 'c1')
    if (first !== undefined) Object.assign(first, { tokenCount: 200_000 })
    await $.prompt.submit(typed('merge it'))
    expect(coordinators(calls).map(spawned => spawned.agentId)).toEqual(['c1', 'c2'])
    const asked = calls.submitted.length

    const late = await $.prompt.submit(fromAgent('c1', '[Subagent hand-back] The report follows:\n  idle'))
    expect(late.drop).toBe('coordinator: the Order export lane ended its turn')
    expect(calls.submitted).toHaveLength(asked)

    setReply(REPLY)
    await $.prompt.submit(fromAgent('c1', 'REPLY'))
    expect(calls.submitted.at(-1)?.text).toBe('REPLY')
    expect(coordinators(calls)).toHaveLength(2)
  })

  test('drops a notification whose report came as a message, from any agent', async ($, on) => {
    await started($, on)
    const repeated = 'This agent\'s report was delivered to you as a message from "c1" (its SubagentHandback call).'

    expect((await $.prompt.submit(notified('c1', repeated))).drop).toBe('coordinator: its report came as a message')
    expect((await $.prompt.submit(notified('w1', repeated))).drop).toBe('coordinator: its report came as a message')
  })

  test('stops a coordinator that made no tool call for 15 minutes, and starts its lane afresh', async ($, on) => {
    const { calls, clock } = await started($, on)

    await clock.advance(15 * 60 * 1000 + 5000)
    expect(calls.stopped).toEqual(['c1'])
    await $.turn.complete(ended('c1', 'aborted'))

    expect(coordinators(calls).map(spawned => spawned.agentId)).toEqual(['c1', 'c2'])
  })

  test('keeps a coordinator that calls tools running', async ($, on) => {
    const { calls, clock } = await started($, on)

    for (let minute = 0; minute < 20; minute += 5) {
      await clock.advance(5 * 60 * 1000)
      await $.tool.call({ tool: 'Bash', command: 'date +%H:%M', agentId: 'c1' } as never)
    }

    expect(calls.stopped).toEqual([])
  })
})

describe('a worker that ends without a report', () => {
  const SILENT = /^WORKER w2 ENDED WITHOUT REPORT\n/
  const HAND_BACK = '[Subagent hand-back] The report follows:\n  Pushed. 412 passed.'
  const launched = async ($: Engine, on: On) => {
    withModel(on, [])
    const band = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))
    const silentSends = () => band.calls.sent.filter(sent => SILENT.test(sent.text))
    const endRun = async (reason: TurnCompleteInput['reason'] = 'answer') => {
      const worker = band.agents.find(agent => agent.id === 'w2')
      if (worker !== undefined) worker.status = 'completed'
      await $.turn.complete(ended('w2', reason))
    }
    return { ...band, silentSends, endRun }
  }

  const resume = (agentId: string) => ({
    subagentType: WORKER_TYPE, description: 'W35 Order export', prompt: 'the sleep finished', tool_use_id: 'toolu_9',
    parentModel: 'opus', background: true, fork: false, provider: { plugin: 'engine', tier: 'core' },
    resume: { agentId },
  }) as unknown as AgentSpawnInput
  const pause = async ($: Engine, band: Awaited<ReturnType<typeof launched>>) => {
    const worker = band.agents.find(agent => agent.id === 'w2')
    if (worker !== undefined) worker.status = 'waiting'
    await $.turn.complete(ended('w2'))
  }

  test('keeps a goal from showing as stalled while its worker does anything, and marks it once nothing has',
    async ($, on) => {
      withModel(on, [])
      const goals = [{ name: 'Order export', state: 'running', why: 'build it', agent: 'w2' }]
      const { ui, clock } = await mountBand($, on, 'terminal', { ...ON_DAY, goals, routes: ROUTES })
      await $.prompt.submit(typed('merge it'))
      await modelTurn($, 'turn-0')
      await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))
      const status = async () => (await rowOf(ui, 'Order export')).status?.text

      await clock.advance(20 * 60_000)
      await $.tool.call({ tool: 'Bash', command: 'go test ./...', agentId: 'w2' } as never)
      await clock.advance(20 * 60_000)
      expect(await status()).toBe('Running')
      await clock.advance(10 * 60_000)
      expect(await status()).toBe('Stalled since 11:02')
    })

  test('lets the engine wake a worker paused on its own background work', async ($, on) => {
    const band = await launched($, on)
    await pause($, band)

    expect((await $.agent.spawn(resume('w2'))).deny).toBeUndefined()
  })

  test('lets a finished worker the band launched be resumed: it continues, it starts no second worker',
    async ($, on) => {
      const band = await launched($, on)
      await band.endRun()

      expect((await $.agent.spawn(resume('w2'))).deny).toBeUndefined()
    })

  test('still refuses a resume of a worker the band never launched', async ($, on) => {
    await launched($, on)

    expect((await $.agent.spawn(resume('w9'))).deny).toBe('coordinator: the band launches workers from a lane\'s '
      + 'SPAWN lines')
  })

  test('lets the lane\'s own coordinator be resumed, however it is woken', async ($, on) => {
    await launched($, on)
    const coordinator = {
      ...resume('c1'), subagentType: COORDINATOR_TYPE, description: 'C Order export',
    } as unknown as AgentSpawnInput

    expect((await $.agent.spawn(coordinator)).deny).toBeUndefined()
  })

  test('messages a worker that has sat waiting 3 minutes, then every 3 minutes while it still waits',
    async ($, on) => {
      const band = await launched($, on)
      await pause($, band)
      const nudges = () => band.calls.sent.filter(sent => /^Band: you have been waiting/.test(sent.text))

      await band.clock.advance(2 * 60_000)
      expect(nudges()).toEqual([])
      await band.clock.advance(80_000)
      expect(nudges().map(sent => sent.to)).toEqual(['w2'])
      await band.clock.advance(3 * 60_000)
      expect(nudges().length).toBe(2)
    })

  test('never messages a worker that is running', async ($, on) => {
    const band = await launched($, on)

    await band.clock.advance(10 * 60_000)
    expect(band.calls.sent.filter(sent => /^Band: you have been waiting/.test(sent.text))).toEqual([])
  })

  test('tells its lane within seconds, with no prompt, so the lane can wake it', async ($, on) => {
    const { clock, endRun, silentSends } = await launched($, on)

    await endRun()
    await clock.advance(5000)
    expect(silentSends()).toEqual([])
    await clock.advance(5000)

    expect(silentSends()).toEqual([{
      to: 'c1',
      text: 'WORKER w2 ENDED WITHOUT REPORT\nW35 Order export ended at 10:42 (answer) and no hand-back reached the '
        + 'band. SendMessage to W35 wakes it, memory intact; SPAWN 35 again starts nothing.',
    }])
  })

  test('says nothing when its hand-back reached the lane', async ($, on) => {
    const { calls, clock, endRun, silentSends } = await launched($, on)

    await $.prompt.submit(fromAgent('w2', HAND_BACK))
    await endRun()
    await clock.advance(60_000)

    expect(silentSends()).toEqual([])
    expect(calls.sent.filter(sent => sent.text.startsWith('WORKER w2\n'))).toHaveLength(1)
  })

  test('tells once per run; a run the lane wakes is watched again', async ($, on) => {
    const { clock, endRun, silentSends } = await launched($, on)

    await endRun()
    await clock.advance(60_000)
    expect(silentSends()).toHaveLength(1)

    await $.turn.start({ text: 'one more step', turnId: 't-w2-2', agentId: 'w2' })
    await clock.advance(60_000)
    expect(silentSends()).toHaveLength(1)
    await endRun()
    await clock.advance(10_000)

    expect(silentSends()).toHaveLength(2)
  })

  test('never tells about a run that called SubagentHandback, however long its report waits', async ($, on) => {
    const { calls, clock, endRun, silentSends } = await launched($, on)

    await $.tool.call({ tool: 'SubagentHandback', message: 'Pushed.', agentId: 'w2' } as never)
    await endRun()
    await clock.advance(5 * 60 * 1000)
    expect(silentSends()).toEqual([])
    await $.prompt.submit(fromAgent('w2', HAND_BACK))

    expect(silentSends()).toEqual([])
    expect(calls.sent.filter(sent => sent.text.startsWith('WORKER w2\n'))).toHaveLength(1)
  })

  test('credits a late hand-back to the run that sent it, not to the run woken since', async ($, on) => {
    const { clock, endRun, silentSends } = await launched($, on)

    await $.tool.call({ tool: 'SubagentHandback', message: 'Pushed.', agentId: 'w2' } as never)
    await endRun()
    await $.turn.start({ text: 'one more step', turnId: 't-w2-2', agentId: 'w2' })
    await $.prompt.submit(fromAgent('w2', HAND_BACK))
    await endRun()
    await clock.advance(10_000)

    expect(silentSends()).toHaveLength(1)
  })

  test('sends nothing once /coordinator:off is in, though the run ended before it', async ($, on) => {
    const { calls, clock, endRun } = await launched($, on)
    const before = calls.sent.length

    await endRun()
    await $.prompt.submit(typed('/coordinator:off', { command: { name: 'coordinator:off', args: '' } }))
    await clock.advance(60_000)

    expect(calls.sent.slice(before)).toEqual([])
  })

  test('tells each of two workers that end together once', async ($, on) => {
    const { agents, calls, clock } = await launched($, on)
    await $.prompt.submit(fromAgent('c1', 'SPAWN 36 · description: W36 x'))

    for (const agent of agents.filter(each => ['w2', 'w3'].includes(each.id))) agent.status = 'completed'
    await Promise.all([$.turn.complete(ended('w2')), $.turn.complete(ended('w3'))])
    await clock.advance(10_000)

    const told = calls.sent.filter(sent => sent.text.includes('ENDED WITHOUT REPORT'))
      .map(sent => sent.text.split('\n')[0])
    expect(told.sort()).toEqual(['WORKER w2 ENDED WITHOUT REPORT', 'WORKER w3 ENDED WITHOUT REPORT'])
  })

  test('tells the lane of a worker the poll finds killed or failed', async ($, on) => {
    const { clock, setStatus, silentSends } = await launched($, on)

    await setStatus('w2', 'killed')
    await clock.advance(10_000)

    expect(silentSends().map(sent => sent.text)).toEqual([expect.stringMatching(/ended at 10:42 \(killed\)/)])
  })

  test('watches a running worker it finds after a reload, and never one already ended', async ($, on) => {
    withModel(on, [])
    const { agents, calls, clock } = await mountBand($, on, 'terminal', ON_DAY)
    agents.push(
      { id: 'w8', type: WORKER_TYPE, description: 'W8 Tier rows', status: 'running' },
      { id: 'w9', type: WORKER_TYPE, description: 'W9 Tier rows', status: 'completed' },
    )
    await clock.advance(5000)

    const worker = agents.find(agent => agent.id === 'w8')
    if (worker !== undefined) worker.status = 'completed'
    await $.turn.complete(ended('w8'))
    await clock.advance(60_000)

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Tier rows'])
    expect(coordinators(calls)[0]?.prompt).toContain('\nWORKER w8 ENDED WITHOUT REPORT\nW8 Tier rows ended at 10:42 '
      + '(answer) and no hand-back reached the band. SendMessage to W8 wakes it, memory intact; SPAWN 8 again starts '
      + 'a fresh worker, without that memory.')
    expect(coordinators(calls)[0]?.prompt).not.toContain('w9')
  })

  test("leaves a lane coordinator's own end to the stuck stop", async ($, on) => {
    const { clock, calls } = await launched($, on)

    await $.turn.complete(ended('c1'))
    await clock.advance(60_000)

    expect(calls.sent.some(sent => sent.text.includes('ENDED WITHOUT REPORT'))).toBe(false)
  })
})

describe("today's agents file", () => {
  test('lists the session\'s agents for the lanes, which have no ListAgents', async ($, on) => {
    const { files } = await mountBand($, on, 'terminal', { finishedAgents: ['gone9'] })

    expect(files.get(AGENTS_FILE)).toBe([
      'id\ttype\tdescription\tstatus',
      'c3d4e5\tgeneral-purpose\tc3d4e5\trunning',
      'gone9\tgeneral-purpose\tgone9\tcompleted',
    ].map(row => `${row}\n`).join(''))
  })

  test('is rewritten when a worker only changes status, from running to idle', async ($, on) => {
    const { files, listWorker } = await mountBand($, on, 'terminal')

    await listWorker('c3d4e5', 'idle')

    expect(files.get(AGENTS_FILE)).toMatch(/\nc3d4e5\tgeneral-purpose\tc3d4e5\tidle\n/)
  })

  test('is never written by a session that is not the coordinator', async ($, on) => {
    const { files } = await mountBand($, on, 'terminal', { coordinator: 'session-coordinator' })

    expect(files.has(AGENTS_FILE)).toBe(false)
  })
})

describe('/coordinator:start', () => {
  const start = typed('/coordinator:start', { command: { name: 'coordinator:start', args: '' } })
  const launch = (subagentType: string, description: string) => ({
    subagentType, description, prompt: 'go', tool_use_id: 'toolu_1', parentModel: 'opus', background: true, fork: false,
    provider: { plugin: 'engine', tier: 'core' },
  }) as unknown as AgentSpawnInput

  test('asks the model to launch the day lane while no lane runs, which it may do once', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', ON_DAY)

    await $.prompt.submit(start)
    expect(calls.submitted.at(-1)?.context).toEqual(['Picked goal: none', PRIORITIES, 'Lanes: launch day'])

    const day = launch(COORDINATOR_TYPE, 'C day')
    expect((await $.agent.spawn(day)).agentId).toBe('c1')
    expect((await $.agent.spawn(day)).deny)
      .toBe('coordinator: the band starts lanes itself; the day lane only after /coordinator:start')
  })

  test('holds every lane until the model launches the day lane, then the day lane until it ends', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })
    const descriptions = () => coordinators(calls).map(spawned => spawned.description)

    await $.prompt.submit(start)
    await $.prompt.submit(typed('merge it'))
    expect(descriptions()).toEqual([])

    expect((await $.agent.spawn(launch(COORDINATOR_TYPE, 'C day'))).agentId).toBe('c1')
    expect(descriptions()).toEqual(['C day'])
    await $.turn.complete(ended('c1'))
    expect(descriptions()).toEqual(['C day', 'C Order export'])
  })

  test('names the session for its start once that turn ends, and only after /coordinator:start', async ($, on) => {
    withModel(on, [])
    const renames: unknown[] = []
    on('command.run', async (_$, e) => {
      renames.push(e)
      return { text: '' }
    })
    await mountBand($, on, 'terminal', ON_DAY)

    await $.prompt.submit(start)
    expect(renames).toEqual([])
    await $.turn.complete({ answer: 'Starting the day.', durationMs: 1, isAborted: false, turnId: 'turn-1',
      reason: 'answer' })
    await $.turn.complete({ answer: 'ok', durationMs: 1, isAborted: false, turnId: 'turn-2', reason: 'answer' })
    expect(renames).toMatchObject([{ command: 'rename', args: 'Day · Tue 20 Oct 10:42' }])
  })

  test('leaves a relay session that never ran /coordinator:start unnamed', async ($, on) => {
    withModel(on, [])
    const renames: unknown[] = []
    on('command.run', async (_$, e) => {
      renames.push(e)
      return { text: '' }
    })
    await mountBand($, on, 'terminal', ON_DAY)

    await $.prompt.submit(typed('merge it'))
    await $.turn.complete({ answer: 'ok', durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' })
    expect(renames).toEqual([])
  })

  test("frees the day lane's place when the model ends the start without launching it", async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(start)
    await $.prompt.submit(typed('merge it'))
    await $.turn.complete({ answer: '', durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' })

    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export'])
    expect((await $.agent.spawn(launch(COORDINATOR_TYPE, 'C day'))).deny).toMatch(/^coordinator: the band starts/)
  })

  test('files it in the day lane while another lane runs, answering the turn itself', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(typed('merge it'))
    await modelTurn($)
    await $.prompt.submit(start)

    expect(await modelTurn($, 'turn-2')).toBe('→')
    expect(coordinators(calls).map(spawned => spawned.description)).toEqual(['C Order export'])
  })

  test('refuses a model any other coordinator or a worker', async ($, on) => {
    withModel(on, [])
    await mountBand($, on, 'terminal', ON_DAY)

    expect((await $.agent.spawn(launch(COORDINATOR_TYPE, 'C Orders'))).deny)
      .toMatch(/^coordinator: the band starts lanes itself/)
    expect((await $.agent.spawn(launch(WORKER_TYPE, 'W1 Orders'))).deny)
      .toBe("coordinator: the band launches workers from a lane's SPAWN lines")
  })
})

describe('the coordinator command makes this session the coordinator', () => {
  const ran = (name: string): PromptSubmitInput => ({
    text: `/${name}`,
    wait: false,
    origin: { kind: 'composer' },
    command: { name, args: '' },
  })

  test('run as /coordinator:start', async ($, on) => {
    const { ui, files } = await mountBand($, on, 'terminal', { coordinator: 'session-coordinator' })

    await $.prompt.submit(ran('coordinator:start'))

    expect(files.get(SESSION_FILE)).toBe(THIS_SESSION)
    expect((await headerCells(ui)).map(shownText)).toEqual([FOLDED_HEADER])
  })

  for (const name of ['coordinator:handoff', 'start', 'other:start', 'coordinator', 'coordinator-goals:coordinator']) {
    test(`not as /${name}`, async ($, on) => {
      const { ui, files } = await mountBand($, on, 'terminal', { coordinator: 'session-coordinator' })

      await $.prompt.submit(ran(name))

      expect(files.get(SESSION_FILE)).toBe('session-coordinator\n')
      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
    })
  }
})

describe('the logs folder', () => {
  test('is the plugin setting, before ORCHESTRATOR_LOGS', { options: { logs: LOGS_DIR } }, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal', { env: { ORCHESTRATOR_LOGS: '/elsewhere' } })

    expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
  })

  test('is ORCHESTRATOR_LOGS while the setting is empty', { options: { logs: '' } }, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal')

    expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
  })
})

describe('the Next line of an answer leaves the pick', () => {
  const answered = (answer: string): TurnCompleteInput => ({
    answer,
    durationMs: 1,
    isAborted: false,
    turnId: 'turn-1',
    reason: 'answer',
  })
  const pickedRows = async (ui: Band) => {
    const radios = await Promise.all(ORDERED_ROWS.map(row => copyShown(ui, `pick:${row.slice('goal-'.length)}`)))
    return ORDERED_ROWS.filter((_, index) => radios[index] === '◉')
  }

  test('where the user put it, or unset', async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal')

    await $.turn.complete(answered('Next: Release notes — merge it'))
    expect(await pickedRows(ui)).toEqual([])

    await act(ui, 'pick:Order export')
    await $.turn.complete(answered('Order export is with its agent.\nNext: Pricing page — pick a base'))
    expect(await pickedRows(ui)).toEqual(['goal-Order export'])
  })
})

describe("the check on a lane's last reply reaches the next forward, never the band", () => {
  const spoken = (answer: string): TurnCompleteInput => ({
    answer,
    durationMs: 1,
    isAborted: false,
    turnId: 'turn-1',
    reason: 'answer',
  })
  const LONG = 'Order export is done and reviewed, the CSV has the country column now. '.repeat(8).trim()
  const CLOSED = 'Order export is done.\n\nNeeds you: nothing.\nNext: Pricing page — pick a base'
  const NEEDS_YOU = Array.from({ length: 6 }, (_, index) =>
    `- Goal ${index + 1}: merge [#${4990 + index}](https://github.com/acme/web/pull/${4990 + index}), Dave approved`)
  const SCRIPTED = ['Merged.', '', '**Needs you:**', ...NEEDS_YOU, 'Next: Goal 1 — merge it'].join('\n')
  const started = async ($: Engine, on: On, world: World = {}) => {
    withModel(on, [])
    const band = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, ...world })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    return band
  }
  type Band = Awaited<ReturnType<typeof started>>
  const replied = async ($: Engine, band: Band, reply: string) => {
    band.setReply(reply)
    await $.prompt.submit(fromAgent('c1', 'REPLY'))
    await modelTurn($, `turn-${band.calls.submitted.length}`)
  }
  const bandLinesAfter = async ($: Engine, band: Band) => {
    await $.prompt.submit(typed('ok'))
    await modelTurn($, `turn-${band.calls.submitted.length}`)
    return forwardOf(band.files, band.inbox).split('\n').slice(2)
  }

  test('says how far a long reply ran past the cap, and draws nothing for it', async ($, on) => {
    const band = await started($, on)

    await replied($, band, LONG)

    expect(await band.ui.find({ type: 'Text', text: /Last reply/ })).toBeUndefined()
    expect(await bandLinesAfter($, band))
      .toEqual(['Picked goal: none', PRIORITIES, `Last reply: ${LONG.length} of 400 prose characters`, 'Lane: general'])
  })

  test('leaves the closing lines out of the count, however many goals need you', async ($, on) => {
    const band = await started($, on)

    await replied($, band, SCRIPTED)

    expect(await bandLinesAfter($, band)).toEqual(['Picked goal: none', PRIORITIES, 'Lane: general'])
  })

  test('names the closing line a run-ending reply lacks, and a draft left "above"', async ($, on) => {
    const band = await started($, on)

    await replied($, band, 'Pushed both.\nTest leads: post the Victor reply above.\nNext: Release 1 — merge')

    expect(await bandLinesAfter($, band))
      .toEqual([
        'Picked goal: none',
        PRIORITIES,
        'Last reply: no Needs you line · draft left "above"',
        'Lane: general',
      ])
  })

  test('caps each thread on its own, and names the one past the cap', async ($, on) => {
    const band = await started($, on)
    const half = LONG.slice(0, 300)
    const thread = (name: string, text: string) => `### ${name}\n\n> **You, 14:02:** and?\n\n${text}`
    const closing = 'Needs you: nothing.\nNext: Pricing page — pick a base'

    await replied($, band, `${thread('Order export', half)}\n\n${thread('Tier rows', half)}\n\n${closing}`)
    expect(await bandLinesAfter($, band)).toEqual(['Picked goal: none', PRIORITIES, 'Lane: general'])

    await replied($, band, `${thread('Order export', half)}\n\n${thread('Tier rows', LONG)}\n\n${closing}`)
    expect(await bandLinesAfter($, band)).toEqual([
      'Picked goal: none',
      PRIORITIES,
      `Last reply: Tier rows: ${LONG.length} of 400 prose characters`,
      'Lane: general',
    ])
  })

  test('goes with one prompt only', async ($, on) => {
    const band = await started($, on)

    await replied($, band, LONG)
    await bandLinesAfter($, band)

    expect(await bandLinesAfter($, band)).toEqual(['Picked goal: none', PRIORITIES, 'Lane: general'])
  })

  test("checks nothing in the session's own words", async ($, on) => {
    const band = await started($, on)

    await $.turn.complete(spoken(LONG))

    expect(await bandLinesAfter($, band)).toEqual(['Picked goal: none', PRIORITIES, 'Lane: general'])
  })

  test('takes its cap from ORCHESTRATOR_REPLY_CAP, and checks no length at 0', async ($, on) => {
    const band = await started($, on, { env: { ORCHESTRATOR_LOGS: LOGS_DIR, ORCHESTRATOR_REPLY_CAP: '10' } })

    await replied($, band, CLOSED)

    expect(await bandLinesAfter($, band))
      .toEqual(['Picked goal: none', PRIORITIES, 'Last reply: 21 of 10 prose characters', 'Lane: general'])
  })

  test('writes the flagged reply to the extra-turn log once, through goals.sh beside the newest log', async ($, on) => {
    const band = await started($, on)

    await replied($, band, LONG)
    await bandLinesAfter($, band)
    await bandLinesAfter($, band)

    const turns = band.calls.ran.filter(argv => argv[3] === 'turn')
    expect(turns).toHaveLength(1)
    expect(turns[0]?.[1]).toEndWith('/scripts/goals.sh')
    expect(turns[0]?.slice(2)).toEqual([
      `${LOGS_DIR}/${LOG_NAME}`, 'turn', 'add',
      '--trigger', 'band',
      '--title', `Reply flagged: ${LONG.length} of 400 prose characters`,
      '--quote', `Last reply: ${LONG.length} of 400 prose characters`,
      '--cost', 'the next reply repairs the flagged one',
      '--avoid', 'fewer, shorter --say lines, under the reply cap',
    ])
  })

  test('logs a fault, and still names the reply, when goals.sh refuses the entry', async ($, on) => {
    const band = await started($, on, { runExitCode: 1 })

    await replied($, band, LONG)

    expect(await bandLinesAfter($, band))
      .toEqual(['Picked goal: none', PRIORITIES, `Last reply: ${LONG.length} of 400 prose characters`, 'Lane: general'])
    expect(band.files.get(FAULT_LOG)).toMatch(/ extra turn not logged: goals\.sh: refused\n/)
  })
})

describe("the relaying session's calls", () => {
  type Call = Parameters<Engine['tool']['call']>[0]
  const LOG = `${LOGS_DIR}/${LOG_NAME}`
  const GOALS_CALL: Call = { tool: 'Bash', command: `bash /plugin/scripts/goals.sh ${LOG} list` }
  const RELAYS = 'coordinator: this session only relays: the band takes what you type to its lane'
  const RELAY: Call[] = [
    { tool: 'AskUserQuestion', questions: [] },
    { tool: 'ListAgents' },
    { tool: 'TaskStop', task_id: 'c1' },
    { tool: 'ToolSearch', query: 'select:SendMessage', max_results: 1 },
  ]
  const WORK: Call[] = [
    GOALS_CALL,
    { tool: 'Bash', command: 'date +%H:%M' },
    { tool: 'Read', file_path: LOG },
    { tool: 'Edit', file_path: `${LOGS_DIR}/builds/orders.md`, old_string: 'a', new_string: 'b' },
    { tool: 'Write', file_path: `${LOGS_DIR}/builds/orders.md`, content: 'x' },
    { tool: 'WebFetch', url: 'https://example.com', prompt: 'x' },
    { tool: 'mcp__claude_ai_ClickUp__clickup_update_task', task_id: '42', status: 'on qa' },
  ]
  const start = async ($: Engine, on: On, world: World = {}) => {
    withModel(on, [])
    on('tool.check', () => ({ decision: 'ask' as const }))
    const band = await startBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, ...world })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    return band
  }
  const inLane = (call: Call, agentId = 'c1') => ({ ...call, agentId }) as unknown as Call
  const denials = async ($: Engine, calls: readonly Call[]) => {
    const denied: (string | undefined)[] = []
    for (const call of calls) denied.push((await $.tool.call(call)).deny)
    return denied
  }

  test('lets asking, listing, stopping and searching through, any number a turn', async ($, on) => {
    await start($, on)

    expect(await denials($, [...RELAY, ...RELAY])).toEqual(Array(RELAY.length * 2).fill(undefined))
  })

  test('refuses any other call, bookkeeping included, and a message to a lane', async ($, on) => {
    await start($, on)

    expect(await denials($, WORK)).toEqual(Array(WORK.length).fill(RELAYS))
    expect((await denials($, [{ tool: 'SendMessage', to: 'c1', message: 'go' }]))[0])
      .toBe('coordinator: the band delivers to the lanes itself: there is nothing to send')
  })

  test("refuses a lane's script line without its lane, naming the exact line; never rewrites a line", async ($, on) => {
    const { calls } = await start($, on)
    const commands = () => calls.tools.map(call => (call as { command?: string }).command)
    const own = `export ORCHESTRATOR_LANE='Order export'; ${GOALS_CALL.command}`
    const other = `export ORCHESTRATOR_LANE='Tier rows'; ${GOALS_CALL.command}`

    expect(await denials($, [inLane(GOALS_CALL)])).toEqual([`coordinator: run it with your lane, exactly: ${own}`])
    expect(await denials($, [inLane({ tool: 'Bash', command: own })])).toEqual([undefined])
    expect(commands().at(-1)).toBe(own)
    expect((await denials($, [inLane({ tool: 'Bash', command: other })]))[0])
      .toMatch(/^coordinator: start a plugin script's line with export ORCHESTRATOR_LANE='Order export';/)
    for (const command of ['git -C /work/orders log -1', 'cd /work/orders && git status --short']) {
      for (const agentId of ['c1', 'w9']) {
        expect(await denials($, [inLane({ tool: 'Bash', command }, agentId)])).toEqual([undefined])
      }
    }
  })

  test('refuses a plugin script inside a chained line, which the band could not give the lane', async ($, on) => {
    await start($, on)
    const alone = 'coordinator: run goals.sh, topics.sh and lanes.sh alone, one per call'

    expect(await denials($, [inLane({ tool: 'Bash', command: `cd /work && ${GOALS_CALL.command}` })])).toEqual([alone])
  })

  test("refuses any agent a write of a topic's page, one with no lane too, and lets it write its notes", async ($, on) => {
    await start($, on)
    const page = `${LOGS_DIR}/refs/topics/2026-10-26-topic-order-export.md`
    const notes = `${LOGS_DIR}/notes/2026-10-26-topic-order-export.md`

    const [lane, stray, own] = await denials($, [
      inLane({ tool: 'Edit', file_path: page, old_string: 'a', new_string: 'b' }),
      inLane({ tool: 'Write', file_path: page, content: 'x' }, 'an-agent-a-worker-launched'),
      inLane({ tool: 'Write', file_path: notes, content: 'x' }),
    ])

    expect(lane).toMatch(/^coordinator: the page is the user's and only topics\.sh writes it/)
    expect(stray).toBe(lane)
    expect(own).toBeUndefined()
  })

  test("refuses a lane an Agent call, another lane's agent and the daily log", async ($, on) => {
    await start($, on)

    const [agent, other, log, main] = await denials($, [
      inLane({ tool: 'Agent', subagent_type: 'Explore', description: 'look', prompt: 'x' }),
      inLane({ tool: 'SendMessage', to: 'c9', message: 'x' }),
      inLane({ tool: 'Edit', file_path: LOG, old_string: 'a', new_string: 'b' }),
      inLane({ tool: 'SendMessage', to: 'main', message: 'REPLY' }),
    ])

    expect(agent).toBe('coordinator: send SPAWN to main instead: the band launches your workers')
    expect(other).toMatch(/^coordinator: message only main and your own workers/)
    expect(log).toBe('coordinator: the daily log is shared: write it with lanes.sh task add|line or decision add')
    expect(main).toBeUndefined()
  })

  test("wakes the lane's own ended worker itself, named W<n> or by id; a live one is named by its id", async ($, on) => {
    const { calls, agents } = await start($, on)
    agents.push(
      { id: 'w5', type: WORKER_TYPE, description: 'W5 Order export', status: 'completed' },
      { id: 'w6', type: WORKER_TYPE, description: 'W6 Order export', status: 'running' },
      { id: 'w7', type: WORKER_TYPE, description: 'W7 Tier rows', status: 'completed' },
    )

    const woken = await $.tool.call(inLane({ tool: 'SendMessage', to: 'W5', message: 'one more step' }))
    expect(calls.sent.at(-1)).toEqual({ to: 'w5', text: 'one more step' })
    const named = await $.tool.call(inLane({ tool: 'SendMessage', to: 'w6 order export', message: 'and this' }))
    const byId = await $.tool.call(inLane({ tool: 'SendMessage', to: 'w6', message: 'and this' }))
    const other = await $.tool.call(inLane({ tool: 'SendMessage', to: 'W7', message: 'not yours' }))

    expect(woken.result).toEqual({ success: true, message: expect.stringMatching(/^W5 Order export had ended/) })
    expect(named.deny).toBe('coordinator: W6 Order export is running: SendMessage to "w6"')
    expect(byId.deny).toBeUndefined()
    expect(other.deny).toMatch(/^coordinator: message only main and your own workers/)
    expect(calls.sent.map(sent => sent.to)).not.toContain('w7')
  })

  test('wakes a worker it launched that has dropped off the agent list', async ($, on) => {
    const { calls, agents } = await start($, on)
    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))
    agents.splice(agents.findIndex(agent => agent.description === 'W35 Order export'), 1)

    const woken = await $.tool.call(inLane({ tool: 'SendMessage', to: 'W35', message: 'one more step' }))

    expect(woken.result).toEqual({ success: true, message: expect.stringMatching(/^W35 Order export had ended/) })
    expect(calls.sent.at(-1)).toEqual({ to: 'w2', text: 'one more step' })
  })

  test('never guards an agent that is no lane, nor a session that is not the coordinator', async ($, on) => {
    await start($, on)

    expect(await denials($, WORK.map(call => inLane(call, 'w1')))).toEqual(Array(WORK.length).fill(undefined))
  })

  test('guards nothing in a session that is not the coordinator', async ($, on) => {
    await start($, on, { coordinator: 'session-coordinator' })

    expect(await denials($, WORK)).toEqual(Array(WORK.length).fill(undefined))
  })

  test("allows a lane's bookkeeping where it would be asked, and nothing else", async ($, on) => {
    await start($, on)
    type Check = Parameters<Engine['tool']['check']>[0]
    const checked = (call: Call, agentId?: string) => {
      const { tool, ...input } = call as { tool: string }
      return { tool, input, ...(agentId ? { agentId } : {}) } as unknown as Check
    }
    const decisions = async (checks: readonly Check[]) => {
      const verdicts: string[] = []
      for (const check of checks) verdicts.push((await $.tool.check(check)).decision)
      return verdicts
    }

    expect(await decisions(WORK.slice(0, 5).map(call => checked(call, 'c1')))).toEqual(Array(5).fill('allow'))
    expect(await decisions(WORK.slice(5).map(call => checked(call, 'c1')))).toEqual(['ask', 'ask'])
    expect(await decisions([checked(GOALS_CALL, 'w1'), checked(GOALS_CALL)])).toEqual(['ask', 'ask'])
  })
})

describe('a "/" typed in VS Code', () => {
  test('passes the band to the engine within one check of the prompt', async ($, on) => {
    const { ui, typeInPrompt } = await mountBand($, on, 'vscode')

    await typeInPrompt('/')

    expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
  })

  test('after other text passes the band to the engine too', async ($, on) => {
    const { ui, typeInPrompt } = await mountBand($, on, 'vscode')

    await typeInPrompt('is this overlapping /')

    expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
  })

  test('draws the band again once the command word ends', async ($, on) => {
    const { ui, typeInPrompt } = await mountBand($, on, 'vscode')
    await typeInPrompt('/coordinator:start')

    await typeInPrompt('/coordinator:start start the day')

    expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
  })

  test('stops checking the prompt once the goals file has no goals', async ($, on) => {
    const { calls, clock, rewriteGoals } = await mountBand($, on, 'vscode')
    await rewriteGoals([])
    const reads = calls.promptReads

    await clock.advance(3000)

    expect(calls.promptReads).toBe(reads)
  })
})

for (const surface of ['terminal', 'desktop'] as const) {
  test(`${surface} never checks the prompt`, async ($, on) => {
    const { calls, clock } = await mountBand($, on, surface)

    await clock.advance(3000)

    expect(calls.promptReads).toBe(0)
  })
}

describe('desktop after a Client fault', () => {
  const BROKEN_NOTE: GoalRow = { name: 'Order export', state: 'needs you', why: 'approve \u001b[31mthe CSV columns' }
  const CLEAN_NOTE: GoalRow = { name: 'Order export', state: 'needs you', why: 'approve the CSV columns' }

  const faultBand = async ($: Engine, on: On, world: World = {}) => {
    const started = await startBand($, on, 'desktop', { ...world, goals: [BROKEN_NOTE, TIED_GOAL] })
    const folded = await mountOn($, 'desktop')
    await folded.press({ key: 'fold' })
    await started.rewriteGoals([CLEAN_NOTE, TIED_GOAL])
    return { ui: await mountOn($, 'desktop'), ...started }
  }

  test('logs the fault with the failing Client and its phase', async ($, on) => {
    const { files } = await faultBand($, on)

    expect(files.get(FAULT_LOG)).toMatch(/^\S+ desktop copy:Order export render: .*control character.*\n$/)
  })

  test('keeps the earlier lines of the faults log', async ($, on) => {
    const { files } = await faultBand($, on, { faultLog: 'earlier fault\n' })

    expect(files.get(FAULT_LOG)).toStartWith('earlier fault\n')
    expect(files.get(FAULT_LOG)).toContain('desktop copy:Order export render:')
  })

  test('carries the lines of the log under the plugin\'s earlier name into its first fault', async ($, on) => {
    const { files } = await faultBand($, on, { oldFaultLog: 'fault as coordinator-goals\n' })

    expect(files.get(FAULT_LOG)).toStartWith('fault as coordinator-goals\n')
    expect(files.get(FAULT_LOG)).toContain('desktop copy:Order export render:')
  })

  test('reads the earlier name no more once its own log exists', async ($, on) => {
    const logs = { faultLog: 'earlier fault\n', oldFaultLog: 'fault as coordinator-goals\n' }
    const { files } = await faultBand($, on, logs)

    expect(files.get(FAULT_LOG)).not.toContain('fault as coordinator-goals')
  })

  test('falls back to a caption note and a ⿻ button', async ($, on) => {
    const { ui } = await faultBand($, on)

    const order = await rowOf(ui, 'Order export')

    expect(await ui.findAll({ type: 'Client' })).toEqual([])
    expect(order.note).toMatchObject({ type: 'Text', text: 'approve the CSV columns', wrap: 'truncate-end' })
    expect(order.title).toEqual(['name', 'note', 'Button copy:Order export'])
  })

  test('copies through the fallback ⿻ button', async ($, on) => {
    const { ui, calls } = await faultBand($, on)

    await ui.press({ key: 'copy:Order export' })

    expect(calls.copied).toEqual([{ text: 'Order export · needs you: approve the CSV columns', surface: 'desktop' }])
    expect(calls.toasts).toEqual([])
    expect(await copyShown(ui, 'copy:Order export')).toBe('copied')
  })
})

describe('shared mode: every session shows the band and does its own work', () => {
  const SHARED = { options: { mode: 'shared' } }
  const LOG = `${LOGS_DIR}/${LOG_NAME}`
  const SESSIONS = `${LOGS_DIR}/.sessions`
  const beats = (...names: string[]) => new Map([[SESSIONS, names.map(name => ({
    name, kind: 'file' as const, size: 1, mtimeMs: ON_LOG_DAY, isLink: false,
  }))]])
  const OTHER_DAY = 'day: held\nsession: session-other\nlog: open\n'
  type Call = Parameters<Engine['tool']['call']>[0]
  const editLog: Call = { tool: 'Edit', file_path: LOG, old_string: 'a', new_string: 'b' }

  test('starts a new session without the band', SHARED, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal', { coordinator: 'session-other', now: ON_LOG_DAY })

    expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
  })

  test('draws it once the session takes the day', SHARED, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })
    await $.prompt.submit(typed('hi'))
    if ((await ui.find({ key: 'fold' }))?.props.label === '▾') await ui.press({ key: 'fold' })

    expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
  })

  for (const [what, text] of [
    ['a GitHub PR link', `look at ${PR_445}.`],
    ['an open goal\'s link', `the ticket: ${TICKET}`],
  ] as const) {
    test(`draws it once ${what} is sent there`, SHARED, async ($, on) => {
      const { ui } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
      await $.prompt.submit(typed(text))
      if ((await ui.find({ key: 'fold' }))?.props.label === '▾') await ui.press({ key: 'fold' })

      expect(await goalRows(ui)).toEqual(ORDERED_ROWS)
    })
  }

  test('stays without it for any other link', SHARED, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
    await $.prompt.submit(typed('read https://docs.example.com/guide first'))

    expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
  })

  test('/coordinator:list opens it and lists the goals, with no model turn', SHARED, async ($, on) => {
    const log: string[] = []
    withModel(on, log)
    const { ui } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
    await $.prompt.submit(typed('/coordinator:list', { command: { name: 'coordinator:list', args: '' } }))

    const answer = await modelTurn($)
    expect(answer.split('\n')[0]).toBe('- Pricing page · needs you: pick a base')
    expect(answer).toContain(`- [Order export](${TICKET}) · needs you: approve the CSV columns`)
    expect(log).toEqual([])
    expect((await headerCells(ui)).length).toBeGreaterThan(0)
  })

  test('gives the prompt to the model with the rules, the goals and the day beside it', SHARED, async ($, on) => {
    const { calls } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })

    await $.prompt.submit(typed('fix the export'))

    const context = calls.submitted.at(-1)?.context ?? []
    expect(calls.submitted.at(-1)?.text).toBe('fix the export')
    expect(context[0]).toMatch(/^Coordinator: shared mode · your goal agent: session:session-this · rules: .*\/assets\/session-rules\.md \(read them before your first write\)$/)
    expect(context.slice(2, 4)).toEqual(['Picked goal: none', PRIORITIES])
    expect(context.at(-1)).toBe('Day: you are the day session: run the Day pickup in the rules first, then this message')
    expect(scriptCalls(calls, 'lanes.sh')).toEqual([])
    expect(calls.spawned).toEqual([])
  })

  test('tells a second session nothing about the day once it is open, and the rules without "read"', SHARED,
    async ($, on) => {
      const { calls } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })

      await $.prompt.submit(typed('one'))
      await $.prompt.submit(typed('two'))

      const context = calls.submitted.at(-1)?.context ?? []
      expect(context[0]).not.toContain('read them')
      expect(context.some(line => line.startsWith('Day:'))).toBe(false)
    })

  test('marks a goal a live session works with that session, and one whose session is gone as no agent', SHARED,
    async ($, on) => {
      const goals: GoalRow[] = [
        { name: 'Mine', state: 'running', agent: 'session:session-this', priority: 3 },
        { name: 'Theirs', state: 'running', agent: 'session:session-other', priority: 2 },
        { name: 'Gone', state: 'running', agent: 'session:session-gone', priority: 1 },
      ]
      const { ui } = await mountBand($, on, 'terminal', {
        goals, coordinator: null, now: ON_LOG_DAY, listings: beats('session-this', 'session-other'),
      })

      const rowText = async (name: string) => shownText((await ui.find({ key: `goal-${name}` })) as Drawn)
      expect(await rowText('Mine')).toContain('this session')
      expect(await rowText('Theirs')).toContain('other session')
      expect(await rowText('Gone')).toContain('No agent')
    })

  test('writes this session\'s heartbeat on each poll', SHARED, async ($, on) => {
    const { files } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })

    expect(files.has(`${SESSIONS}/session-this`)).toBe(true)
  })

  test('lets only the day session edit the daily log by hand', SHARED, async ($, on) => {
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
    await $.prompt.submit(typed('note it'))

    expect((await $.tool.call(editLog)).deny).toMatch(/^coordinator: the daily log is shared/)
    expect((await $.tool.call({ tool: 'Bash', command: 'git status' } as Call)).deny).toBeUndefined()
  })

  test('lets the day session, and a /coordinator:end turn anywhere, edit it', SHARED, async ($, on) => {
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })
    await $.prompt.submit(typed('note it'))
    expect((await $.tool.call(editLog)).deny).toBeUndefined()
  })

  test('lets /coordinator:end edit the log from a session that is not the day\'s', SHARED, async ($, on) => {
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
    await $.prompt.submit(typed('/coordinator:end', { command: { name: 'coordinator:end', args: '' } }))
    expect((await $.tool.call(editLog)).deny).toBeUndefined()
  })

  test('refuses the lanes\' coordinators and workers, and lets other subagents run', SHARED, async ($, on) => {
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })
    const agent = (subagent_type: string) =>
      ({ tool: 'Agent', subagent_type, description: 'x', prompt: 'go' }) as unknown as Call

    expect((await $.tool.call(agent(WORKER_TYPE))).deny).toMatch(/shared mode has no lanes/)
    expect((await $.tool.call(agent(COORDINATOR_TYPE))).deny).toMatch(/shared mode has no lanes/)
    expect((await $.tool.call(agent('Explore'))).deny).toBeUndefined()
  })

  test('names the session that takes the day, and no other', SHARED, async ($, on) => {
    const renames: unknown[] = []
    on('command.run', async (_$, e) => {
      renames.push(e)
      return { text: '' }
    })
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })
    await $.prompt.submit(typed('first of the day'))
    expect(renames).toEqual([])

    await $.turn.complete({ answer: 'hi', durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' })
    await $.turn.complete({ answer: 'hi', durationMs: 1, isAborted: false, turnId: 'turn-2', reason: 'answer' })
    expect(renames).toMatchObject([{ command: 'rename', args: 'Day · Tue 20 Oct 10:42' }])
  })

  test('leaves a session that did not take the day unnamed', SHARED, async ($, on) => {
    const renames: unknown[] = []
    on('command.run', async (_$, e) => {
      renames.push(e)
      return { text: '' }
    })
    await startBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY, dayClaim: OTHER_DAY })
    await $.prompt.submit(typed('later'))
    await $.turn.complete({ answer: 'ok', durationMs: 1, isAborted: false, turnId: 'turn-1', reason: 'answer' })

    expect(renames).toEqual([])
  })

  test('/coordinator:off hides the band and adds nothing beside messages until /coordinator:on', SHARED,
    async ($, on) => {
      withModel(on, [])
      const { ui, calls } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })
      await $.prompt.submit(typed('hi'))
      expect((await headerCells(ui)).length).toBeGreaterThan(0)

      await $.prompt.submit(typed('/coordinator:off', { command: { name: 'coordinator:off', args: '' } }))
      expect(await modelTurn($)).toContain('Coordinator off in every session')
      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)

      await $.prompt.submit(typed('fix the export'))
      expect(calls.submitted.at(-1)?.context).toBeUndefined()
      expect(await ui.drawn()).toMatchObject(ENGINE_BAND)

      await $.prompt.submit(typed('/coordinator:on', { command: { name: 'coordinator:on', args: '' } }))
      expect(await modelTurn($)).toContain('Coordinator on again')
      await $.prompt.submit(typed('hi'))
      expect(calls.submitted.at(-1)?.context?.[0]).toContain('Coordinator: shared mode')
      expect((await headerCells(ui)).length).toBeGreaterThan(0)
    })

  test('relays as before when the mode is relay', { options: { mode: 'relay' } }, async ($, on) => {
    const { ui } = await mountBand($, on, 'terminal', { coordinator: 'session-other' })

    expect(await ui.drawn()).toMatchObject(ENGINE_BAND)
  })
})

describe('/coordinator:stop', () => {
  const STOP = typed('/coordinator:stop', { command: { name: 'coordinator:stop', args: '' } })
  const AFTER = ' Each lane starts again when you write to it; /coordinator:start starts them all.'
  const NOTE = 'STOPPED 10:42: the user stopped this lane and its workers W35 with /coordinator:stop. Wake or relaunch '
    + 'nothing unless the message after this asks for it.'
  const launched = async ($: Engine, on: On) => {
    withModel(on, [])
    const band = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    await $.prompt.submit(fromAgent('c1', 'SPAWN 35 · description: W35 x'))
    return band
  }
  const killed = async ($: Engine, band: Awaited<ReturnType<typeof launched>>, ...ids: string[]) => {
    for (const id of ids) {
      const agent = band.agents.find(each => each.id === id)
      if (agent !== undefined) agent.status = 'killed'
      await $.turn.complete(ended(id, 'aborted'))
    }
  }

  test('stops every lane and worker with no model turn, and starts none of them again by itself', async ($, on) => {
    const band = await launched($, on)

    await $.prompt.submit(STOP)
    expect(band.calls.stopped).toEqual(['w2', 'c1'])
    expect(await modelTurn($, 'turn-1')).toBe(`Stopped at 10:42: the lane Order export and worker W35.${AFTER}`)
    await killed($, band, 'w2', 'c1')
    await band.clock.advance(60_000)

    expect(coordinators(band.calls).map(spawned => spawned.agentId)).toEqual(['c1'])
    expect(band.calls.sent.filter(sent => sent.text.includes('ENDED WITHOUT REPORT'))).toEqual([])
    expect(forwardOf(band.files, band.inbox)).toBe(NOTE)
    expect(band.inbox.map(message => message.sentTo)).toEqual([null, null])
  })

  test('a message to a stopped lane starts it afresh, the stop note before the message', async ($, on) => {
    const band = await launched($, on)
    await $.prompt.submit(STOP)
    await modelTurn($, 'turn-1')
    await killed($, band, 'w2', 'c1')

    await $.prompt.submit(typed('and the seeder?'))

    const prompt = coordinators(band.calls).at(-1)?.prompt ?? ''
    expect(coordinators(band.calls).map(spawned => spawned.description)).toEqual(['C Order export', 'C Order export'])
    expect(prompt.indexOf(NOTE)).toBeGreaterThan(-1)
    expect(prompt.indexOf(NOTE)).toBeLessThan(prompt.indexOf('and the seeder?'))
  })

  test("launches no worker for a stopped lane, and tells the lane why", async ($, on) => {
    const band = await launched($, on)
    await $.prompt.submit(STOP)
    await modelTurn($, 'turn-1')

    await $.prompt.submit(fromAgent('c1', 'SPAWN 36 · description: W36 x'))

    expect(band.calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.agentId))
      .toEqual(['w2'])
    expect(forwardOf(band.files, band.inbox)).toBe(
      'SPAWN FAILED 36: Stopped at 10:42 (/coordinator:stop): nothing starts until the user writes to this lane')
  })

  test('says so when nothing was running', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES })

    await $.prompt.submit(STOP)

    expect(calls.stopped).toEqual([])
    expect(await modelTurn($)).toBe(`Nothing was running at 10:42.${AFTER}`)
  })
})

describe('/coordinator:sloppy', () => {
  const SLOPPY = typed('/coordinator:sloppy', { command: { name: 'coordinator:sloppy', args: '' } })
  const ON_ANSWER = "Sloppy on: what you type now goes to this session's model, which works on it directly. The lanes "
    + 'keep running; their replies and questions wait until you leave with /coordinator:sloppy.'
  const STATUS = 'Sloppy since 10:42 · /coordinator:sloppy returns to relay'
  const LOG = `${LOGS_DIR}/${LOG_NAME}`
  type Call = Parameters<Engine['tool']['call']>[0]
  const started = async ($: Engine, on: On, world: World = {}) => {
    const asked: string[] = []
    withModel(on, asked)
    const band = await mountBand($, on, 'terminal', { ...ON_DAY, routes: ROUTES, ...world })
    await $.prompt.submit(typed('merge it'))
    await modelTurn($, 'turn-0')
    return { ...band, asked }
  }
  const sloppyOn = async ($: Engine) => {
    await $.prompt.submit(SLOPPY)
    return modelTurn($, 'turn-1')
  }
  const contextOf = (calls: Calls) => calls.submitted.at(-1)?.context ?? []
  const denials = async ($: Engine, calls: readonly Call[]) => {
    const denied: (string | undefined)[] = []
    for (const call of calls) denied.push((await $.tool.call(call)).deny)
    return denied
  }

  test('turns on with no model turn; what you type then goes to the model with its lines, not to a lane', async (
    $,
    on,
  ) => {
    const band = await started($, on)

    expect(await sloppyOn($)).toBe(ON_ANSWER)
    expect(band.asked).toEqual([])
    expect(band.calls.status.at(-1)).toBe(STATUS)
    const filed = band.inbox.length
    await $.prompt.submit(typed('why is checkout slow?'))

    expect(band.inbox).toHaveLength(filed)
    const [line = '', logs, ...goalLines] = contextOf(band.calls)
    expect(line).toMatch(/^Sloppy since 10:42 \(\/coordinator:sloppy\): work directly on what the user types/)
    expect(line).toMatch(/rules: .*\/assets\/sloppy-rules\.md \(read them before your first write\)$/)
    expect(logs).toBe(`Logs: ${LOGS_DIR} · today's log: ${LOG}`)
    expect(goalLines).toEqual(BAND_LINES.split('\n'))
    expect(await modelTurn($, 'turn-2')).toBe('from the model')
    expect(band.asked).toEqual(['model asked'])

    await $.prompt.submit(typed('and the cart?'))
    expect(contextOf(band.calls)[0]).toMatch(/sloppy-rules\.md$/)
  })

  test('gives the model what you type while its turn runs, instead of filing it in a lane', async ($, on) => {
    const band = await started($, on)
    await sloppyOn($)
    const filed = band.inbox.length

    const submitted = await $.prompt.submit(typed('also check the logs', { turnId: 'turn-busy' }))

    expect(submitted.drop).toBeUndefined()
    expect(band.inbox).toHaveLength(filed)
  })

  test("holds a lane's reply and question, counted on the status line, and still launches workers and files results",
    async ($, on) => {
      const band = await started($, on)
      band.setReply(REPLY)
      await sloppyOn($)
      const replies = () => scriptCalls(band.calls, 'goals.sh').filter(args => args[0] === 'reply')

      const reply = await $.prompt.submit(fromAgent('c1', 'REPLY\nSPAWN 35 · description: W35 x · model: opus'))
      const asked = await $.prompt.submit(fromAgent('c1', `ASK\n${QUESTIONS}`, { turnId: 'turn-busy' }))
      const result = await $.prompt.submit(notified('w2', 'Pushed. 412 passed.'))

      expect(reply.drop).toBe("coordinator: the Order export lane's reply waits until sloppy ends")
      expect(asked.drop).toBe("coordinator: the Order export lane's question waits until sloppy ends")
      expect(result.drop).toBe("coordinator: w2's result went to the Order export lane")
      expect(band.calls.spawned.filter(spawned => spawned.type === WORKER_TYPE).map(spawned => spawned.description))
        .toEqual(['W35 Order export'])
      expect(replies()).toEqual([])
      expect(dialogs(band.calls)).toEqual([])
      expect(band.calls.submitted.map(submitted => submitted.text).filter(text => text.startsWith('REPLY'))).toEqual([])
      expect(band.calls.status.at(-1))
        .toBe('Sloppy since 10:42 · 1 reply, 1 question waiting · /coordinator:sloppy returns to relay')
    })

  test('leaving takes one model turn that tells the lanes and prints the reply that waited, then relays and asks',
    async ($, on) => {
      const band = await started($, on)
      band.setReply(REPLY)
      await sloppyOn($)
      await $.prompt.submit(fromAgent('c1', 'REPLY'))
      await $.prompt.submit(fromAgent('c1', `ASK\n${QUESTIONS}`))

      await $.prompt.submit(SLOPPY)
      const [ending = '', printed] = contextOf(band.calls)
      expect(ending).toMatch(/^Sloppy ending \(on since 10:42\): tell each goal this session worked on since then/)
      expect(ending).toContain(`/scripts/lanes.sh ${LOG} send "<goal>" --text "<what happened>"`)
      expect(printed).toBe(`Then end the answer with the lanes' reply that waited, word for word:\n${REPLY}`)
      expect(await modelTurn($, 'turn-2')).toBe('from the model')
      expect(dialogs(band.calls)).toEqual([])

      await $.turn.complete(mainEnded('Told Order export.'))
      expect(dialogs(band.calls)).toHaveLength(2)
      expect(forwardOf(band.files, band.inbox)).toBe('ANSWER Q1\nPush now?: Yes\nWhich base?: main')
      expect(band.calls.status.at(-1)).toBeUndefined()

      await $.prompt.submit(typed('and the seeder?'))
      expect(await modelTurn($, 'turn-3')).toBe('→')
    })

  test('a leaving turn cut short keeps sloppy on, so its write-back can be asked for again', async ($, on) => {
    const band = await started($, on)
    await sloppyOn($)

    await $.prompt.submit(SLOPPY)
    await modelTurn($, 'turn-2')
    await $.turn.complete({ ...mainEnded(''), reason: 'aborted', isAborted: true })
    await $.prompt.submit(typed('where was I?'))

    expect(contextOf(band.calls)[0]).toMatch(/^Sloppy since 10:42/)
    expect(band.calls.status.at(-1)).toBe(STATUS)
  })

  test("lets the plugin's own commands go on as ever", async ($, on) => {
    const band = await started($, on)
    await sloppyOn($)

    await $.prompt.submit(typed('# End the day', { command: { name: 'coordinator:end', args: '' } }))

    expect(forwardOf(band.files, band.inbox)).toMatch(/^USER 10:42\n\/coordinator:end\n/)
    expect(await modelTurn($, 'turn-2')).toBe('→')
  })

  test('lets the model work, but keeps the lanes, their launches and the scripts\' files theirs', async ($, on) => {
    await started($, on)
    await sloppyOn($)
    const work: Call[] = [
      { tool: 'Bash', command: 'npm test' },
      { tool: 'Bash', command: `bash /plugin/scripts/lanes.sh ${LOG} send 'Order export' --text 'Fixed the cart'` },
      { tool: 'Read', file_path: LOG },
      { tool: 'Edit', file_path: '/work/shop/cart.ts', old_string: 'a', new_string: 'b' },
      { tool: 'Agent', subagent_type: 'Explore', description: 'look', prompt: 'x' },
      { tool: 'WebFetch', url: 'https://example.com', prompt: 'x' },
    ]

    expect(await denials($, work)).toEqual(Array(work.length).fill(undefined))
    const [send, worker, lane, log, goals, scripted] = await denials($, [
      { tool: 'SendMessage', to: 'c1', message: 'go' },
      { tool: 'Agent', subagent_type: WORKER_TYPE, description: 'W9 x', prompt: 'x' },
      { tool: 'Agent', subagent_type: COORDINATOR_TYPE, description: 'C Tier rows', prompt: 'x' },
      { tool: 'Edit', file_path: LOG, old_string: 'a', new_string: 'b' },
      { tool: 'Write', file_path: `${LOGS_DIR}/${GOALS_NAME}`, content: 'x' },
      { tool: 'Bash', command: `export ORCHESTRATOR_LANE='Order export'; bash /plugin/scripts/goals.sh ${LOG} list` },
    ])
    expect(send).toBe('coordinator: a lane hears from this session through lanes.sh send <goal> --text, which the band '
      + 'delivers')
    expect(worker).toMatch(/^coordinator: the band launches lanes and workers itself/)
    expect(lane).toBe(worker)
    expect(log).toBe('coordinator: the daily log is shared: write it with lanes.sh task add|line or decision add')
    expect(goals).toMatch(/^coordinator: only the scripts write this file/)
    expect(scripted).toBe('coordinator: set or unset no ORCHESTRATOR_ variable yourself')
  })

  test('changes nothing in a session that does not relay', async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { ...ON_DAY, coordinator: 'session-other' })

    await $.prompt.submit(SLOPPY)

    expect(await modelTurn($)).toBe('Only the relaying session has a sloppy mode: nothing changed.')
    expect(calls.status).toEqual([])
  })

  test('changes nothing in shared mode', { options: { mode: 'shared' } }, async ($, on) => {
    withModel(on, [])
    const { calls } = await mountBand($, on, 'terminal', { coordinator: null, now: ON_LOG_DAY })

    await $.prompt.submit(SLOPPY)

    expect(await modelTurn($)).toBe('Shared mode already works in every session directly: nothing changed.')
    expect(calls.status).toEqual([])
  })

  test('ends when another session takes the relay over, and its status line goes', async ($, on) => {
    const band = await started($, on)
    await sloppyOn($)
    expect(band.calls.status.at(-1)).toBe(STATUS)

    band.files.set(SESSION_FILE, 'session-other\n')
    await band.clock.advance(5000)

    expect(band.calls.status.at(-1)).toBeUndefined()
    await $.prompt.submit(SLOPPY)
    expect(await modelTurn($, 'turn-2')).toBe('Only the relaying session has a sloppy mode: nothing changed.')
  })
})
