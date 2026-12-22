const icons = {
  archive: 0xe041, arrows: 0xe121, balance: 0xe212, ban: 0xe051, bars: 0xe2a3, bell: 0xe059, bolt: 0xe1b4,
  book: 0xe05e, brush: 0xe1d3, bug: 0xe20c, bullhorn: 0xe235, building: 0xe1cc, calculator: 0xe1bc, calendar: 0xe063,
  camera: 0xe064, cart: 0xe15c, certificate: 0xe04f, chart: 0xe2a5, check: 0xe06c, child: 0xe2ce, clock: 0xe250,
  cloud: 0xe088, code: 0xe093, cog: 0xe154, cogs: 0xe30b, comment: 0xe117, comments: 0xe40d, copy: 0xe09e, cutlery: 0xe2f6,
  cube: 0xe061, cubes: 0xe2d0, database: 0xe0ad, diamond: 0xe242, desktop: 0xe11d, down: 0xe189, download: 0xe0b2,
  envelope: 0xe10f, euro: 0xe0b8, exchange: 0xe24a, eye: 0xe0ba, file: 0xe0c0, filter: 0xe0dc, fire: 0xe0d2,
  flag: 0xe0d1, flask: 0xe0d5, folder: 0xe0d7, gamepad: 0xe0df, gauge: 0xe1bf, gavel: 0xe0e0, globe: 0xe0e8,
  graduation: 0xe234, handshake: 0xe5c0, hdd: 0xe0ed, heartbeat: 0xe36e, heart: 0xe0f2, history: 0xe1f5, home: 0xe0f5,
  hourglass: 0xe296, id: 0xe617, image: 0xe0f6, inbox: 0xe0f7, industry: 0xe29f, info: 0xe0f9, key: 0xe0fd,
  laptop: 0xe1cd, leaf: 0xe2de, lightbulb: 0xe1c2, link: 0xe102, list: 0xe106, lock: 0xe10b, magic: 0xe357,
  map: 0xe110, microchip: 0xe0a9, minus: 0xe11c, mobile: 0xe163, money: 0xe052, moon: 0xe11e, music: 0xe122,
  pause: 0xe12e, pencil: 0xe1f9, pie: 0xe06b, pin: 0xe111, plane: 0xe1de, play: 0xe13c, plug: 0xe37f,
  plus: 0xe13d, power: 0xe140, puzzle: 0xe29c, question: 0xe082, random: 0xe15e, recycle: 0xe2e9,
  refresh: 0xe145, retweet: 0xe411, road: 0xe53e, rocket: 0xe286, save: 0xe14d, search: 0xe151, send: 0xe152,
  server: 0xe153, share: 0xe155, shield: 0xe158, signal: 0xe25f, signin: 0xe10d, signout: 0xe10e,
  sitemap: 0xe125, sliders: 0xe29a, sort: 0xe37d, star: 0xe176, stop: 0xe167, sun: 0xe178, table: 0xe17d,
  tag: 0xe17f, target: 0xe180, terminal: 0xe181, ticket: 0xe20f, times: 0xe1b2, trash: 0xe18e, tree: 0xe2f4,
  truck: 0xe194, undo: 0xe2a1, university: 0xe23a, unlink: 0xe19c, unlock: 0xe10c, up: 0xe18a, upload: 0xe19e,
  user: 0xe19f, users: 0xe1a4, video: 0xe1a5, warning: 0xe193, wifi: 0xe1ae, wrench: 0xe1b1,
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

const shells = new Set(["sh", "bash", "shell", "zsh", "console"])

const terminal = (html, src) => {
  let joined = false
  const prompts = src
    .replace(/\n$/, "")
    .split("\n")
    .map((line) => {
      const shown = !joined && line.trim() && !line.trim().startsWith("#")
      joined = /\\$/.test(line)
      return shown ? "$" : ""
    })
  return `<div class="tty"><pre class="tty-gutter" aria-hidden="true">\n${prompts.join("\n")}</pre>${html.trim()}</div>\n`
}

const fences = (md) => {
  const base = md.renderer.rules.fence
  md.renderer.rules.fence = (t, i, opts, env, self) => {
    const lang = t[i].info.trim().split(/\s+/)[0]
    if (lang === "mindmap") return mindmap(md, t[i].content)
    if (lang === "plot") return plot(t[i].content)
    if (shells.has(lang)) return terminal(base(t, i, opts, env, self), t[i].content)
    if (lang === "live") {
      const [src = "", mode = ""] = t[i].info.trim().slice(4).trim().split(/\s+/)
      return `<div class="live-fig" data-src="${esc(src)}" data-mode="${esc(mode)}"></div>\n`
    }
    return base(t, i, opts, env, self)
  }
}

const live = (md) => {
  md.block.ruler.before("paragraph", "live_state", (state, start, end, silent) => {
    const line = state.src.slice(state.bMarks[start] + state.tShift[start], state.eMarks[start])
    const m = line.match(/^<!--\s*live\s+(\{.*\})\s*-->\s*$/)
    if (!m) return false
    if (!silent) Object.assign(state.push("live_state", "div", 0), { content: m[1], map: [start, start + 1] })
    state.line = start + 1
    return true
  })
  md.renderer.rules.live_state = (t, i) => `<div class="live-at" data-state="${esc(t[i].content)}"></div>\n`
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
  key: "Números-chave",
  spec: "Valores",
  example: "Exemplo resolvido",
  idea: "Ideia",
}
const grids = new Set(["vs", "cards"])
const aliases = { warning: "warn", caution: "warn", attention: "warn", danger: "warn", bug: "warn", important: "warn" }
const mods = new Set(["big", "side", "plain"])

const callouts = (md) => {
  md.core.ruler.after("block", "callout", (state) => {
    const t = state.tokens
    for (let i = t.length - 1; i >= 0; i--) {
      if (t[i].type !== "blockquote_open" || t[i + 1]?.type !== "paragraph_open" || t[i + 2]?.type !== "inline") continue
      const m = t[i + 2].content.match(/^\[!(\w+)((?:\|[\w-]*)*)\][+-]?[ \t]*([^\n]*)(?:\n|$)/)
      if (!m) continue
      const kind = aliases[m[1].toLowerCase()] || m[1].toLowerCase()
      const extra = m[2]
        .split("|")
        .map((x) => x.trim().toLowerCase())
        .filter((x) => mods.has(x))
        .map((x) => ` co-${x}`)
        .join("")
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
      if (kind === "example") {
        const at = body.findIndex((tok) => tok.level === level + 1 && tok.type === "heading_open")
        if (at >= 0) {
          const sol = (type, tag, nesting) => new state.Token(type, tag, nesting)
          body.splice(at, 1, sol("co_sol_open", "details", 1), sol("co_solhead_open", "summary", 1))
          body.splice(at + 3, 1, sol("co_solhead_close", "summary", -1))
          body.push(sol("co_sol_close", "details", -1))
        }
      }
      const tag = kind === "q" ? "details" : "div"
      const title = new state.Token("inline", "", 0)
      title.content = m[3].trim() || labels[kind] || kind
      title.map = t[i].map
      title.children = []
      const tok = (type, tag, nesting) => Object.assign(new state.Token(type, tag, nesting), { info: kind, meta: extra })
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
  r.co_open = (t, i) => `<${t[i].tag} class="co co-${t[i].info}${t[i].meta}">\n`
  r.co_close = (t, i) => `</${t[i].tag}>\n`
  r.co_head_open = (t, i) => `<${t[i].tag} class="co-head"><span>`
  r.co_head_close = (t, i) => `</span></${t[i].tag}>\n`
  r.co_body_open = (t, i) => `<div class="co-body${grids.has(t[i].info) ? " co-grid" : ""}">\n`
  r.co_body_close = () => "</div>\n"
  r.co_cell_open = () => '<section class="co-cell">\n'
  r.co_cell_close = () => "</section>\n"
  r.co_cellhead_open = () => '<div class="co-cellhead">'
  r.co_cellhead_close = () => "</div>\n"
  r.co_sol_open = () => '<details class="co-sol">\n'
  r.co_sol_close = () => "</details>\n"
  r.co_solhead_open = () => "<summary>"
  r.co_solhead_close = () => "</summary>\n"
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
  .use(markdownitTaskLists, { enabled: true, label: true })
  .use(callouts)
  .use(inline)
  .use(fences)
  .use(live)
  .use((md) =>
    md.core.ruler.push("rank", (state) => {
      const open = state.tokens.filter((t) => t.type === "heading_open")
      const shift = Math.max(Math.min(...open.map((t) => Number(t.tag[1]))) - 2, 0)
      for (const t of open) t.attrSet("data-rank", Number(t.tag[1]) - shift)
    }),
  )
