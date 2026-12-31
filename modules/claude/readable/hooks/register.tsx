import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Renders } from '../types'
import { latexMath, unicodeMath } from './unicode-math'

const renders = atom({ plugin: 'readable', key: 'renders' } as const, 0)

const C = {
  heading: 'ansi256(24)',
  code: 'ansi256(25)',
  block: 'ansi256(234)',
  link: 'ansi256(17)',
  url: 'ansi256(245)',
  math: 'ansi256(5)',
  rule: 'ansi256(240)',
  quote: 'ansi256(245)',
  bullet: 'ansi256(245)',
  todo: 'ansi256(245)',
  done: 'ansi256(2)',
}

const MEASURE = 90

type Kind = 'math' | 'plantuml' | 'mermaid' | 'typst' | 'sketch'

type Block = (
  | { type: 'heading'; level: number; text: string }
  | { type: 'para'; text: string }
  | { type: 'code'; lang: string; src: string }
  | { type: 'visual'; kind: Kind; src: string }
  | { type: 'quote'; blocks: Block[] }
  | { type: 'list'; ordered: boolean; start: number; items: Block[][]; itemAt: number[] }
  | { type: 'table'; raw: string; align: string[]; header: string[]; rows: string[][] }
  | { type: 'hr' }
) & { at?: number }

type Span = {
  text: string
  bold?: boolean
  italic?: boolean
  strike?: boolean
  code?: boolean
  math?: boolean
  link?: boolean
  url?: boolean
}

