import { expect, test } from 'claude-code/testing'

import { bandTurnArgs, proseLength, replyWarnings } from './reply-check'

const CLOSING = 'Needs you: nothing.\nNext: Release 1 — merge it'

test('counts the prose of a reply', () => {
  expect(proseLength('Release 1 is merged.')).toBe(20)
})

test('leaves out fenced commands, inline code, link targets, bare links, paths and quoted lines', () => {
  const reply = [
    'Pushed [the PR](https://github.com/acme/orders/pull/41).',
    '```bash',
    'git -C ~/work/orders push -u origin feature/x',
    '```',
    'Run `php artisan db:seed --force` in ~/work/orders/.wt-abc after https://example.com/runbook.',
    '> Hi Dave, could you run the seeder from #41? Thanks.',
  ].join('\n')

  expect(proseLength(reply)).toBe(proseLength('Pushed the PR. Run in after'))
})

test('leaves out table rules, pipes, bullet and heading markers and bold marks', () => {
  expect(proseLength('## Done\n| Task | State |\n|---|---|\n| Export | **pushed** |\n- one\n1. two')).toBe(
    proseLength('Done Task State Export pushed one two'),
  )
})

test('leaves out the quoted line goals.sh prints first: the words the reply answers', () => {
  const answered = '> **You, 15:36:** what does the topic have to do with what you are saying under it?'
  expect(proseLength(`${answered}\n\nRelease 1 is merged.\n\n${CLOSING}`)).toBe(20)
  expect(proseLength(`> **Release 1:** an agent's result\n\nRelease 1 is merged.\n\n${CLOSING}`)).toBe(20)
})

test('leaves out the closing lines goals.sh prints: Needs you, its bullets and Next', () => {
  const closing = [
    '**Needs you:**',
    '- Release 2: open [fulfillment](https://example.com/compare/a), [frontend](https://example.com/b) PRs',
    '- Test leads: merge [#4991](https://example.com/pull/4991), Dave approved',
    'Next: Release 2 — open [fulfillment](https://example.com/compare/a), [frontend](https://example.com/b) PRs',
  ].join('\n')

  expect(proseLength(`Release 1 is merged.\n\n${closing}`)).toBe(proseLength('Release 1 is merged.'))
  expect(proseLength(`Release 1 is merged.\n${CLOSING}`)).toBe(proseLength('Release 1 is merged.'))
})

test('counts no quoted line, however long, and flags nothing in one', () => {
  const unread = [
    '> #### Unread 14:10',
    '> **You, 14:02:** is Release 1 merged?',
    '>',
    `> ${'Dave approved both PRs and UAT is free again. '.repeat(10).trim()}`,
    '> Test leads: post the Victor reply above.',
    '',
    '> #### Unread 13:55',
    '> Written for: Dave (seeder).',
    '> > Hi Dave, could you run the seeder on UAT?',
  ].join('\n')
  const reply = `> **You, 14:20:** and now?\n\nRelease 1 is merged.\n\n${unread}\n\n${CLOSING}`

  expect(proseLength(reply)).toBe(proseLength('Release 1 is merged.'))
  expect(replyWarnings(reply, 400, `${reply}\n`)).toEqual([])
  expect(replyWarnings(reply.replace('is merged.', 'is merged, see above for the reply.'))).toEqual([
    'draft left "above"',
  ])
})

test('counts a bullet list that is not under the Needs you line', () => {
  expect(proseLength(`- Order export is merged\n${CLOSING}`)).toBe(proseLength('Order export is merged'))
})

test('flags a reply past the cap with its length and the cap', () => {
  expect(replyWarnings(`${'word '.repeat(300)}\n${CLOSING}`)).toEqual(['1,499 of 400 prose characters'])
})

const LEADS = 'The count fix takes the list call from 336 to 33 ms, the rest is outside MySQL. '
const thread = (name: string, text: string) => `### ${name}\n\n> **You, 14:02:** and?\n\n${text}`

test('caps each thread on its own, naming the one past the cap', () => {
  const long = LEADS.repeat(6).trim()
  const reply = `${thread('Release 1', 'Release 1 is merged.')}\n\n${thread('Leads speed', long)}\n\n${CLOSING}`

  expect(replyWarnings(reply)).toEqual([`Leads speed: ${proseLength(long)} of 400 prose characters`])
})

test('takes threads each under the cap, though together they pass it, and counts no heading', () => {
  const half = LEADS.repeat(3).trim()

  expect(replyWarnings(`${thread('Leads speed', 'x'.repeat(400))}\n\n${CLOSING}`)).toEqual([])
  expect(replyWarnings(`${thread('Leads speed', half)}\n\n${thread('Release 1', half)}\n\n${CLOSING}`)).toEqual([])
})

test('reads no thread heading inside a fenced block', () => {
  const half = LEADS.repeat(3).trim()
  const reply = thread('Leads speed', `${half}\n\n\`\`\`text\n### Release 1\n\`\`\`\n\n${half}`)

  const length = proseLength(`${half} ${half}`)

  expect(replyWarnings(`${reply}\n\n${CLOSING}`)).toEqual([`Leads speed: ${length} of 400 prose characters`])
})

