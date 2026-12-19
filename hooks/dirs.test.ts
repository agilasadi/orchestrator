import { expect, test } from 'claude-code/testing'

import { resolveLogsDir, resolveMode, resolveRefsDir } from './dirs'

const HOME = '/home/zoe'

test('the plugin setting wins over ORCHESTRATOR_LOGS', () => {
  expect(resolveLogsDir('/work/logs', '/env/logs', HOME)).toBe('/work/logs')
})

test('an empty setting falls back to ORCHESTRATOR_LOGS, then to the default under HOME', () => {
  expect(resolveLogsDir('', '/env/logs', HOME)).toBe('/env/logs')
  expect(resolveLogsDir('', '', HOME)).toBe('/home/zoe/.claude/orchestrator-logs')
  expect(resolveLogsDir('', undefined, HOME)).toBe('/home/zoe/.claude/orchestrator-logs')
})

test('a leading ~ is the home folder', () => {
  expect(resolveLogsDir('~/notes/logs', undefined, HOME)).toBe('/home/zoe/notes/logs')
  expect(resolveLogsDir('', '~', HOME)).toBe('/home/zoe')
})

test('without HOME only an absolute folder resolves', () => {
  expect(resolveLogsDir('', '/env/logs', undefined)).toBe('/env/logs')
  expect(resolveLogsDir('~/logs', undefined, undefined)).toBeNull()
  expect(resolveLogsDir('', undefined, undefined)).toBeNull()
})

test('the references folder is ORCHESTRATOR_REFS, else refs under the logs folder, with no trailing /', () => {
  expect(resolveRefsDir('/work/refs/', '/work/logs', HOME)).toBe('/work/refs')
  expect(resolveRefsDir('~/docs/refs', '/work/logs', HOME)).toBe('/home/zoe/docs/refs')
  expect(resolveRefsDir('', '/work/logs', HOME)).toBe('/work/logs/refs')
  expect(resolveRefsDir(undefined, null, HOME)).toBeNull()
  expect(resolveRefsDir('~/refs', '/work/logs', undefined)).toBeNull()
})

test('the mode is the setting, else ORCHESTRATOR_MODE, and anything but shared is relay', () => {
  expect(resolveMode('shared', 'relay')).toBe('shared')
  expect(resolveMode('', 'Shared')).toBe('shared')
  expect(resolveMode('relay', 'shared')).toBe('relay')
  expect(resolveMode('', undefined)).toBe('relay')
  expect(resolveMode('lanes', undefined)).toBe('relay')
})