const FENCE = /^\s*(`{3,}|~{3,})\s*([\w+#.-]*)/
const HEADING = /^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$/
const HR = /^\s{0,3}([-*_])(\s*\1){2,}\s*$/
const QUOTE = /^\s{0,3}>\s?/
const LIST = /^(\s*)([-*+]|\d{1,9}[.)])\s+(.*)$/
const TASK = /^\[([ xX])\]\s+/
const TABLE_SEP = /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/

const indentOf = (line: string) => line.length - line.trimStart().length

const alpha = (n: number) => {
  if (n < 1) return String(n)
  let out = ''
  for (; n > 0; n = Math.floor((n - 1) / 26)) out = String.fromCharCode(97 + (n - 1) % 26) + out
  return out
}

const roman = (n: number) => {
  if (n < 1) return String(n)
  let out = ''
  for (const [value, digits] of [[1000, 'm'], [900, 'cm'], [500, 'd'], [400, 'cd'], [100, 'c'], [90, 'xc'], [50, 'l'], [40, 'xl'], [10, 'x'], [9, 'ix'], [5, 'v'], [4, 'iv'], [1, 'i']] as const)
    for (; n >= value; n -= value) out += digits
  return out
}

const marker = (ordered: boolean, n: number, depth: number) =>
  ordered ? `${[String, alpha, roman][depth % 3](n)}.` : '-*+'[depth % 3]

const visualKind = (lang: string): Kind | undefined =>
  lang === 'math' ? 'math'
    : lang === 'mermaid' ? 'mermaid'
      : lang === 'typst' ? 'typst'
      : lang === 'sketch' ? 'sketch'
      : ['plantuml', 'puml', 'uml'].includes(lang) ? 'plantuml'
        : undefined

const startsBlock = (line: string) => {
  const t = line.trim()
  return FENCE.test(line) || HEADING.test(line) || HR.test(line) || QUOTE.test(line)
    || LIST.test(line) || t.startsWith('$$') || t.startsWith('\\[') || t.startsWith('@startuml')
}

const startsTable = (lines: string[], i: number) =>
  lines[i].includes('|') && i + 1 < lines.length && TABLE_SEP.test(lines[i + 1]) && lines[i + 1].includes('-')

const splitRow = (line: string) =>
  line.trim().replace(/^\|/, '').replace(/\|$/, '').split(/(?<!\\)\|/).map(c => c.trim())

function wrapSpans(list: Span[], width: number): Span[][] {
  const words: { gap?: Span; pieces: Span[] }[] = [{ pieces: [] }]
  for (const s of list) {
    s.text.split(' ').forEach((part, k) => {
      if (k) words.push({ gap: s, pieces: [] })
      if (part) words[words.length - 1].pieces.push({ ...s, text: part })
    })
  }
  const lines: Span[][] = []
  let line: Span[] = []
  let used = 0
  const flush = () => {
    lines.push(line)
    line = []
    used = 0
  }
  for (const { gap, pieces } of words) {
    const size = pieces.reduce((sum, p) => sum + p.text.length, 0)
    if (!size) continue
    if (line.length && used + 1 + size > width) flush()
    if (line.length) {
      line.push({ ...(gap ?? {}), text: ' ' })
      used++
    }
    for (const p of pieces) {
      let text = p.text
      while (used + text.length > width) {
        const cut = width - used
        if (cut) line.push({ ...p, text: text.slice(0, cut) })
        flush()
        text = text.slice(cut)
      }
      if (text) {
        line.push({ ...p, text })
        used += text.length
      }
    }
  }
  lines.push(line)
  return lines
}

function untilClose(lines: string[], i: number, open: string, close: string) {
  const first = lines[i].trim().slice(open.length)
  if (first.trimEnd().endsWith(close) && first.trim().length >= close.length) {
    return { src: first.trimEnd().slice(0, -close.length), next: i + 1 }
  }
  const body = [first]
  for (let j = i + 1; j < lines.length; j++) {
    const t = lines[j].trimEnd()
    if (t.endsWith(close)) {
      body.push(t.slice(0, -close.length))
      return { src: body.join('\n'), next: j + 1 }
    }
    body.push(lines[j])
  }
  return undefined
}

function parseBlocks(lines: string[]): Block[] {
  const out: Block[] = []
  let i = 0
  let at = 0
  const push = (b: Block) => out.push({ ...b, at })
  while (i < lines.length) {
    const line = lines[i]
    const t = line.trim()
    if (!t) { i++; continue }
    at = i

    const fence = FENCE.exec(line)
    if (fence) {
      const body: string[] = []
      let j = i + 1
      while (j < lines.length && !lines[j].trim().startsWith(fence[1])) body.push(lines[j++])
      const isClosed = j < lines.length
      const lang = fence[2].toLowerCase()
      const kind = visualKind(lang)
      const src = body.join('\n')
      push(kind && isClosed ? { type: 'visual', kind, src } : { type: 'code', lang, src })
      i = j + 1
      continue
    }

    if (t.startsWith('@startuml')) {
      const j = lines.findIndex((l, k) => k > i && l.trim().startsWith('@enduml'))
      if (j !== -1) {
        push({ type: 'visual', kind: 'plantuml', src: lines.slice(i, j + 1).join('\n') })
        i = j + 1
        continue
      }
    }

    const delims = t.startsWith('$$') ? ['$$', '$$'] : t.startsWith('\\[') ? ['\\[', '\\]'] : undefined
    const math = delims && untilClose(lines, i, delims[0], delims[1])
    if (math && math.src.trim()) {
      push({ type: 'visual', kind: 'math', src: math.src.trim() })
      i = math.next
      continue
    }

    const heading = HEADING.exec(line)
    if (heading) {
      push({ type: 'heading', level: heading[1].length, text: heading[2] })
      i++
      continue
    }

    if (HR.test(line)) { push({ type: 'hr' }); i++; continue }

    if (QUOTE.test(line)) {
      const body: string[] = []
      while (i < lines.length && QUOTE.test(lines[i])) body.push(lines[i++].replace(QUOTE, ''))
      push({ type: 'quote', blocks: parseBlocks(body) })
      continue
    }

    if (startsTable(lines, i)) {
      const start = i
      const header = splitRow(line)
      const align = splitRow(lines[i + 1]).map(c =>
        c.startsWith(':') && c.endsWith(':') ? 'center' : c.endsWith(':') ? 'right' : 'left')
      const rows: string[][] = []
      i += 2
      while (i < lines.length && lines[i].includes('|') && lines[i].trim()) rows.push(splitRow(lines[i++]))
      push({ type: 'table', raw: lines.slice(start, i).join('\n'), align, header, rows })
      continue
    }

    const item = LIST.exec(line)
    if (item) {
      const base = indentOf(line)
      const ordered = /\d/.test(item[2])
      const items: string[][] = []
      const itemAt: number[] = []
      let cur: string[] = []
      let contentIndent = 0
      while (i < lines.length) {
        const l = lines[i]
        const m = LIST.exec(l)
        if (m && indentOf(l) === base) {
          cur = [m[3]]
          items.push(cur)
          itemAt.push(i)
          contentIndent = m[1].length + m[2].length + 1
        } else if (!l.trim()) {
          const nextLine = lines[i + 1]
          if (nextLine === undefined || !nextLine.trim() || indentOf(nextLine) < base
            || (indentOf(nextLine) === base && !LIST.test(nextLine))) break
          cur.push('')
        } else if (indentOf(l) > base) {
          cur.push(l.slice(Math.min(contentIndent, indentOf(l))))
        } else if (lines[i - 1]?.trim() && !startsBlock(l) && !startsTable(lines, i)) {
          cur.push(l.trim())
        } else {
          break
        }
        i++
      }
      push({ type: 'list', ordered, start: ordered ? parseInt(item[2], 10) : 1, items: items.map(parseBlocks), itemAt })
      continue
    }

    const body = [t]
    i++
    while (i < lines.length && lines[i].trim() && !startsBlock(lines[i]) && !startsTable(lines, i)) body.push(lines[i++].trim())
    push({ type: 'para', text: body.join(' ') })
  }
  return out
}

const INLINE = new RegExp([
  '(`+)([\\s\\S]*?[^`])\\1(?!`)',
  '\\$(?![\\s$])([^$\\n]*?[^\\s\\\\])\\$(?!\\d)',
  '\\\\\\(([\\s\\S]+?)\\\\\\)',
  '\\*\\*([\\s\\S]+?)\\*\\*|__([\\s\\S]+?)__',
  '~~([\\s\\S]+?)~~',
  '\\*(?!\\s)([\\s\\S]+?)\\*|\\b_(?!\\s)([\\s\\S]+?)_\\b',
  '\\[([^\\]]+)\\]\\(([^)\\s]+)[^)]*\\)',
  '<?(https?://[^\\s>]+[^\\s>.,;:!?)])>?',
].join('|'), 'g')

