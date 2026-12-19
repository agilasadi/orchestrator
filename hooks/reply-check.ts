export const DEFAULT_REPLY_CAP = 400

const FENCED_BLOCK = /^ *(```|~~~)[^\n]*\n[\s\S]*?^ *\1 *$/gm
const INLINE_CODE = /`[^`\n]*`/g
const MARKDOWN_LINK = /\[([^[\]]*)\]\([^()\s]*\)/g
const BARE_URL = /\bhttps?:\/\/\S+/g
const QUOTED_LINE = /^ *>.*$/gm
const TABLE_RULE = /^[\s|:-]+$/gm
const LINE_MARKER = /^ *(#+|[-*]|\d+\.) +/gm
const PATH = /^(~|\.{1,2})?\/\S*$|\/.*\.|\..*\//
const NEEDS_YOU = /^\W*needs you\b/i
const NEXT = /^\W*next:/i
const RUNNING = /^\W*running:/i
const BULLET = /^ *[-*] /
const ABOVE = /\babove\b/i
const DRAFT = /\b(draft|message|reply|post|paste|text|comment)\b/i
const MIN_RUN_LINES = 3
const THREAD_HEADING = /^### (.+)$/
const LAST_REPLY_PREFIX = 'Last reply: '
const OVER_CAP = /prose characters$/
const DRAFT_LEFT_ABOVE = 'draft left "above"'

const withCommas = (count: number) => String(count).replace(/\B(?=(\d{3})+(?!\d))/g, ',')

// The scripted lines are goals.sh output, pasted whole: the Needs you line, its bullets, Running and Next. What each
// thread answers is quoted, so the cap leaves it out with every quoted line.
function withoutClosingLines(text: string): string {
  const lines = text.split('\n')
  const needsYou = lines.findLastIndex(line => NEEDS_YOU.test(line))
  const running = lines.findLastIndex(line => RUNNING.test(line))
  const next = lines.findLastIndex(line => NEXT.test(line))
  let listEnd = needsYou
  while (needsYou !== -1 && BULLET.test(lines[listEnd + 1] ?? '')) listEnd += 1
  const isListed = (index: number) => needsYou !== -1 && index >= needsYou && index <= listEnd
  return lines
    .filter((_, index) => index !== next && index !== running && !isListed(index))
    .join('\n')
}

const asPasted = (text: string) => text.split('\n').map(line => line.trimEnd()).join('\n').trim()

export const isPastedWhole = (answer: string, printed: string): boolean => asPasted(answer) === asPasted(printed)

export function proseLength(answer: string): number {
  const prose = withoutClosingLines(answer.replace(FENCED_BLOCK, ''))
    .replace(QUOTED_LINE, '')
    .replace(INLINE_CODE, '')
    .replace(MARKDOWN_LINK, '$1')
    .replace(BARE_URL, '')
    .replace(TABLE_RULE, '')
    .replace(LINE_MARKER, '')
    .replaceAll('**', '')
    .replaceAll('|', ' ')
    .split(/\s+/)
    .filter(word => word !== '' && !PATH.test(word))
    .join(' ')
  return [...prose].length
}

type Thread = { name: string | null; text: string }

// goals.sh heads each thread `### <name>`; text before the first heading, such as a status table, has no name.
function threadsOf(answer: string): Thread[] {
  let thread: Thread = { name: null, text: '' }
  const threads = [thread]
  for (const line of withoutClosingLines(answer.replace(FENCED_BLOCK, '')).split('\n')) {
    const heading = THREAD_HEADING.exec(line.trim())
    if (heading === null) {
      thread.text += `${line}\n`
    } else {
      thread = { name: heading[1] ?? '', text: '' }
      threads.push(thread)
    }
  }
  return threads
}

export function replyWarnings(answer: string, cap = DEFAULT_REPLY_CAP, printed: string | null = null): string[] {
  if (answer.trim() === '') return []
  const warnings: string[] = []
  for (const thread of threadsOf(answer)) {
    const length = proseLength(thread.text)
    const name = thread.name === null ? '' : `${thread.name}: `
    if (cap > 0 && length > cap) warnings.push(`${name}${withCommas(length)} of ${withCommas(cap)} prose characters`)
  }

  const lines = answer.replace(FENCED_BLOCK, '').split('\n').map(line => line.trim()).filter(line => line !== '')
  const hasNeedsYou = lines.some(line => NEEDS_YOU.test(line))
  const hasNext = lines.some(line => NEXT.test(line))
  if (hasNeedsYou || hasNext || lines.length >= MIN_RUN_LINES) {
    if (!hasNeedsYou) warnings.push('no Needs you line')
    if (!hasNext) warnings.push('no Next line')
  }
  const prose = lines.filter(line => !line.startsWith('>'))
  if (prose.some(line => ABOVE.test(line) && DRAFT.test(line))) warnings.push(DRAFT_LEFT_ABOVE)
  if (printed !== null && !isPastedWhole(answer, printed)) warnings.push('not pasted whole from goals.sh reply')
  return warnings
}

export const lastReplyLine = (warnings: readonly string[]): string => `${LAST_REPLY_PREFIX}${warnings.join(' · ')}`

function avoidance(warning: string): string {
  if (OVER_CAP.test(warning)) return 'fewer, shorter --say lines, under the reply cap'
  if (warning === DRAFT_LEFT_ABOVE) return "the draft in the reply, whole, and in its goal's file"
  return 'the reply pasted whole from goals.sh reply'
}

export function bandTurnArgs(warnings: readonly string[]): string[] {
  const first = warnings[0] ?? ''
  const more = warnings.length > 1 ? ` (+${warnings.length - 1} more)` : ''
  return [
    '--trigger', 'band',
    '--title', `Reply flagged: ${first}${more}`,
    '--quote', lastReplyLine(warnings),
    '--cost', 'the next reply repairs the flagged one',
    '--avoid', avoidance(first),
  ]
}
