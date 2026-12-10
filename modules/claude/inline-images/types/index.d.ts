export type Ready = number

declare module 'claude-code' {
  interface PluginState {
    'inline-images': { ready: Ready }
  }
}
