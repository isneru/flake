import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Ready } from '../types'

const ready = atom({ plugin: 'inline-images', key: 'ready' } as const, 0)

const EXT = 'png|jpe?g|gif|webp|bmp|svg|avif|tiff?|ico'
const IMAGE = new RegExp(`\\.(?:${EXT})$`, 'i')
const REMOTE = /^[a-z][\w+.-]*:\/\//i
const END = '(?![\\w/]|\\.\\w)'
const MENTION = new RegExp(
  `(?<![\\w/.:~-])(?:~|\\.{1,2})?/?(?:[\\w@%+=,.-]+/)*[\\w@%+=,-][\\w@%+=,.-]*\\.(?:${EXT})${END}`,
  'gi',
)
const LINK = /\]\(\s*(?:<([^>\n]+)>|([^)\s]+))/g
const CODE = /`([^`\n]+)`/g
const MAX_PER_MESSAGE = 6
const MAX_BYTES = 64 * 1024 * 1024

export function imagesIn(text: string): string[] {
  const body = text.replace(/file:\/\//g, '')
  const found: { at: number; end: number; raw: string }[] = []
  for (const m of body.matchAll(LINK)) found.push({ at: m.index ?? 0, end: (m.index ?? 0) + m[0].length, raw: (m[1] ?? m[2] ?? '').trim() })
  for (const m of body.matchAll(CODE)) found.push({ at: m.index ?? 0, end: (m.index ?? 0) + m[0].length, raw: (m[1] ?? '').trim() })
  const spans = found.filter(f => IMAGE.test(f.raw))
  for (const m of body.matchAll(MENTION)) {
    const at = m.index ?? 0
    if (!spans.some(s => at >= s.at && at < s.end)) found.push({ at, end: at + m[0].length, raw: m[0] })
  }
  const seen = new Set<string>()
  return found
    .filter(f => IMAGE.test(f.raw) && !REMOTE.test(f.raw))
    .sort((a, b) => a.at - b.at)
    .map(f => f.raw)
    .filter(raw => !seen.has(raw) && seen.add(raw))
}

function hashKey(s: string) {
  let a = 0x811c9dc5
  let b = 0x01000193
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i)
    a = Math.imul(a ^ c, 0x01000193)
    b = Math.imul(b ^ c, 0x5bd1e995)
  }
  return (a >>> 0).toString(16).padStart(8, '0') + (b >>> 0).toString(16).padStart(8, '0')
}

type Source = { src: string; key: string; label: string }

const pending = new Set<string>()
const failed = new Set<string>()
let paths: { dir: string; home: string } | undefined

async function base($: EngineInterface) {
  if (!paths) {
    const runtime = await $.env.get('XDG_RUNTIME_DIR')
    paths = { dir: `${runtime || '/tmp'}/claude-inline-images`, home: (await $.env.get('HOME')) ?? '' }
  }
  return paths
}

async function locate($: EngineInterface, raw: string, cwd: string): Promise<Source | undefined> {
  const label = raw.split('/').pop() || raw
  const { home } = await base($)
  const path = raw.startsWith('~/') ? home + raw.slice(1) : raw.startsWith('/') ? raw : `${cwd}/${raw}`
  const stat = await $.fs.stat(path).catch(() => undefined)
  if (!stat || stat.kind !== 'file' || stat.size === 0 || stat.size > MAX_BYTES) return undefined
  return { src: path, key: hashKey(`file\0${path}\0${stat.mtimeMs}\0${stat.size}`), label }
}

function convert($: EngineInterface, { src, key }: Source) {
  if (pending.has(key) || failed.has(key)) return
  pending.add(key)
  $.clock.after(0, async () => {
    try {
      const { dir } = await base($)
      await $.fs.write(`${dir}/.keep`, '')
      const run = await $.process.run(
        ['system-manager', 'image-preview', src, `${dir}/${key}.png`, '1600'],
        { timeoutMs: 30_000 },
      )
      const [w = 0, h = 0] = run.stdout.trim().split(/\s+/).map(Number)
      if (run.exitCode === 0 && w > 0 && h > 0) await $.fs.write(`${dir}/${key}.json`, JSON.stringify({ w, h }))
      else failed.add(key)
    } catch {
      failed.add(key)
    } finally {
      pending.delete(key)
      await update($, ready, (n: Ready) => n + 1)
    }
  })
}

type Fit = { cellW: number; cellH: number; maxRows: number }

type Picture = { raw: string; file: string; columns: number; rows: number; label: string }

async function picture($: EngineInterface, raw: string, room: number, fit: Fit): Promise<Picture | undefined> {
  const source = await locate($, raw, await $.session.cwd())
  if (!source) return undefined
  const { dir } = await base($)
  const meta = `${dir}/${source.key}.json`
  const size = await $.fs.read(meta)
    .then(text => JSON.parse(text) as { w?: unknown; h?: unknown })
    .catch(() => undefined)
  const w = Number(size?.w)
  const h = Number(size?.h)
  if (!(w > 0 && h > 0)) {
    convert($, source)
    return undefined
  }
  const cols = w / fit.cellW
  const tall = h / fit.cellH
  const scale = Math.min(1, room / cols, fit.maxRows / tall, 255 / cols)
  return {
    raw,
    file: `${dir}/${source.key}.png`,
    columns: Math.max(1, Math.round(cols * scale)),
    rows: Math.max(1, Math.round(tall * scale)),
    label: source.label,
  }
}

export const register: Register = (on, options) => {
  const fit: Fit = {
    cellW: Number(options.cellWidthPx) || 10,
    cellH: Number(options.cellHeightPx) || 21,
    maxRows: Math.min(255, Number(options.maxRows) || 20),
  }

  on('ui.render', { component: 'AssistantMessage' }, async ($, e, next) => {
    const drawn = await next(e)
    if (e.surface !== 'terminal' || e.props.isSummary) return drawn
    const found = imagesIn(e.props.text).slice(0, MAX_PER_MESSAGE)
    if (!found.length) return drawn
    await read($, ready)
    const room = Math.max(10, (e.viewport?.columns ?? 80) - 4)
    const pictures = (await Promise.all(found.map(raw => picture($, raw, room, fit)))).filter(p => p !== undefined)
    if (!pictures.length) return drawn
    const { Box, Image, Text } = $.ui.resolve(e)
    return (
      <Box flexDirection="column">
        {drawn}
        <Box flexDirection="column" paddingLeft={2} marginTop={1} gap={1}>
          {pictures.map(p => (
            <Box flexDirection="column">
              <Image source={{ file: p.file, format: 'png' }} columns={p.columns} rows={p.rows} alt={p.raw} />
              <Text dimColor>{p.label}</Text>
            </Box>
          ))}
        </Box>
      </Box>
    )
  })

  on('ui.render', { component: 'ToolGroup' }, async ($, e, next) => {
    const line = await next(e)
    if (e.surface !== 'terminal' || e.props.isExpanded) return line
    const files = e.props.calls
      .filter(c => c.tool === 'Read' && !c.isRunning && !c.isErrored && !c.isInterrupted)
      .map(c => (c.input as { file_path?: unknown } | undefined)?.file_path)
      .filter((f): f is string => typeof f === 'string' && IMAGE.test(f))
      .filter((f, k, all) => all.indexOf(f) === k)
      .slice(0, MAX_PER_MESSAGE)
    if (!files.length) return line
    await read($, ready)
    const room = Math.max(10, (e.viewport?.columns ?? 80) - 6)
    const pictures = (await Promise.all(files.map(f => picture($, f, room, fit)))).filter(p => p !== undefined)
    if (!pictures.length) return line
    const { Box, Image } = $.ui.resolve(e)
    return (
      <Box flexDirection="column">
        {line}
        <Box flexDirection="column" paddingLeft={5} gap={1}>
          {pictures.map(p => <Image source={{ file: p.file, format: 'png' }} columns={p.columns} rows={p.rows} alt={p.raw} />)}
        </Box>
      </Box>
    )
  })

  on('ui.render', { component: 'ToolUse' }, async ($, e, next) => {
    const row = await next(e)
    const { tool, input, isRunning, isErrored, isInterrupted } = e.props
    const file = tool === 'Read' ? (input as { file_path?: unknown } | undefined)?.file_path : undefined
    if (e.surface !== 'terminal' || typeof file !== 'string' || !IMAGE.test(file)) return row
    if (isRunning || isErrored || isInterrupted) return row
    await read($, ready)
    const p = await picture($, file, Math.max(10, (e.viewport?.columns ?? 80) - 6), fit)
    if (!p) return row
    const { Box, Image } = $.ui.resolve(e)
    return (
      <Box flexDirection="column">
        {row}
        <Box paddingLeft={5}>
          <Image source={{ file: p.file, format: 'png' }} columns={p.columns} rows={p.rows} alt={p.raw} />
        </Box>
      </Box>
    )
  })
}