test('takes the cap it is given, and none at 0', () => {
  expect(replyWarnings(`Release 1 is merged.\n${CLOSING}`, 10)).toEqual(['20 of 10 prose characters'])
  expect(replyWarnings(`${'word '.repeat(300)}\n${CLOSING}`, 0)).toEqual([])
})

test('flags a run-ending reply without its Needs you or Next line', () => {
  expect(replyWarnings('Release 1 is merged.\nNext: Release 2 — open the PRs')).toEqual(['no Needs you line'])
  expect(replyWarnings('Release 1 is merged.\n**Needs you**\n- Release 2: open the PRs')).toEqual(['no Next line'])
  expect(replyWarnings('Release 1 is merged.\nRelease 2 is built.\nTest leads waits on Erin.')).toEqual([
    'no Needs you line',
    'no Next line',
  ])
})

test('takes a one- or two-line reply without closing lines for a milestone', () => {
  expect(replyWarnings('Started: Order export')).toEqual([])
  expect(replyWarnings('Order export is merged.\nIts seeder runs tonight.')).toEqual([])
})

test('reads the closing lines in bold, as bullets and under a heading', () => {
  expect(replyWarnings('Done.\n**Needs you**: nothing.\n**Next:** Release 1 — merge it')).toEqual([])
  expect(replyWarnings('Done.\n- Needs you: nothing.\n- Next: Release 1 — merge it')).toEqual([])
})

test('flags a draft left "above" instead of printed in the reply', () => {
  expect(replyWarnings(`Test leads: post the Victor reply above — ticket\n${CLOSING}`)).toEqual([
    'draft left "above"',
  ])
  expect(replyWarnings(`The table above has every row.\n${CLOSING}`)).toEqual([])
})

test('takes a draft printed in the reply, quoted under Written for', () => {
  expect(replyWarnings(`Written for: Dave (seeder).\n> As in my message above, run it.\n${CLOSING}`)).toEqual([])
  expect(replyWarnings(`Pushed.\n> Hi Dave, could you run the seeder?\n${CLOSING}`)).toEqual([])
})

test('reads no closing line inside a fenced block', () => {
  expect(replyWarnings('Pushed.\n```text\nNeeds you: nothing.\n```\nNext: Release 1 — merge it')).toEqual([
    'no Needs you line',
  ])
})

test('leaves out the Running line goals.sh prints', () => {
  const block = [
    '**Needs you:**',
    '- Release 2: merge [#41](https://example.com/41)',
    '',
    'Running: Proxy mode · Docs site',
    '',
    'Next: Release 2 — merge [#41](https://example.com/41)',
  ].join('\n')

  expect(proseLength(`Release 1 is merged.\n\n${block}`)).toBe(proseLength('Release 1 is merged.'))
})

test('takes the reply goals.sh printed, pasted whole, whatever trails it', () => {
  const printed = `Release 1 is merged.\n\n${CLOSING}\n`

  expect(replyWarnings(`Release 1 is merged.\n\n${CLOSING}`, 400, printed)).toEqual([])
  expect(replyWarnings(`Release 1 is merged.  \n\n${CLOSING}\n\n`, 400, printed)).toEqual([])
})

test('flags a reply that is not what goals.sh reply printed', () => {
  const printed = `Release 1 is merged.\n\n${CLOSING}\n`

  expect(replyWarnings(`Release 1 is merged and live.\n\n${CLOSING}`, 400, printed)).toEqual([
    'not pasted whole from goals.sh reply',
  ])
  expect(replyWarnings(`Release 1 is merged.\n\nNeeds you: nothing.\nNext: Release 1 — merge`, 400, printed)).toEqual([
    'not pasted whole from goals.sh reply',
  ])
})

test('compares nothing when goals.sh printed no reply', () => {
  expect(replyWarnings(`Release 1 is merged and live.\n\n${CLOSING}`, 400, null)).toEqual([])
})

test('titles a band entry by the first thing the reply broke, and counts the rest', () => {
  const args = bandTurnArgs(['no Needs you line', 'draft left "above"'])

  expect(args.slice(0, 6)).toEqual([
    '--trigger', 'band',
    '--title', 'Reply flagged: no Needs you line (+1 more)',
    '--quote', 'Last reply: no Needs you line · draft left "above"',
  ])
})

const AVOIDABLE_BY = [
  ['612 of 400 prose characters', 'fewer, shorter --say lines, under the reply cap'],
  ['draft left "above"', "the draft in the reply, whole, and in its goal's file"],
  ['no Next line', 'the reply pasted whole from goals.sh reply'],
  ['not pasted whole from goals.sh reply', 'the reply pasted whole from goals.sh reply'],
] as const

for (const [warning, avoid] of AVOIDABLE_BY) {
  test(`a band entry for ${warning} is avoidable by ${avoid}`, () => {
    expect(bandTurnArgs([warning]).at(-1)).toBe(avoid)
  })
}
