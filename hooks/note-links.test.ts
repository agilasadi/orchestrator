import { expect, test } from 'claude-code/testing'

import { fitNote, fitWhole, hasLinks, noteParts, noteText } from './note-links'

const PR_445 = 'https://github.com/acme/orders-service/pull/445'
const PR_286 = 'https://github.com/acme/list-service/pull/286'

test('splits a reason with two links into text and links', () => {
  expect(noteParts(`review [#445](${PR_445}), [#286](${PR_286})`)).toEqual([
    { text: 'review ', href: null },
    { text: '#445', href: PR_445 },
    { text: ', ', href: null },
    { text: '#286', href: PR_286 },
  ])
  expect(hasLinks(`review [#445](${PR_445})`)).toBe(true)
})

test('keeps a reason without links as one piece of text', () => {
  expect(noteParts('re-test on UAT')).toEqual([{ text: 're-test on UAT', href: null }])
  expect(hasLinks('re-test on UAT')).toBe(false)
  expect(hasLinks(null)).toBe(false)
})

test('keeps a malformed or non-https link as the text it was written as', () => {
  for (const note of [
    `review [#445](${PR_445}`,
    'review [#445]',
    'review [](https://example.com/pull/1)',
    'review [#445](http://example.com/pull/445)',
    'review [#445](https://example.com/a b)',
  ]) {
    expect(noteParts(note)).toEqual([{ text: note, href: null }])
  }
})

const COMPARE = 'https://github.com/acme/frontend/compare/main...feature/x?expand=1'
const RELEASE_2 = `open [fulfillment](${PR_445}), [frontend](${COMPARE}) PRs`

test('keeps a reason that fits as it is', () => {
  expect(fitNote(RELEASE_2, 30)).toEqual(noteParts(RELEASE_2))
  expect(fitNote(RELEASE_2, 'open fulfillment, frontend PRs'.length)).toEqual(noteParts(RELEASE_2))
})

test('cuts a reason past its width to that many cells, an ellipsis last, counting only link texts', () => {
  expect(fitNote(RELEASE_2, 27)).toEqual([
    { text: 'open ', href: null },
    { text: 'fulfillment', href: PR_445 },
    { text: ', ', href: null },
    { text: 'frontend', href: COMPARE },
    { text: '…', href: null },
  ])
  expect(fitNote('approve the CSV columns', 12)).toEqual([{ text: 'approve the…', href: null }])
})

test('never cuts inside a link: one that does not fit whole is left out', () => {
  expect(fitNote(RELEASE_2, 24)).toEqual([
    { text: 'open ', href: null },
    { text: 'fulfillment', href: PR_445 },
    { text: ',…', href: null },
  ])
  expect(fitNote(RELEASE_2, 12)).toEqual([{ text: 'open…', href: null }])
  expect(fitNote(`[fulfillment](${PR_445}) first`, 8)).toEqual([{ text: '…', href: null }])
})

test('leaves an ellipsis alone at width 1, and nothing at width 0', () => {
  expect(fitNote('approve the CSV columns', 1)).toEqual([{ text: '…', href: null }])
  expect(fitNote('approve the CSV columns', 0)).toEqual([])
})

test('reads a reason as shown, each link as its text', () => {
  expect(noteText(RELEASE_2)).toBe('open fulfillment, frontend PRs')
})

test('keeps the leading pieces that fit whole, and none after the first that does not', () => {
  expect(fitWhole(['Release 2', '1 need you'], 22)).toBe('Release 2 · 1 need you')
  expect(fitWhole(['Release 2', '1 need you'], 21)).toBe('Release 2')
  expect(fitWhole(['Reconciliation dashboard', '1 need you'], 15)).toBe('')
  expect(fitWhole(['Release 2', '1 need you'], Infinity)).toBe('Release 2 · 1 need you')
})
