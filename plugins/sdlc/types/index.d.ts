export type Stage = {
  steps: { name: string; isDone: boolean }[]
  now: string
  note?: string
  isWaiting?: boolean
  url?: string
  action?: { label: string; text: string }
}

declare module 'claude-code' {
  interface PluginState {
    'sdlc': { stage: Shaped<Stage | null> }
  }
}
