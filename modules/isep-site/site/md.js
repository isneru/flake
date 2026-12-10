const icons = {
  archive: 0xf187, arrows: 0xf047, balance: 0xf24e, ban: 0xf05e, bars: 0xf080, bell: 0xf0f3, bolt: 0xf0e7,
  book: 0xf02d, brush: 0xf1fc, bug: 0xf188, bullhorn: 0xf0a1, building: 0xf1ad, calculator: 0xf1ec, calendar: 0xf073,
  camera: 0xf030, cart: 0xf07a, certificate: 0xf0a3, chart: 0xf201, check: 0xf00c, child: 0xf1ae, clock: 0xf017,
  cloud: 0xf0c2, code: 0xf121, cog: 0xf013, cogs: 0xf085, comment: 0xf075, comments: 0xf086, copy: 0xf0c5, cutlery: 0xf0f5,
  cube: 0xf1b2, cubes: 0xf1b3, database: 0xf1c0, diamond: 0xf219, desktop: 0xf108, down: 0xf165, download: 0xf019,
  envelope: 0xf0e0, euro: 0xf153, exchange: 0xf0ec, eye: 0xf06e, file: 0xf15b, filter: 0xf0b0, fire: 0xf06d,
  flag: 0xf024, flask: 0xf0c3, folder: 0xf07b, gamepad: 0xf11b, gauge: 0xf0e4, gavel: 0xf0e3, globe: 0xf0ac,
  graduation: 0xf19d, handshake: 0xf2b5, hdd: 0xf0a0, heartbeat: 0xf21e, heart: 0xf004, history: 0xf1da, home: 0xf015,
  hourglass: 0xf254, id: 0xf2c1, image: 0xf03e, inbox: 0xf01c, industry: 0xf275, info: 0xf05a, key: 0xf084,
  laptop: 0xf109, leaf: 0xf06c, lightbulb: 0xf0eb, link: 0xf0c1, list: 0xf03a, lock: 0xf023, magic: 0xf0d0,
  map: 0xf279, microchip: 0xf2db, minus: 0xf068, mobile: 0xf10b, money: 0xf0d6, moon: 0xf186, music: 0xf001,
  pause: 0xf04c, pencil: 0xf040, pie: 0xf200, pin: 0xf041, plane: 0xf072, play: 0xf04b, plug: 0xf1e6,
  plus: 0xf067, power: 0xf011, puzzle: 0xf12e, question: 0xf059, random: 0xf074, recycle: 0xf1b8,
  refresh: 0xf021, retweet: 0xf079, road: 0xf018, rocket: 0xf135, save: 0xf0c7, search: 0xf002, send: 0xf1d8,
  server: 0xf233, share: 0xf064, shield: 0xf132, signal: 0xf012, signin: 0xf090, signout: 0xf08b,
  sitemap: 0xf0e8, sliders: 0xf1de, sort: 0xf0dc, star: 0xf005, stop: 0xf04d, sun: 0xf185, table: 0xf0ce,
  tag: 0xf02b, target: 0xf05b, terminal: 0xf120, ticket: 0xf145, times: 0xf00d, trash: 0xf1f8, tree: 0xf1bb,
  truck: 0xf0d1, undo: 0xf0e2, university: 0xf19c, unlink: 0xf127, unlock: 0xf09c, up: 0xf164, upload: 0xf093,
  user: 0xf007, users: 0xf0c0, video: 0xf03d, warning: 0xf071, wifi: 0xf1eb, wrench: 0xf0ad,
}
const tones = ["func", "keyword", "string", "number", "type", "accent"]
const esc = (s) => s.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`)

const inline = (md) => {
  md.inline.ruler.before("emphasis", "icon", (state, silent) => {
    if (state.src.charCodeAt(state.pos) !== 0x3a) return false
    const m = state.src.slice(state.pos).match(/^:([a-z]+):/)
    if (!m || !icons[m[1]]) return false
    if (!silent) Object.assign(state.push("icon", "span", 0), { content: m[1] })
    state.pos += m[0].length
    return true
  })
  const pair = (name, open, close, tag, cls) =>
    md.inline.ruler.before("emphasis", name, (state, silent) => {
      const s = state.src
      const p = state.pos
      if (!s.startsWith(open, p)) return false
      const end = s.indexOf(close, p + open.length)
      if (end < 0 || end === p + open.length || /\s/.test(s[p + open.length]) || /\s/.test(s[end - 1])) return false
      if (!silent) {
        const o = state.push(`${name}_open`, tag, 1)
        if (cls) o.attrSet("class", cls)
        const max = state.posMax
        state.pos = p + open.length
        state.posMax = end
        state.md.inline.tokenize(state)
        state.posMax = max
        state.push(`${name}_close`, tag, -1)
      }
      state.pos = end + close.length
      return true
    })
  pair("mark", "==", "==", "mark")
  pair("cloze", "{?", "?}", "span", "cz")
  md.renderer.rules.icon = (t, i) =>
    `<span class="ic" title="${t[i].content}" aria-hidden="true">${String.fromCodePoint(icons[t[i].content])}</span>`
}

const mindmap = (md, src) => {
  const rows = src
    .split("\n")
    .filter((l) => l.trim())
    .map((l) => {
      const m = l.match(/^(\s*)(?:[-*+]\s+)?(.*)$/)
      return { indent: m[1].replace(/\t/g, "  ").length, text: m[2], list: /^\s*[-*+]\s/.test(l) }
    })
  if (!rows.length) return ""
  const root = { text: rows[0].text, kids: [] }
  const stack = [{ indent: -1, node: root }]
  for (const row of rows.slice(1)) {
    const node = { text: row.text, kids: [] }
    while (stack.length > 1 && stack[stack.length - 1].indent >= row.indent) stack.pop()
    stack[stack.length - 1].node.kids.push(node)
    stack.push({ indent: row.indent, node })
  }
  const draw = (node, depth, tone) => {
    const style = depth === 1 ? ` style="--c: var(--${tone})"` : ""
    const kids = node.kids.length
      ? `<div class="mm-kids">${node.kids.map((k, i) => draw(k, depth + 1, depth === 0 ? tones[i % tones.length] : tone)).join("")}</div>`
      : ""
    return `<div class="mm-node mm-d${Math.min(depth, 3)}"${style}><div class="mm-label">${md.renderInline(node.text)}</div>${kids}</div>`
  }
  return `<div class="mm">${draw(root, 0)}</div>\n`
}

const compile = (text) => {
  const tokens = []
  const re = /\s*(\d*\.?\d+(?:e[+-]?\d+)?|[a-zA-Z_]\w*|[-+*/^(),])/y
  let m
  let at = 0
  while (at < text.length) {
    re.lastIndex = at
    if (!(m = re.exec(text))) {
      if (!text.slice(at).trim()) break
      throw new Error(`cannot read "${text.slice(at).trim()}"`)
    }
    tokens.push(m[1])
    at = re.lastIndex
  }
  const fns = {
    sin: Math.sin, cos: Math.cos, tan: Math.tan, asin: Math.asin, acos: Math.acos, atan: Math.atan,
    sinh: Math.sinh, cosh: Math.cosh, tanh: Math.tanh, sqrt: Math.sqrt, abs: Math.abs, exp: Math.exp,
    ln: Math.log, log: Math.log10, log2: Math.log2, floor: Math.floor, ceil: Math.ceil, round: Math.round,
    min: Math.min, max: Math.max, sign: Math.sign,
  }
  const consts = { pi: Math.PI, e: Math.E }
  let i = 0
  const peek = () => tokens[i]
  const take = (t) => {
    if (t && tokens[i] !== t) throw new Error(`expected "${t}"`)
    return tokens[i++]
  }
  const startsAtom = (t) => t !== undefined && (/^[\d.a-zA-Z_]/.test(t) || t === "(")
  const expr = () => {
    let f = term()
    while (peek() === "+" || peek() === "-") {
      const op = take()
      const a = f
      const b = term()
      f = op === "+" ? (x) => a(x) + b(x) : (x) => a(x) - b(x)
    }
    return f
  }
  const term = () => {
    let f = unary()
    while (peek() === "*" || peek() === "/" || startsAtom(peek())) {
      const op = peek() === "*" || peek() === "/" ? take() : "*"
      const a = f
      const b = unary()
      f = op === "*" ? (x) => a(x) * b(x) : (x) => a(x) / b(x)
    }
    return f
  }
  const unary = () => {
    if (peek() === "-") {
      take()
      const a = unary()
      return (x) => -a(x)
    }
    if (peek() === "+") take()
    return power()
  }
  const power = () => {
    const a = atom()
    if (peek() !== "^") return a
    take()
    const b = unary()
    return (x) => a(x) ** b(x)
  }
  const atom = () => {
    const t = take()
    if (t === undefined) throw new Error("the expression ends too early")
    if (t === "(") {
      const f = expr()
      take(")")
      return f
    }
    if (/^[\d.]/.test(t)) {
      const v = Number(t)
      return () => v
    }
    if (t === "x") return (x) => x
    if (t in consts) return () => consts[t]
    if (t in fns) {
      take("(")
      const args = [expr()]
      while (peek() === ",") {
        take()
        args.push(expr())
      }
      take(")")
      return (x) => fns[t](...args.map((g) => g(x)))
    }
    throw new Error(`unknown name "${t}"`)
  }
  const f = expr()
  if (i < tokens.length) throw new Error(`unexpected "${tokens[i]}"`)
  return f
}

const ticks = (lo, hi) => {
  const raw = (hi - lo) / 6
  const mag = 10 ** Math.floor(Math.log10(raw))
  const step = [1, 2, 5, 10].map((k) => k * mag).find((s) => s >= raw)
  const out = []
  for (let v = Math.ceil(lo / step) * step; v <= hi + step * 1e-9; v += step) out.push(Number(v.toFixed(10)))
  return out
}

const plot = (src) => {
  const curves = []
  const points = []
  const shades = []
  let xr = [-10, 10]
  let yr = null
  const pair = (s) => s.split(",").map((v) => compile(v)(0))
  try {
    for (const line of src.split("\n")) {
      const l = line.trim()
      if (!l || l.startsWith("#")) continue
      const [body, label] = l.split("|").map((p) => p.trim())
      const kv = body.match(/^(x|y|shade|point)\s*:\s*(.*)$/)
      if (kv?.[1] === "x") xr = pair(kv[2])
      else if (kv?.[1] === "y") yr = pair(kv[2])
      else if (kv?.[1] === "shade") shades.push(pair(kv[2]))
      else if (kv?.[1] === "point") points.push({ at: pair(kv[2]), label })
      else {
        const named = body.match(/^(\w+)\s*\(\s*x\s*\)\s*=\s*(.*)$/)
        curves.push({ f: compile(named ? named[2] : body), label: label || (named ? `${named[1]}(x)` : body) })
      }
    }
  } catch (e) {
    return `<pre class="pl-err">plot: ${esc(e.message)}</pre>\n`
  }
  const W = 640
  const H = 320
  const L = 44
  const R = 16
  const T = 14
  const B = 28
  const n = 480
  const samples = curves.map((c) =>
    Array.from({ length: n + 1 }, (_, k) => {
      const x = xr[0] + ((xr[1] - xr[0]) * k) / n
      return [x, c.f(x)]
    }),
  )
  if (!yr) {
    const ys = samples.flat().map((p) => p[1]).filter(Number.isFinite).concat(points.map((p) => p.at[1]))
    let lo = ys.length ? Math.min(...ys) : -1
    let hi = ys.length ? Math.max(...ys) : 1
    if (lo > 0 && lo < (hi - lo) * 0.5) lo = 0
    if (hi < 0 && -hi < (hi - lo) * 0.5) hi = 0
    if (hi - lo < 1e-9) [lo, hi] = [lo - 1, hi + 1]
    const pad = (hi - lo) * 0.08
    yr = [lo === 0 ? 0 : lo - pad, hi + pad]
  }
  const sx = (x) => L + ((x - xr[0]) / (xr[1] - xr[0])) * (W - L - R)
  const sy = (y) => T + ((yr[1] - y) / (yr[1] - yr[0])) * (H - T - B)
  const num = (v) => String(Number(v.toPrecision(4)))
  const out = [`<svg class="pl" viewBox="0 0 ${W} ${H}" role="img">`]
  for (const x of ticks(xr[0], xr[1]))
    out.push(`<line class="pl-grid" x1="${sx(x)}" x2="${sx(x)}" y1="${T}" y2="${H - B}"/><text class="pl-tick" x="${sx(x)}" y="${H - B + 16}" text-anchor="middle">${num(x)}</text>`)
  for (const y of ticks(yr[0], yr[1]))
    out.push(`<line class="pl-grid" x1="${L}" x2="${W - R}" y1="${sy(y)}" y2="${sy(y)}"/><text class="pl-tick" x="${L - 6}" y="${sy(y) + 4}" text-anchor="end">${num(y)}</text>`)
  if (xr[0] <= 0 && xr[1] >= 0) out.push(`<line class="pl-axis" x1="${sx(0)}" x2="${sx(0)}" y1="${T}" y2="${H - B}"/>`)
  if (yr[0] <= 0 && yr[1] >= 0) out.push(`<line class="pl-axis" x1="${L}" x2="${W - R}" y1="${sy(0)}" y2="${sy(0)}"/>`)
  const clampY = (y) => Math.min(Math.max(y, yr[0]), yr[1])
  if (curves.length)
    for (const [a, b] of shades) {
      const pts = samples[0].filter(([x, y]) => x >= a && x <= b && Number.isFinite(y))
      if (pts.length < 2) continue
      const base = sy(clampY(0))
      out.push(`<path class="pl-shade" d="M${sx(pts[0][0])},${base} ${pts.map(([x, y]) => `L${sx(x)},${sy(clampY(y))}`).join(" ")} L${sx(pts.at(-1)[0])},${base}Z"/>`)
    }
  const span = yr[1] - yr[0]
  samples.forEach((pts, c) => {
    let d = ""
    let pen = false
    let last = null
    for (const [x, y] of pts) {
      const ok = Number.isFinite(y) && y > yr[0] - span * 2 && y < yr[1] + span * 2 && !(last !== null && Math.abs(y - last) > span)
      if (ok) d += `${pen ? "L" : "M"}${sx(x).toFixed(1)},${sy(y).toFixed(1)} `
      pen = ok
      last = Number.isFinite(y) ? y : null
    }
    out.push(`<path class="pl-line" style="--c: var(--${tones[c % tones.length]})" d="${d}"/>`)
  })
  for (const p of points) {
    out.push(`<circle class="pl-pt" cx="${sx(p.at[0])}" cy="${sy(p.at[1])}" r="4"/>`)
    if (p.label) out.push(`<text class="pl-ptl" x="${sx(p.at[0]) + 7}" y="${sy(p.at[1]) - 7}">${esc(p.label)}</text>`)
  }
  out.push("</svg>")
  const keys = curves.length
    ? `<figcaption class="pl-keys">${curves.map((c, k) => `<span style="--c: var(--${tones[k % tones.length]})">${esc(c.label)}</span>`).join("")}</figcaption>`
    : ""
  return `<figure class="pl-fig">${out.join("")}${keys}</figure>\n`
}

const fences = (md) => {
  const base = md.renderer.rules.fence
  md.renderer.rules.fence = (t, i, opts, env, self) => {
    const lang = t[i].info.trim().split(/\s+/)[0]
    if (lang === "mindmap") return mindmap(md, t[i].content)
    if (lang === "plot") return plot(t[i].content)
    return base(t, i, opts, env, self)
  }
}

const labels = {
  def: "Definição",
  steps: "Passos",
  vs: "Comparação",
  cards: "Conceitos",
  warn: "Atenção",
  formula: "Fórmula",
  timeline: "Linha temporal",
  q: "Pergunta",
}
const grids = new Set(["vs", "cards"])
const aliases = { warning: "warn", caution: "warn", attention: "warn", danger: "warn", bug: "warn", important: "warn" }

const callouts = (md) => {
  md.core.ruler.after("block", "callout", (state) => {
    const t = state.tokens
    for (let i = t.length - 1; i >= 0; i--) {
      if (t[i].type !== "blockquote_open" || t[i + 1]?.type !== "paragraph_open" || t[i + 2]?.type !== "inline") continue
      const m = t[i + 2].content.match(/^\[!(\w+)\][+-]?[ \t]*([^\n]*)(?:\n|$)/)
      if (!m) continue
      const kind = aliases[m[1].toLowerCase()] || m[1].toLowerCase()
      const level = t[i].level
      let j = i + 1
      while (!(t[j].type === "blockquote_close" && t[j].level === level)) j++
      const rest = t[i + 2].content.slice(m[0].length)
      let body = t.slice(i + 1, j)
      if (rest.trim()) body[1].content = rest
      else body = body.slice(3)
      if (grids.has(kind)) {
        const cells = []
        let open = false
        for (const tok of body) {
          if (tok.level === level + 1 && tok.type === "heading_open") {
            if (open) cells.push(new state.Token("co_cell_close", "section", -1))
            cells.push(new state.Token("co_cell_open", "section", 1))
            open = true
            tok.type = "co_cellhead_open"
            tok.tag = "div"
          } else if (tok.level === level + 1 && tok.type === "heading_close") {
            tok.type = "co_cellhead_close"
            tok.tag = "div"
          }
          cells.push(tok)
        }
        if (open) cells.push(new state.Token("co_cell_close", "section", -1))
        body = cells
      }
      const tag = kind === "q" ? "details" : "div"
      const title = new state.Token("inline", "", 0)
      title.content = m[2].trim() || labels[kind] || kind
      title.map = t[i].map
      title.children = []
      const tok = (type, tag, nesting) => Object.assign(new state.Token(type, tag, nesting), { info: kind })
      t.splice(
        i,
        j - i + 1,
        tok("co_open", tag, 1),
        tok("co_head_open", kind === "q" ? "summary" : "div", 1),
        title,
        tok("co_head_close", kind === "q" ? "summary" : "div", -1),
        tok("co_body_open", "div", 1),
        ...body,
        tok("co_body_close", "div", -1),
        tok("co_close", tag, -1),
      )
    }
  })
  const r = md.renderer.rules
  r.co_open = (t, i) => `<${t[i].tag} class="co co-${t[i].info}">\n`
  r.co_close = (t, i) => `</${t[i].tag}>\n`
  r.co_head_open = (t, i) => `<${t[i].tag} class="co-head"><span>`
  r.co_head_close = (t, i) => `</span></${t[i].tag}>\n`
  r.co_body_open = (t, i) => `<div class="co-body${grids.has(t[i].info) ? " co-grid" : ""}">\n`
  r.co_body_close = () => "</div>\n"
  r.co_cell_open = () => '<section class="co-cell">\n'
  r.co_cell_close = () => "</section>\n"
  r.co_cellhead_open = () => '<div class="co-cellhead">'
  r.co_cellhead_close = () => "</div>\n"
}

export const md = markdownit({
  html: false,
  linkify: true,
  breaks: true,
  highlight: (code, lang) =>
    hljs.getLanguage(lang) ? hljs.highlight(code, { language: lang, ignoreIllegals: true }).value : "",
})
  .use(texmath, { engine: katex, delimiters: "dollars", katexOptions: { throwOnError: false } })
  .use(markdownitFootnote)
  .use(markdownitTaskLists)
  .use(callouts)
  .use(inline)
  .use(fences)
  .use((md) =>
    md.core.ruler.push("rank", (state) => {
      const open = state.tokens.filter((t) => t.type === "heading_open")
      const shift = Math.max(Math.min(...open.map((t) => Number(t.tag[1]))) - 2, 0)
      for (const t of open) t.attrSet("data-rank", Number(t.tag[1]) - shift)
    }),
  )
