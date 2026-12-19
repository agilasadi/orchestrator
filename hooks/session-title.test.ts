import { expect, test } from 'claude-code/testing'

import { dayTitle } from './session-title'

test('names the day session by weekday, date and the time it picked the day up', () => {
  expect(dayTitle(new Date(2026, 10, 13, 9, 5))).toBe('Day · Fri 13 Nov 09:05')
})
