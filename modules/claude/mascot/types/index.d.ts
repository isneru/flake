export type Instance = string

declare module 'claude-code' {
  interface PluginState {
    mascot: { instance: Instance }
  }
}
