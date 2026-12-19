// The day session's title in shared mode: the day and the time it picked the day up.
export function dayTitle(now: Date): string {
  const day = now.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' })
  const time = now.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })
  return `Day · ${day} ${time}`
}
