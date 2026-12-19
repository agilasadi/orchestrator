export type NotePart = { text: string; href: string | null }

const MARKDOWN_LINK = /\[([^[\]]+)\]\((https:\/\/[^\s()]+)\)/g

export function noteParts(note: string): NotePart[] {
  const parts: NotePart[] = []
  let end = 0
  for (const match of note.matchAll(MARKDOWN_LINK)) {
    if (match.index > end) parts.push({ text: note.slice(end, match.index), href: null })
    parts.push({ text: match[1] ?? '', href: match[2] ?? null })
    end = match.index + match[0].length
  }
  if (end < note.length) parts.push({ text: note.slice(end), href: null })
  return parts
}

export function hasLinks(note: string | null): boolean {
  return note !== null && noteParts(note).some(part => part.href !== null)
}

export function noteText(note: string): string {
  return noteParts(note).map(part => part.text).join('')
}

const ELLIPSIS = '…'
const PIECE_SEPARATOR = ' · '

const cellsOf = (text: string) => [...text].length

export function fitWhole(pieces: readonly string[], width: number): string {
  let fitted = ''
  for (const piece of pieces) {
    const next = fitted === '' ? piece : `${fitted}${PIECE_SEPARATOR}${piece}`
    if (cellsOf(next) > width) break
    fitted = next
  }
  return fitted
}

export function fitNote(note: string, width: number): NotePart[] {
  const parts = noteParts(note)
  if (parts.reduce((sum, part) => sum + cellsOf(part.text), 0) <= width) return parts
  if (width < 1) return []

  const fitted: NotePart[] = []
  let room = width - cellsOf(ELLIPSIS)
  for (const part of parts) {
    const cells = cellsOf(part.text)
    if (cells > room) {
      if (part.href === null) fitted.push({ text: [...part.text].slice(0, room).join(''), href: null })
      break
    }
    fitted.push(part)
    room -= cells
  }
  const last = fitted.at(-1)
  return last?.href === null
    ? [...fitted.slice(0, -1), { text: `${last.text.trimEnd()}${ELLIPSIS}`, href: null }]
    : [...fitted, { text: ELLIPSIS, href: null }]
}
