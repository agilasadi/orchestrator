export type Goal = {
  name: string
  state: string
  note: string | null
  link: string | null
  agentId: string | null
  priority: number
  ref?: string
}

/** A lane's questions held while the relaying session works directly, asked when it relays again. */
export type HeldAsk = {
  lane: string
  questions: {
    question: string
    header?: string
    options?: readonly { label: string; description?: string }[]
    multiSelect?: boolean
  }[]
}

/** The relaying session at direct work (/coordinator:sloppy): since when, and what its lanes left waiting. */
export type Sloppy = {
  since: string
  replies: number
  asks: HeldAsk[]
  isToldRules: boolean
  isEnding: boolean
}

declare module 'claude-code' {
  interface PluginState {
    'coordinator': {
      goals: Goal[]
      agentIds: string[]
      finishedIds: string[]
      liveLanes: string[]
      isFolded: boolean
      showsAll: boolean
      isCoordinator: boolean
      isTypingCommand: boolean
      clientFault: string | null
      copied: string | null
      replyCheck: string[]
      viewDenied: string[]
      viewNotice: string | null
      openFailed: string | null
      liveSessions: string[]
      hasJoined: boolean
      isOff: boolean
      stalls: string[]
      sloppy: Sloppy | null
    }
  }
}
