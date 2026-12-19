import { expect, test } from 'claude-code/testing'

import { isInFolder, openCommands } from './ref-files'

const QUESTIONS = '/home/zoe/refs/2026-10-26 questions.md'

test('a path is in a folder only below it, not beside it or the folder itself', () => {
  expect(isInFolder(QUESTIONS, '/home/zoe/refs')).toBe(true)
  expect(isInFolder(QUESTIONS, '/home/zoe/refs/')).toBe(true)
  expect(isInFolder('/home/zoe/refs-old/x.md', '/home/zoe/refs')).toBe(false)
  expect(isInFolder('/home/zoe/refs', '/home/zoe/refs')).toBe(false)
})

test('opens in the app running the VS Code extension first, then in the default text editor', () => {
  expect(openCommands(QUESTIONS, 'vscode', 'com.microsoft.VSCode')).toEqual([
    ['open', '-b', 'com.microsoft.VSCode', QUESTIONS],
    ['open', '-t', QUESTIONS],
    ['xdg-open', QUESTIONS],
  ])
  expect(openCommands(QUESTIONS, 'vscode', undefined)[0]).toEqual(['open', '-t', QUESTIONS])
})

test('opens in the default text editor from the terminal and the desktop app, whatever app runs them', () => {
  for (const surface of ['terminal', 'desktop'] as const) {
    expect(openCommands(QUESTIONS, surface, 'com.apple.Terminal')).toEqual([
      ['open', '-t', QUESTIONS],
      ['xdg-open', QUESTIONS],
    ])
  }
})
