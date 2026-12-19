export function isTypingSlashCommand(text: string, cursor: number): boolean {
  return /(^|\s)\/\S*$/.test(text.slice(0, cursor))
}
