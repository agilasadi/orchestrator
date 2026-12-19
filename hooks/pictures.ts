// Claude Code saves each picture of a prompt as <base>/claude-<uid>/<project>/<session>/images/<n>.<ext>, numbered on
// across the session, before the prompt reaches the hooks; <base> is CLAUDE_CODE_TMPDIR, else /tmp.
const DEFAULT_BASE = '/tmp'
const USER_FOLDER = /^claude-\d+$/
const PICTURE = /^(\d+)\.[a-z]+$/
const TRAILING_SLASHES = /\/+$/

export type Picture = { name: string; number: number }

export function tmpBase(fromEnv: string | undefined): string {
  return (fromEnv || DEFAULT_BASE).replace(TRAILING_SLASHES, '') || '/'
}

export function isUserFolder(name: string): boolean {
  return USER_FOLDER.test(name)
}

export function imagesFolder(base: string, userFolder: string, project: string, session: string): string {
  return `${base}/${userFolder}/${project}/${session}/images`
}

/** The saved pictures numbered above `after`, the lowest first. */
export function picturesAfter(names: readonly string[], after: number): Picture[] {
  return names
    .flatMap(name => {
      const number = Number(PICTURE.exec(name)?.[1] ?? Number.NaN)
      return Number.isInteger(number) && number > after ? [{ name, number }] : []
    })
    .sort((a, b) => a.number - b.number)
}

export function highestPicture(names: readonly string[]): number {
  return picturesAfter(names, 0).at(-1)?.number ?? 0
}

/** A USER message's lines for its pictures: one per saved file, then one per picture attached but not found saved. */
export function pictureLines(paths: readonly string[], attached: number, folder: string | null): string[] {
  const where = folder ?? 'no images folder for this session yet'
  const missing = Array.from({ length: Math.max(0, attached - paths.length) },
    () => `Picture: attached, but not saved where the band looks (${where})`)
  return [...paths.map(path => `Picture: ${path}`), ...missing]
}
