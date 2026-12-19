import type { Goal } from '../types'

const PRIORITY = /^-?\d+$/

export function goalsFileName(logName: string): string {
  return logName.replace(/\.md$/, '.goals.tsv')
}

export function replyFileName(logName: string): string {
  return logName.replace(/\.md$/, '.reply.md')
}

// Reads what scripts/goals.sh wrote; that script refuses rows outside the schema, so nothing is checked here.
export function parseGoals(tsv: string): Goal[] {
  const [header, ...rows] = tsv.split('\n').filter(line => line !== '')
  if (header === undefined) return []

  const columns = header.split('\t')
  return rows.flatMap(row => {
    const cells = row.split('\t')
    const cell = (column: string) => cells[columns.indexOf(column)] ?? ''
    const priority = cell('priority')
    if (cell('name') === '') return []
    return [{
      name: cell('name'),
      state: cell('state'),
      note: cell('why') || null,
      link: cell('link') || null,
      agentId: cell('agent') || null,
      priority: PRIORITY.test(priority) ? Number(priority) : 0,
      ...(cell('ref') === '' ? {} : { ref: cell('ref') }),
    }]
  })
}
