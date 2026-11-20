export type RateLimit = { kind: string; percentUsed: number; resetsAt?: string }
export type Context = { tokens?: number; window: number; percent?: number }
export type Measure = { context: Context; rateLimits: RateLimit[] }
export type Tokens = { input: number; output: number }

declare module 'claude-code' {
  interface PluginState {
    'usage-line': { measure: Measure | null; tokens: Tokens }
  }
}
