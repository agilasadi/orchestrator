import { describe, expect, mock, test } from 'claude-code/testing'
import type { Engine, Mounted } from 'claude-code/testing'
import type { FsStat, On, RenderElement } from 'claude-code'

import { GOALS_NAME, LOG_NAME, LOGS_DIR, SESSION_FILE, TICKET } from './fixtures/goals-file'

const SURFACES = ['terminal', 'desktop', 'vscode'] as const
type Surface = (typeof SURFACES)[number]
type Band = Mounted<Surface, 'AbovePrompt'>

const THIS_SESSION = 'session-this'
const EDITOR_APP = 'com.microsoft.VSCode'
const FAULT_LOG = `${LOGS_DIR}/.coordinator-faults.log`
const ENGINE_BAND: RenderElement = { type: 'Box', props: { key: 'engine-band' }, children: [] }
const REFS = `${LOGS_DIR}/refs`
const QUESTIONS = 'questions/2026-10-26-questions-leads delivery.md'
const HEADER = ['name', 'state', 'why', 'link', 'agent', 'priority', 'from', 'ref']
const ROWS = [
  ['Leads follow-up', 'needs you', `answer 3 [delivery 1](${TICKET}) Qs`, TICKET, '', '3', '', QUESTIONS],
  ['Spec read', 'waiting on Zoe', 'read the spec', TICKET, '', '1', '', 'spec.md'],
  ['Order export', 'needs you', `merge [#41](${TICKET})`, TICKET, '', '2', '', ''],
]
const GOALS_FILE = [HEADER, ...ROWS].map(cells => `${cells.join('\t')}\n`).join('')

const file = (realPath: string): FsStat => ({ kind: 'file', size: 1, mtimeMs: 1, isLink: false, realPath })
const folder = (realPath: string): FsStat => ({ kind: 'dir', size: 0, mtimeMs: 1, isLink: false, realPath })

const STATS = new Map([
  [REFS, folder(REFS)],
  [`${REFS}/${QUESTIONS}`, file(`${REFS}/${QUESTIONS}`)],
  [`${REFS}/spec.md`, file('/elsewhere/spec.md')],
  [`${REFS}/topics.md`, file(`${REFS}/topics.md`)],
])

type World = { exitCode?: number; env?: Record<string, string>; stats?: Map<string, FsStat> }

async function mountBand($: Engine, on: On, surface: Surface, world: World = {}) {
  const ran: (readonly string[])[] = []
  const statted: string[] = []
  const files = new Map([
    [`${LOGS_DIR}/${GOALS_NAME}`, GOALS_FILE],
    [SESSION_FILE, THIS_SESSION],
  ])
  const stats = world.stats ?? STATS
  const exitCode = world.exitCode ?? 0

  mock.env(on, { ORCHESTRATOR_LOGS: LOGS_DIR, __CFBundleIdentifier: EDITOR_APP, ...world.env })
  const clock = mock.clock(on)
  on('session.start', async (_$, e) => ({ cwd: e.cwd }))
  on('ui.render', async () => ENGINE_BAND)
  on('fs.exists', async (_$, e) => ({ value: e.path === LOGS_DIR || files.has(e.path) }))
  on('fs.list', async () => ({
    value: [
      { name: LOG_NAME, kind: 'file' as const, size: 1, mtimeMs: 1, isLink: false },
      { name: GOALS_NAME, kind: 'file' as const, size: 1, mtimeMs: 1, isLink: false },
    ],
  }))
  on('store.get', async () => ({ value: undefined }))
  on('fs.read', async (_$, e) => ({ value: files.get(e.path) ?? '' }))
  on('fs.write', async (_$, e) => {
    files.set(e.path, e.text)
    return { value: undefined }
  })
  on('fs.stat', async (_$, e) => {
    statted.push(e.path)
    const stat = stats.get(e.path)
    return stat === undefined ? { deny: 'no such file' } : { value: stat }
  })
  on('agent.list', async () => ({ value: [] }))
  on('session.id', async () => ({ value: THIS_SESSION }))
  on('session.surfaces', async () => ({ value: [surface] }))
  on('process.run', async (_$, e) => {
    ran.push(e.argv)
    const stderr = exitCode === 0 ? '' : `${e.argv[1]} refused`
    return { value: { exitCode, stdout: '', stderr, isStdoutTruncated: false, isStderrTruncated: false } }
  })

  await $.session.start({ cwd: '/work', surface, isInteractive: true })
  const ui = await $.ui.mount({
    plugin: 'coordinator',
    surface,
    component: 'AbovePrompt',
    props: {
      hasSurvey: false,
      isWorking: false,
      maxRows: 20,
      bodyColumns: 120,
      scroll: { offset: 0, bodyRows: 20 },
      view: {},
    },
  })
  await ui.press({ key: 'fold' })
  return { ui, ran, statted, files, clock }
}

async function pick(ui: Band, name: string) {
  const key = `pick:${name}`
  if ((await ui.find({ key }))?.type !== 'Client') {
    await ui.press({ key })
    return
  }
  const desktop = ui as Mounted<'desktop', 'AbovePrompt'>
  await desktop.pointer({ type: 'down', x: 0, y: 0, button: 'left', in: key })
  await desktop.pointer({ type: 'up', x: 0, y: 0, button: 'left', in: key })
}