function parseInline(text: string, style: Omit<Span, 'text'> = {}): Span[] {
  const out: Span[] = []
  let last = 0
  for (const m of text.matchAll(INLINE)) {
    const at = m.index ?? 0
    if (at > last) out.push({ ...style, text: text.slice(last, at) })
    last = at + m[0].length
    if (m[2] !== undefined) out.push({ ...style, code: true, text: m[2].trim() })
    else if (m[3] !== undefined || m[4] !== undefined) out.push({ ...style, math: true, text: unicodeMath((m[3] ?? m[4]).trim()) })
    else if (m[5] !== undefined || m[6] !== undefined) out.push(...parseInline(m[5] ?? m[6], { ...style, bold: true }))
    else if (m[7] !== undefined) out.push(...parseInline(m[7], { ...style, strike: true }))
    else if (m[8] !== undefined || m[9] !== undefined) out.push(...parseInline(m[8] ?? m[9], { ...style, italic: true }))
    else if (m[10] !== undefined) {
      out.push(...parseInline(m[10], { ...style, link: true }))
      if (m[11] !== m[10]) out.push({ text: ` ${m[11]}`, url: true })
    } else out.push({ ...style, link: true, text: m[12] })
  }
  if (last < text.length) out.push({ ...style, text: text.slice(last) })
  return out.map(s => ({ ...s, text: s.code || s.math ? s.text : s.text.replace(/\\([\\`*_{}[\]()#+\-.!|$~])/g, '$1') }))
}

const plain = (text: string) => parseInline(text).map(s => s.text).join('')

const letters = (s: string) => s.replace(/[^\p{L}\p{N}]/gu, '').toLowerCase()

const shown = (b: Block): string => {
  switch (b.type) {
    case 'heading':
    case 'para':
      return plain(b.text)
    case 'code':
      return b.src
    case 'quote':
      return b.blocks.map(shown).join('')
    case 'list':
      return b.items.map((item, k) => listItem(b, item, k)).join('')
    case 'table':
      return [b.header, ...b.rows].map(r => r.map(plain).join('')).join('')
    default:
      return ''
  }
}

const listItem = (b: Extract<Block, { type: 'list' }>, item: Block[], k: number) =>
  (b.ordered ? String(b.start + k) : '')
  + item.map((c, j) => j === 0 && c.type === 'para' ? plain(c.text.replace(TASK, '')) : shown(c)).join('')

type Unit = { sig: string; from: number; to: number; head?: number; cells?: string[]; code?: string }

const fits = (u: Unit, line: string) =>
  u.cells && line.includes('│')
    ? line.split('│').map(letters).every(f => !f || u.cells!.some(c => c.includes(f)))
    : u.sig.includes(letters(line))

const tableUnit = (from: number, row: string[], head?: number): Unit => {
  const cells = row.map(c => letters(plain(c)))
  return { sig: cells.join(''), cells, from, to: from + (head === undefined ? 2 : 1), head }
}

export function sourceOf(text: string, selected: string): string | undefined {
  const lines = text.split('\n')
  const trim = (from: number, to: number) => {
    while (to > from + 1 && !lines[to - 1].trim()) to--
    return to
  }
  const blocks = parseBlocks(lines)
  const units: Unit[] = blocks.flatMap((b, n): Unit[] => {
    const from = b.at ?? 0
    const to = trim(from, blocks[n + 1]?.at ?? lines.length)
    if (b.type === 'table') {
      return [tableUnit(from, b.header), ...b.rows.map((r, k) => tableUnit(from + 2 + k, r, from))]
    }
    if (b.type === 'list') {
      return b.items.map((item, k) => ({
        sig: letters(listItem(b, item, k)),
        from: b.itemAt[k],
        to: trim(b.itemAt[k], b.itemAt[k + 1] ?? to),
      }))
    }
    return [{ sig: letters(shown(b)), from, to, code: b.type === 'code' ? b.src : undefined }]
  })
  const drawn = selected.split('\n').filter(line => letters(line))
  const walk = (start: number) => {
    let k = start
    for (const line of drawn) {
      while (k < units.length && !fits(units[k], line)) k++
      if (k === units.length) return undefined
    }
    return k
  }
  const start = drawn.length ? units.findIndex((u, k) => fits(u, drawn[0]) && walk(k) !== undefined) : -1
  if (start === -1) return undefined
  const first = units[start]
  const last = units[walk(start)!]
  if (first === last && letters(selected).length < first.sig.length) return undefined
  if (first === last && first.code !== undefined) {
    const rows = selected.split('\n')
    if (rows[0].trim() && rows[rows.length - 1].trim()) return first.code
  }
  const head = first.head === undefined ? [] : lines.slice(first.head, first.head + 2)
  return [...head, ...lines.slice(first.from, last.to)].join('\n')
}

const pending = new Set<string>()
const failed = new Map<string, string>()
let cache: { dir: string; version: string } | undefined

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

async function renderCache($: EngineInterface) {
  if (!cache) {
    const runtime = await $.env.get('XDG_RUNTIME_DIR')
    const renderer = await $.process
      .run(['sh', '-c', 'readlink -f "$(command -v system-manager)"'], { timeoutMs: 5_000 })
      .catch(() => undefined)
    cache = { dir: `${runtime || '/tmp'}/claude-readable`, version: renderer?.stdout?.trim() ?? '' }
  }
  return cache
}

function schedule($: EngineInterface, key: string, kind: Kind, src: string, color: string) {
  if (pending.has(key)) return
  pending.add(key)
  $.clock.after(0, async () => {
    try {
      const { dir } = await renderCache($)
      await $.fs.write(`${dir}/${key}.src`, src)
      const run = await $.process.run(
        ['system-manager', 'render', kind, `${dir}/${key}.src`, `${dir}/${key}.png`, color],
        { timeoutMs: 60_000 },
      )
      if (run.exitCode === 0) {
        const [w, h] = run.stdout.trim().split(/\s+/).map(Number)
        await $.fs.write(`${dir}/${key}.json`, JSON.stringify({ w, h }))
      } else {
        failed.set(key, run.stderr.trim() || `render failed (${run.exitCode})`)
      }
    } catch (error) {
      failed.set(key, String(error))
    } finally {
      pending.delete(key)
      await update($, renders, (n: Renders) => n + 1)
    }
  })
}

const INKS = [['fg', 'fg'], ['muted', 'fgMuted'], ['accent', 'accent'], ['red', 'red'], ['green', 'green'],
  ['yellow', 'yellow'], ['blue', 'blue'], ['magenta', 'magenta'], ['cyan', 'cyan']] as const

async function themeInks($: EngineInterface) {
  const data = (await $.env.get('XDG_DATA_HOME')) || `${await $.env.get('HOME')}/.local/share`
  try {
    const colors = JSON.parse(await $.fs.read(`${data}/theme-engine/bare-colors.json`))
    return INKS.filter(([, key]) => colors[key]).map(([name, key]) => `#let ${name} = rgb("${colors[key]}")\n`).join('')
  } catch {
    return ''
  }
}

async function themePalette($: EngineInterface) {
  const data = (await $.env.get('XDG_DATA_HOME')) || `${await $.env.get('HOME')}/.local/share`
  return $.fs.read(`${data}/theme-engine/bare-colors.json`).catch(() => '')
}

async function openPicture($: EngineInterface, png: string) {
  const view = png.replace(/\.png$/, '.view.png')
  const file = (await $.fs.exists(view)) ? view : png
  return $.process.run(['sh', '-c', 'setsid -f xdg-open "$1" >/dev/null 2>&1 </dev/null', 'sh', file], { timeoutMs: 10_000 })
}

async function themeFg($: EngineInterface) {
  const data = (await $.env.get('XDG_DATA_HOME')) || `${await $.env.get('HOME')}/.local/share`
  try {
    return String(JSON.parse(await $.fs.read(`${data}/theme-engine/bare-colors.json`)).fg || '#e4e4e4')
  } catch {
    return '#e4e4e4'
  }
}

export const register: Register = (on, options) => {
  const cellW = Number(options.cellWidthPx) || 10
  const cellH = Number(options.cellHeightPx) || 21
  const sources = new Map<string, string>()

  on('session.start', async ($, e, next) => {
    const result = await next(e)
    let seen: string | undefined
    let changedAt = 0
    let markdown: string | undefined
    $.clock.every(250, async () => {
      const selection = await $.ui.selection()
      const key = selection && `${selection.requestId}\0${selection.text}`
      if (key !== seen) {
        seen = key
        changedAt = Date.now()
        const text = selection?.requestId && sources.get(selection.requestId)
        markdown = text ? sourceOf(text, selection.text) : undefined
        return
      }
      if (!selection || !markdown || markdown === selection.text || Date.now() - changedAt > 10_000) return
      const clip = await $.process.run(['wl-paste', '-n'], { timeoutMs: 1_000 })
      if (clip.stdout === markdown || letters(clip.stdout) !== letters(selection.text)) return
      await $.ui.copy({ text: markdown, surface: 'terminal' })
    })
    return result
  })

  on('prompt.compose', async ($, e, next) => {
    const composed = await next(e)
    if (!e.surfaces.includes('terminal')) return composed
    const text = [
      '# Readable output',
      'Your replies are rendered as styled markdown in a kitty terminal. Make them easy to scan:',
      '- Lead with the answer. Keep paragraphs short. Use headings only for multi-part answers, bullet lists for parallel items and tables for comparisons.',
      '- Display math goes on its own lines between $$ and $$ (LaTeX with amsmath; use aligned for multi-line). It is drawn as a centered image. Keep inline $...$ math short and simple.',
      '- When a flow, sequence, state machine, architecture or relationship is clearer as a picture, draw it as a ```mermaid or ```plantuml fenced block; it is drawn as an image.',
      '- A simple chart of discrete data is a ```mermaid block too: xychart-beta for bars and lines, pie for shares. An xychart has no legend, so name each series in the title or the text.',
      '- A figure computed from code (a plotted function, a geometric construction, math beside its graph) is a ```typst fenced block (Typst 0.15, so `curve`, not `path`); it is drawn as an image. Colours are the theme\'s, by name: fg, muted, accent, red, green, yellow, blue, magenta, cyan.',
      '- To explain an idea with a picture, prefer a ```sketch fenced block, drawn by hand like Excalidraw: how parts relate, a before and after, a tree or commit graph, a physical set-up. You choose the positions, so it shows what an automatic layout cannot. Keep mermaid and plantuml for formal UML, sequences and large graphs. One piece per line, x to the right and y down, about 1200 wide:',
      '  `box id x,y Text`, `oval id x,y Text` (centred on x,y, sized to the text), `dot id x,y Text` (small circle, name below), `a -> b: label`, `a --> b` (dashed), `a -- b` (no head), `line x,y x,y`, `arrow x,y x,y`, `curve x,y x,y x,y`, `rect x,y w,h`, `circle x,y r`, `text x,y Text`. Options go after ` | `: a colour from the list above, filled, dashed, a text size, left or right for text. `$...$` in a text is Typst math, `\\n` breaks the line.',
      '  Define a box before linking it, align centres in rows and columns, and leave at least 330 between columns and 170 between rows (140 between dots). Links attach to the edges by themselves. Use few pieces, short labels, and one colour per meaning, but never name a colour in words: the theme changes them.',
    ].join('\n')
    return { sections: [...composed.sections, { id: 'readable:format', text, scope: 'session' as const }] }
  })

  on('ui.render', { component: 'AssistantMessage' }, async ($, e, next) => {
    if (e.surface !== 'terminal' || e.props.isSummary) return next(e)
    sources.set(e.requestId, e.props.text)
    const { Box, Button, Text, Code, Markdown, Image } = $.ui.resolve(e)
    await read($, renders)
    const width = Math.max(20, (e.viewport?.columns ?? 80) - 4)

    const spans = (list: Span[], base: { bold?: boolean; color?: string } = {}) =>
      list.map(s => (
        <Text
          color={s.code ? C.code : s.math ? C.math : s.link ? C.link : s.url ? C.url : base.color}
          bold={s.bold || base.bold}
          italic={s.italic || s.math}
          strikethrough={s.strike}
          underline={s.link}
        >
          {s.text}
        </Text>
      ))

    const codeBlock = (src: string, lang: string, room: number) => {
      const inner = Math.max(1, room - 4)
      const lines = (src || ' ').replace(/\t/g, '    ').split('\n').flatMap(line => {
        const chunks: string[] = []
        for (let k = 0; k < line.length; k += inner) chunks.push(line.slice(k, k + inner))
        return chunks.length ? chunks : ['']
      })
      return (
        <Box flexDirection="column" width={room} paddingX={2} paddingY={1} backgroundColor={C.block}>
          <Code source={lines.join('\n')} language={lang || undefined} wrap="truncate-end" />
        </Box>
      )
    }

    const visual = async (b: Extract<Block, { type: 'visual' }>, room: number) => {
      const fg = await themeFg($)
      const color = b.kind === 'math' ? String(options.mathColor || fg) : fg
      const src = b.kind === 'math' ? latexMath(b.src) : b.kind === 'typst' ? (await themeInks($)) + b.src : b.src
      const { dir, version } = await renderCache($)
      const key = hashKey(`${version}\0${b.kind}\0${color}\0${await themePalette($)}\0${src}`)
      if (await $.fs.exists(`${dir}/${key}.json`)) {
        const { w, h: height } = JSON.parse(await $.fs.read(`${dir}/${key}.json`))
        const scale = 2
        let columns = (w / scale) / cellW
        let rows = (height / scale) / cellH
        const fit = Math.min(1, room / columns, 255 / columns, 255 / rows)
        columns = Math.max(1, Math.round(columns * fit))
        rows = Math.max(1, Math.round(rows * fit))
        return (
          <Box width={room} justifyContent="center">
            <Button key={key} plain label={`Open the ${b.kind === 'math' ? 'formula' : 'diagram'}`} onPress={() => openPicture($, `${dir}/${key}.png`)}>
              <Image source={{ file: `${dir}/${key}.png`, format: 'png' }} columns={columns} rows={rows} alt={b.src} />
            </Button>
          </Box>
        )
      }
      const error = failed.get(key)?.split('\n')[0]
      const note = error ? `⚠ ${error}` : 'rendering…'
      if (!error) schedule($, key, b.kind, src, color)
      return (
        <Box flexDirection="column" width={room}>
          {codeBlock(b.src, b.kind === 'math' ? 'latex' : b.kind, room)}
          <Text dimColor>{note}</Text>
        </Box>
      )
    }

    const table = (b: Extract<Block, { type: 'table' }>, room: number) => {
      const cells = [b.header, ...b.rows].map(r => b.header.map((_, k) => parseInline(r[k] ?? '')))
      const flat = (c: Span[]) => c.map(s => s.text).join('')
      const widths = b.header.map((_, k) => Math.max(3, ...cells.map(r => flat(r[k]).length)))
      const space = room - 3 * widths.length - 1
      if (space < 3 * widths.length) return <Markdown text={b.raw} />
      const floor = b.header.map((_, k) =>
        Math.max(3, ...cells.flatMap(r => flat(r[k]).split(/\s+/).map(word => word.length))))
      while (widths.reduce((sum, w) => sum + w, 0) > space) {
        const k = widths.reduce((best, w, j) => {
          const rank = (i: number) => [widths[i] > floor[i] ? 1 : 0, widths[i]]
          const [a, x] = rank(j)
          const [c, y] = rank(best)
          return a > c || (a === c && x > y) ? j : best
        }, 0)
        widths[k]--
      }
      const line = (l: string, m: string, r: string) => (
        <Text color={C.rule}>{l + widths.map(w => '─'.repeat(w + 2)).join(m) + r}</Text>
      )
      const row = (r: Span[][], isHeader: boolean) => {
        const wrapped = r.map((c, k) => wrapSpans(c, widths[k]))
        return Array.from({ length: Math.max(...wrapped.map(w => w.length)) }, (_, i) => (
          <Text wrap="truncate">
            {wrapped.flatMap((lines, k) => {
              const c = lines[i] ?? []
              const gap = widths[k] - flat(c).length
              const left = b.align[k] === 'right' ? gap : b.align[k] === 'center' ? Math.floor(gap / 2) : 0
              return [
                <Text color={C.rule}>{k === 0 ? '│ ' : ' │ '}</Text>,
                ' '.repeat(left),
                ...spans(c, { bold: isHeader }),
                ' '.repeat(gap - left),
              ]
            })}
            <Text color={C.rule}> │</Text>
          </Text>
        ))
      }
      const body = cells.slice(1).map(r => row(r, false))
      const ruled = body.some(r => r.length > 1)
      return (
        <Box flexDirection="column">
          {line('┌', '┬', '┐')}
          {row(cells[0], true)}
          {line('├', '┼', '┤')}
          {body.flatMap((r, n) => ruled && n ? [line('├', '┼', '┤'), ...r] : r)}
          {line('└', '┴', '┘')}
        </Box>
      )
    }

    const blocks = async (list: Block[], room: number, gap = 1, depth = 0): Promise<any> => (
      <Box flexDirection="column" gap={gap} width={room}>
        {await Promise.all(list.map(b => block(b, room, depth)))}
      </Box>
    )

    const block = async (b: Block, room: number, depth: number): Promise<any> => {
      switch (b.type) {
        case 'heading':
          return <Text bold color={C.heading}>{'#'.repeat(b.level)} {spans(parseInline(b.text), { bold: true, color: C.heading })}</Text>
        case 'para':
          return <Box width={Math.min(room, MEASURE)}><Text>{spans(parseInline(b.text))}</Text></Box>
        case 'code':
          return codeBlock(b.src, b.lang, room)
        case 'visual':
          return visual(b, room)
        case 'quote':
          return (
            <Box flexDirection="row" width={room}>
              <Box width={2} flexShrink={0}><Text color={C.quote}>│</Text></Box>
              <Box flexDirection="column">{await blocks(b.blocks, room - 2, 1, depth)}</Box>
            </Box>
          )
        case 'list': {
          const tasks = b.items.map(item => item[0]?.type === 'para' ? TASK.exec(item[0].text) : null)
          const labels = b.items.map((_, k) => marker(b.ordered, b.start + k, depth))
          const numberWidth = b.ordered ? Math.max(...labels.map(l => l.length)) + 1 : 0
          const markerWidth = b.ordered ? numberWidth + (tasks.some(Boolean) ? 2 : 0) : 2
          return (
            <Box flexDirection="column" width={room}>
              {await Promise.all(b.items.map(async (item, k) => {
                const task = tasks[k]
                const done = task?.[1] !== ' '
                const box = task && <Text color={done ? C.done : C.todo}>{done ? '\u{f0132}' : '\u{f0131}'}</Text>
                return (
                  <Box flexDirection="row">
                    <Box width={markerWidth} flexShrink={0}>
                      {b.ordered
                        ? <Text><Text color={C.bullet}>{labels[k].padEnd(numberWidth)}</Text>{box}</Text>
                        : box || <Text color={C.bullet}>{labels[k]}</Text>}
                    </Box>
                    {await blocks(task ? [{ type: 'para', text: (item[0] as Extract<Block, { type: 'para' }>).text.slice(task[0].length) }, ...item.slice(1)] : item, room - markerWidth, 0, depth + 1)}
                  </Box>
                )
              }))}
            </Box>
          )
        }
        case 'table':
          return table(b, room)
        case 'hr':
          return <Text color={C.rule}>{'─'.repeat(Math.min(room, 40))}</Text>
      }
    }

    const body = await blocks(parseBlocks(e.props.text.split('\n')), width)
    return (
      <Box flexDirection="row" marginTop={1}>
        <Box width={2} flexShrink={0}><Text>{e.props.isFirstOfReply ? '●' : ' '}</Text></Box>
        {body}
      </Box>
    )
  })
}
