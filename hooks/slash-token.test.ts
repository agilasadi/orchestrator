import { expect, test } from 'claude-code/testing'

import { isTypingSlashCommand } from './slash-token'

test('a slash word at the cursor is a command being picked', () => {
  expect(isTypingSlashCommand('/', 1)).toBe(true)
  expect(isTypingSlashCommand('/coord', 6)).toBe(true)
  expect(isTypingSlashCommand('the bar is hiding skills /', 26)).toBe(true)
})

test('anything else is ordinary text', () => {
  expect(isTypingSlashCommand('', 0)).toBe(false)
  expect(isTypingSlashCommand('/coordinator then more', 22)).toBe(false)
  expect(isTypingSlashCommand('see src/hooks', 13)).toBe(false)
  expect(isTypingSlashCommand('/coord', 0)).toBe(false)
})