for (const surface of SURFACES) {
  const opener = surface === 'vscode' ? ['open', '-b', EDITOR_APP] : ['open', '-t']

  describe(surface, () => {
    test('draws an open button on each goal with a ref, and leaves its reason and links as they were', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      expect((await ui.find({ key: 'open:Leads follow-up' }))?.props.label).toBe('open')
      expect((await ui.find({ key: 'open:Spec read' }))?.props.label).toBe('open')
      expect(await ui.find({ key: 'open:Order export' })).toBeUndefined()
      const links = await ui.findAll({ type: 'Link' })
      expect(links.map(link => link.props.href)).toEqual([TICKET, TICKET, TICKET, TICKET, TICKET, TICKET])
    })

    test('draws the open button right after the copy button or the reason, never at the row end', async ($, on) => {
      const { ui } = await mountBand($, on, surface)
      const titleKeys = async (name: string) => {
        const cells = (await ui.find({ key: `goal-${name}` }))?.children as RenderElement[]
        const title = cells.find(cell => cell.props.key === 'title')?.children as RenderElement[]
        return title.map(cell => cell.props.key)
      }

      expect((await titleKeys('Leads follow-up')).slice(-2)).toEqual(['copy:Leads follow-up', 'open:Leads follow-up'])
      expect((await titleKeys('Spec read')).at(-1)).toBe('open:Spec read')
    })

    test(`opens the ref's file with ${opener.join(' ')} in one press`, async ($, on) => {
      const { ui, ran } = await mountBand($, on, surface)

      await ui.press({ key: 'open:Leads follow-up' })

      expect(ran).toEqual([[...opener, `${REFS}/${QUESTIONS}`]])
    })

    test("puts a picked goal's open button on the top line, folded too", async ($, on) => {
      const { ui, ran } = await mountBand($, on, surface)

      await pick(ui, 'Leads follow-up')
      await ui.press({ key: 'fold' })
      await ui.press({ key: 'open' })

      expect(await ui.find({ key: 'open:Leads follow-up' })).toBeUndefined()
      expect(ran.filter(argv => argv[0] === 'open')).toEqual([[...opener, `${REFS}/${QUESTIONS}`]])
    })

    test("opens nothing for a ref that leads outside the references folder, and says can't open", async ($, on) => {
      const { ui, ran, files } = await mountBand($, on, surface)

      await ui.press({ key: 'open:Spec read' })

      expect(ran).toEqual([])
      expect((await ui.find({ key: 'open:Spec read' }))?.props.label).toBe("can't open")
      expect(files.get(FAULT_LOG)).toMatch(`${surface} open spec.md: no file in the references folder\n`)
    })

    test('draws the topics and releases rows last, each with an open button', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      const keys = (await ui.findAll({ type: 'Box' })).map(box => box.key)
      const rows = keys.filter(key => key?.startsWith('goal-') || key?.startsWith('list-'))
      expect(rows.slice(-2)).toEqual(['list-topics', 'list-releases'])
      expect((await ui.find({ key: 'open:list-topics' }))?.props.label).toBe('open')
      expect((await ui.find({ key: 'open:list-releases' }))?.props.label).toBe('open')
    })

    test('draws neither row while folded', async ($, on) => {
      const { ui } = await mountBand($, on, surface)

      await ui.press({ key: 'fold' })

      expect(await ui.find({ key: 'list-topics' })).toBeUndefined()
      expect(await ui.find({ key: 'list-releases' })).toBeUndefined()
    })

    test(`opens the topics list with ${opener.join(' ')} in one press`, async ($, on) => {
      const { ui, ran } = await mountBand($, on, surface)

      await ui.press({ key: 'open:list-topics' })

      expect(ran).toEqual([[...opener, `${REFS}/topics.md`]])
    })

    test("says can't open on a list whose file is missing", async ($, on) => {
      const { ui, ran } = await mountBand($, on, surface)

      await ui.press({ key: 'open:list-releases' })

      expect(ran).toEqual([])
      expect((await ui.find({ key: 'open:list-releases' }))?.props.label).toBe("can't open")
      expect((await ui.find({ key: 'open:list-topics' }))?.props.label).toBe('open')
    })

    test("says can't open when nothing opens the file, logs each opener's reason, then offers open again", async ($, on) => {
      const { ui, files, clock } = await mountBand($, on, surface, { exitCode: 1 })

      await ui.press({ key: 'open:Leads follow-up' })

      expect((await ui.find({ key: 'open:Leads follow-up' }))?.props.label).toBe("can't open")
      const vscode = surface === 'vscode' ? `open -b ${EDITOR_APP}: -b refused; ` : ''
      expect(files.get(FAULT_LOG)).toMatch(`${vscode}open -t: -t refused; xdg-open: ${REFS}/${QUESTIONS} refused\n`)
      await clock.advance(2000)
      expect((await ui.find({ key: 'open:Leads follow-up' }))?.props.label).toBe('open')
    })
  })
}

test('looks for the ref in the folder ORCHESTRATOR_REFS names', async ($, on) => {
  const stats = new Map([
    ['/docs/refs', folder('/docs/refs')],
    [`/docs/refs/${QUESTIONS}`, file(`/docs/refs/${QUESTIONS}`)],
  ])
  const env = { ORCHESTRATOR_REFS: '/docs/refs/' }
  const { ui, ran, statted } = await mountBand($, on, 'terminal', { env, stats })

  await ui.press({ key: 'open:Leads follow-up' })

  expect(statted).toEqual(['/docs/refs', `/docs/refs/${QUESTIONS}`])
  expect(ran).toEqual([['open', '-t', `/docs/refs/${QUESTIONS}`]])
})

test('opens the real path of a ref in a references folder that is a symbolic link', async ($, on) => {
  const stats = new Map([
    [REFS, folder('/real/refs')],
    [`${REFS}/${QUESTIONS}`, file(`/real/refs/${QUESTIONS}`)],
  ])
  const { ui, ran } = await mountBand($, on, 'terminal', { stats })

  await ui.press({ key: 'open:Leads follow-up' })

  expect(ran).toEqual([['open', '-t', `/real/refs/${QUESTIONS}`]])
})
