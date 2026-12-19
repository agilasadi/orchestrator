import type { RenderSurface } from 'claude-code'

export function isInFolder(path: string, folder: string): boolean {
  return path.startsWith(`${folder.replace(/\/+$/, '')}/`)
}

// Only in VS Code is the app running Claude Code an editor; the terminal's or the desktop app's is not.
// `open -t` opens the file as text, where a bare `open` would run a .command file or launch an app.
export function openCommands(path: string, surface: RenderSurface, hostApp: string | undefined): string[][] {
  const inHost = surface === 'vscode' && hostApp ? [['open', '-b', hostApp, path]] : []
  return [...inHost, ['open', '-t', path], ['xdg-open', path]]
}
