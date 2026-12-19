import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'
import type { On, RenderElement } from 'claude-code'

import { GOALS_NAME, LOG_NAME, LOGS_DIR, SESSION_FILE, TICKET, goalsFile } from './fixtures/goals-file'

const THIS_SESSION = 'session-this'
const ENGINE_BAND: RenderElement = { type: 'Box', props: { key: 'engine-band' }, children: [] }
const GOAL = `Order export · needs you: approve the CSV columns · ${TICKET}`
const ROW = { name: 'Order export', state: 'needs you', why: 'approve the CSV columns', link: TICKET }

async function mountDesktopBand($: Engine, on: On, coordinator = THIS_SESSION) {
  const calls = { toasts: [] as string[], copied: [] as string[], submitted: [] as string[] }
  const files = new Map([
    [`${LOGS_DIR}/${GOALS_NAME}`, goalsFile([ROW])],
    [SESSION_FILE, coordinator],
  ])

  mock.env(on, { ORCHESTRATOR_LOGS: LOGS_DIR })
  mock.clock(on)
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
  on('agent.list', async () => ({ value: [] }))
  on('session.id', async () => ({ value: THIS_SESSION }))
  on('ui.toast', async (_$, e) => {
    calls.toasts.push(e.text)
    return { value: undefined }
  })
  on('ui.copy', async (_$, e) => {
    calls.copied.push(e.text)
    return { value: { isCopied: true as const } }
  })
  on('prompt.submit', async (_$, e) => {
    calls.submitted.push(e.text)
    return { text: e.text }
  })

  await $.session.start({ cwd: '/work', surface: 'desktop', isInteractive: true })
  const ui = await $.ui.mount({
    plugin: 'coordinator',
    surface: 'desktop',
    component: 'AbovePrompt',
    props: {
      hasSurvey: false,
      isWorking: false,
      maxRows: 20,
      bodyColumns: 80,
      scroll: { offset: 0, bodyRows: 20 },
      view: {},
    },
  })
  if ((await ui.find({ key: 'fold' })) !== undefined) {
    await ui.press({ key: 'fold' })
  }
  return { ui, calls }
}

async function click(ui: Awaited<ReturnType<typeof mountDesktopBand>>['ui'], key: string) {
  await ui.pointer({ type: 'down', x: 0, y: 0, button: 'left', in: key })
  await ui.pointer({ type: 'up', x: 0, y: 0, button: 'left', in: key })
}

test('the band stays out of sessions that are not the coordinator', async ($, on) => {
  const { ui } = await mountDesktopBand($, on, 'session-coordinator')

  expect(await ui.find({ key: 'engine-band' })).toBeDefined()
  expect(await ui.find({ key: 'goals' })).toBeUndefined()
})

test('a click on the reason text copies the goal line and shows "copied" in its place', async ($, on) => {
  const { ui, calls } = await mountDesktopBand($, on)

  await click(ui, 'copy:Order export')

  expect(calls.copied).toEqual([GOAL])
  expect(calls.toasts).toEqual([])
  expect(await ui.drawn({ in: 'copy:Order export' })).toMatchObject({ children: ['copied'] })
})
