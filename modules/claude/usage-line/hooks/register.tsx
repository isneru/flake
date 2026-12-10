import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, ThemeKey } from 'claude-code'

import type { Measure, RateLimit, Tokens } from '../types'

const measure = atom({ plugin: 'usage-line', key: 'measure' } as const, null as Measure | null)
const tokens = atom({ plugin: 'usage-line', key: 'tokens' } as const, { input: 0, output: 0 } as Tokens)

const BAR = 12
const GAP = '    '

export const tone = (percent: number): ThemeKey =>
  percent >= 80 ? 'error' : percent >= 50 ? 'warning' : 'success'

export const filled = (percent: number): number =>
  Math.round((Math.min(Math.max(percent, 0), 100) / 100) * BAR)

export const count = (n: number): string => {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`
  if (n >= 1_000) return `${Math.round(n / 1_000)}k`
  return `${n}`
}

const limit = (m: Measure | null, kind: string): RateLimit | undefined =>
  m?.rateLimits.find(l => l.kind === kind)

async function publish($: EngineInterface, rateLimits: RateLimit[]) {
  const runtime = await $.env.get('XDG_RUNTIME_DIR')
  if (runtime && rateLimits.length > 0) await $.fs.write(`${runtime}/claude-usage.json`, JSON.stringify({ rateLimits })).catch(() => undefined)
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const result = await next(e)
    const { context, rateLimits } = await $.session.usage()
    await update($, measure, () => ({ context: { tokens: context.tokens, window: context.window, percent: context.percent }, rateLimits }))
    await publish($, rateLimits)
    return result
  })

  on('session.measure', async ($, e, next) => {
    await update($, measure, () => ({ context: { tokens: e.context.tokens, window: e.context.window, percent: e.context.percent }, rateLimits: e.rateLimits }))
    await publish($, e.rateLimits)
    return next(e)
  })

  on('turn.complete', async ($, e, next) => {
    const u = e.usage
    if (u) {
      const input = u.input_tokens + u.cache_creation_input_tokens + u.cache_read_input_tokens
      await update($, tokens, t => ({ input: t.input + input, output: t.output + u.output_tokens }))
    }
    return next(e)
  })

  on('session.end', async ($, e, next) => {
    if (e.reason === 'clear') await update($, tokens, () => ({ input: 0, output: 0 }))
    return next(e)
  })

  on('ui.render', { component: 'SessionMode' }, async ($, e) => {
    const m = await read($, measure)
    const t = await read($, tokens)
    const { Text } = $.ui.resolve(e)

    const meter = (label: string, l: RateLimit | undefined) => {
      if (!l) return null
      const n = filled(l.percentUsed)
      return (
        <Text>
          <Text color="subtle">{label} </Text>
          <Text color={tone(l.percentUsed)}>{'━'.repeat(n)}</Text>
          <Text color="inactive">{'━'.repeat(BAR - n)}</Text>
          <Text color={tone(l.percentUsed)}> {Math.round(l.percentUsed)}%</Text>
        </Text>
      )
    }

    const ctx = m?.context.percent ?? 0
    const parts = [
      meter('session', limit(m, 'five_hour')),
      meter('weekly', limit(m, 'seven_day')),
      m ? (
        <Text>
          <Text color="subtle">󰧑 </Text>
          <Text color={tone(ctx)}>{ctx}%</Text>
          <Text color="subtle">
            {' '}
            {count(m.context.tokens ?? 0)}/{count(m.context.window)}
          </Text>
        </Text>
      ) : null,
      <Text>
        <Text color="subtle">󱦲 </Text>
        {count(t.input)}
        <Text color="subtle"> 󱦳 </Text>
        {count(t.output)}
      </Text>,
      e.props.modes.length > 0 ? <Text dimColor>{e.props.modes.join(' & ')}</Text> : null,
    ].filter(p => p !== null)

    return <Text>{parts.flatMap((p, i) => (i === 0 ? [p] : [GAP, p]))}</Text>
  })
}
