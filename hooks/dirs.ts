const DEFAULT_LOGS = '.claude/orchestrator-logs'
const REFS_IN_LOGS = 'refs'
const TRAILING_SLASHES = /\/+$/

export function resolveLogsDir(setting: string, fromEnv: string | undefined, home: string | undefined): string | null {
  const dir = setting || fromEnv || (home === undefined ? '' : `${home}/${DEFAULT_LOGS}`)
  if (dir === '~' || dir.startsWith('~/')) return home === undefined ? null : `${home}${dir.slice(1)}`
  return dir || null
}

export function resolveRefsDir(
  fromEnv: string | undefined,
  logsDir: string | null,
  home: string | undefined,
): string | null {
  const dir = fromEnv || (logsDir === null ? '' : `${logsDir}/${REFS_IN_LOGS}`)
  const isHome = dir === '~' || dir.startsWith('~/')
  if (isHome && home === undefined) return null
  return (isHome ? `${home}${dir.slice(1)}` : dir).replace(TRAILING_SLASHES, '') || null
}

export type Mode = 'relay' | 'shared'

/** The plugin's mode: the setting, else ORCHESTRATOR_MODE; anything but `shared` is `relay`, today's behaviour. */
export function resolveMode(setting: string, fromEnv: string | undefined): Mode {
  const mode = (setting || fromEnv || '').trim().toLowerCase()
  return mode === 'shared' ? 'shared' : 'relay'
}
