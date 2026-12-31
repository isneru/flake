const OCCLUDE = "#ffc9c9"
const kinds = { mermaid: "mermaid", plantuml: "plantuml", puml: "plantuml", dot: "dot", graphviz: "dot", typst: "typst", sketch: "sketch" }
const SCALE = { typst: 4 / 3, sketch: 5 / 3 }
const SVGNS = "http://www.w3.org/2000/svg"

const strip = (src) => {
  const terms = []
  const text = src.replace(/\{\?([^]+?)\?\}/g, (_, t) => {
    terms.push(t.trim())
    return t
  })
  return { text, terms }
}

const hex = async (text) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("")

const normalise = (text) =>
  text
    .replaceAll("{?", "")
    .replaceAll("?}", "")
    .split("\n")
    .map((line) => line.replace(/^[ \t>]*/, "").replace(/[ \t]+$/, ""))
    .join("\n")
    .trim()

let theme
const server = async (kind, text, fig) => {
  theme ??= fetch("/.site/theme.css").then((r) => r.text())
  const key = await hex(`${kind}\0${await theme}\0${normalise(text)}`)
  for (let wait = 0; wait < 120; wait += 2) {
    const res = await fetch(`/.site/render/${key}.svg`, { cache: "no-store" })
    if (res.ok) return res.text()
    if (res.status !== 404) throw new Error(`${res.status}`)
    fig.dataset.wait = ""
    await new Promise((r) => setTimeout(r, 2000))
  }
  throw new Error("not drawn yet")
}

const clean = (markup) => {
  const doc = new DOMParser().parseFromString(markup, "image/svg+xml")
  const svg = doc.documentElement
  if (svg.nodeName !== "svg") throw new Error("the renderer did not return an SVG")
  for (const bad of svg.querySelectorAll("script, iframe, object, embed")) bad.remove()
  for (const el of [svg, ...svg.querySelectorAll("*")])
    for (const a of [...el.attributes])
      if (/^on/i.test(a.name) || (/href$/i.test(a.name) && /^\s*javascript:/i.test(a.value))) el.removeAttribute(a.name)
  return document.importNode(svg, true)
}

const fit = (svg, scale = 1) => {
  const box = svg.viewBox?.baseVal
  const width = (box?.width || parseFloat(svg.getAttribute("width")) || 0) * scale
  svg.removeAttribute("height")
  svg.setAttribute("width", "100%")
  svg.style.cssText = width ? `max-width: ${width}px; height: auto;` : "height: auto;"
}

const leaves = (root) =>
  [...root.querySelectorAll("text, tspan, span, p, div, li, td")].filter(
    (e) => !e.querySelector("text, tspan, span, p, div") && e.textContent.trim(),
  )

const mark = (svg, terms) => {
  let n = 0
  for (const term of terms) {
    for (const el of leaves(svg)) {
      if (!el.textContent.includes(term)) continue
      n++
      if (el instanceof SVGElement) {
        const text = el.closest("text") || el
        if (text.classList.contains("cz-t")) continue
        const b = text.getBBox()
        const r = document.createElementNS(SVGNS, "rect")
        r.setAttribute("class", "cz-r")
        for (const [k, v] of Object.entries({ x: b.x - 3, y: b.y - 2, width: b.width + 6, height: b.height + 4, rx: 3 }))
          r.setAttribute(k, v)
        text.classList.add("cz-t")
        text.before(r)
      } else el.classList.add("cz")
    }
  }
  return n
}

let mermaidLib
const mermaid = async () => {
  if (mermaidLib) return mermaidLib
  const { default: lib } = await import("/.site/lib/mermaid/mermaid.esm.min.mjs")
  const css = getComputedStyle(document.documentElement)
  const v = (name) => css.getPropertyValue(name).trim()
  lib.initialize({
    startOnLoad: false,
    theme: "base",
    themeVariables: {
      darkMode: v("color-scheme") === "dark",
      fontFamily: `${v("--sans")}, sans-serif`,
      background: v("--bg"),
      primaryColor: v("--raise"),
      primaryTextColor: v("--fg"),
      primaryBorderColor: v("--muted"),
      secondaryColor: v("--side"),
      tertiaryColor: v("--side"),
      lineColor: v("--muted"),
      textColor: v("--fg"),
    },
  })
  await document.fonts.ready
  return (mermaidLib = lib)
}

const occlude = async (img) => {
  const res = await fetch(img.src)
  if (!res.ok) return
  const markup = await res.text()
  if (!markup.toLowerCase().includes(OCCLUDE)) return
  const svg = clean(markup)
  let n = 0
  for (const el of svg.querySelectorAll("*")) {
    const paint = `${el.getAttribute("fill")} ${el.getAttribute("stroke")} ${el.getAttribute("style")}`.toLowerCase()
    if (paint.includes(OCCLUDE)) {
      el.classList.add("oc")
      n++
    }
  }
  const fig = document.createElement("figure")
  fig.className = "dg dg-oc"
  fig.dataset.cz = n
  fit(svg)
  svg.setAttribute("aria-label", img.alt || "")
  fig.append(svg)
  img.replaceWith(fig)
}

export const draw = async (root) => {
  const jobs = []
  for (const code of root.querySelectorAll("pre > code[class*='language-']")) {
    const lang = code.className.match(/language-([\w-]+)/)?.[1]
    const kind = kinds[lang]
    if (!kind) continue
    const { text, terms } = strip(code.textContent)
    const fig = document.createElement("figure")
    fig.className = `dg dg-${kind}`
    code.closest("pre").replaceWith(fig)
    jobs.push({ fig, kind, text, terms, src: code.textContent })
  }
  const failed = (job, why) => {
    const pre = document.createElement("pre")
    pre.className = "dg-err"
    pre.textContent = `${why}\n\n${job.src}`
    job.fig.replaceChildren(pre)
  }
  const merm = jobs.filter((j) => j.kind === "mermaid")
  if (merm.length) {
    const lib = await mermaid()
    for (const j of merm) {
      const pre = document.createElement("pre")
      pre.className = "mermaid"
      pre.textContent = j.text
      j.fig.append(pre)
    }
    await lib.run({ nodes: merm.map((j) => j.fig.firstChild), suppressErrors: true })
  }
  await Promise.all(
    jobs
      .filter((j) => j.kind !== "mermaid")
      .map(async (j) => {
        try {
          const svg = clean(await server(j.kind, j.text, j.fig))
          delete j.fig.dataset.wait
          fit(svg, SCALE[j.kind] ?? 1)
          j.fig.append(svg)
        } catch (e) {
          failed(j, `This ${j.kind} diagram could not be drawn (${e.message}).`)
        }
      }),
  )
  for (const j of jobs) {
    const svg = j.fig.querySelector("svg")
    if (svg && j.terms.length) j.fig.dataset.cz = mark(svg, j.terms)
  }
  await Promise.all([...root.querySelectorAll("img[src$='.svg' i]")].map((img) => occlude(img).catch(() => {})))
}

export const reveal = (root) =>
  root.addEventListener("click", (e) => {
    const hit = e.target.closest(".masked .cz, .masked .cz-r, .masked .oc")
    if (!hit) return
    e.stopPropagation()
    hit.classList.toggle("shown")
    if (hit.classList.contains("cz-r")) hit.nextElementSibling?.classList.toggle("shown")
  }, true)

const termOf = (title) => {
  const t = title.replace(/\s*\(.*$/, "").split(/[:,]/)[0].trim()
  return t.length > 1 && t.split(/\s+/).length <= 4 ? t : null
}

const parseDefs = (text, href) => {
  const out = []
  const lines = text.split("\n")
  for (let i = 0; i < lines.length; i++) {
    const m = lines[i].match(/^\s*>\s*\[!def\][+-]?[ \t]*(.*)$/i)
    if (!m) continue
    const body = []
    for (i++; i < lines.length && /^\s*>/.test(lines[i]); i++) body.push(lines[i].replace(/^\s*>\s?/, ""))
    i--
    const term = termOf(m[1])
    if (term) out.push({ term, title: m[1].trim(), body: body.join("\n"), href })
  }
  return out
}

export const terms = async (article, md) => {
  const course = decodeURIComponent(location.pathname).split("/")[1]
  if (!course) return
  const KEY = `isep-terms:${course}`
  let cached
  try {
    cached = JSON.parse(sessionStorage.getItem(KEY))
  } catch {}
  let defs = cached && Date.now() - cached.at < 6e5 ? cached.defs : null
  if (!defs) {
    const links = [...document.querySelectorAll("#tree a[data-note]")]
      .map((a) => a.dataset.note)
      .filter((h) => decodeURIComponent(h).startsWith(`/${course}/`) && !/\/(claude|deadlines)\//.test(decodeURIComponent(h)))
    const found = await Promise.all(
      links.map(async (href) => {
        const res = await fetch(`${href}?download`)
        return res.ok ? parseDefs(await res.text(), href.replace(/\/index\.md$/i, "/")) : []
      }),
    )
    defs = found.flat()
    try {
      sessionStorage.setItem(KEY, JSON.stringify({ at: Date.now(), defs }))
    } catch {}
  }
  if (!defs.length) return
  const byTerm = new Map()
  for (const d of defs) if (!byTerm.has(d.term.toLowerCase())) byTerm.set(d.term.toLowerCase(), d)
  const list = [...byTerm.values()].sort((a, b) => b.term.length - a.term.length)
  const pattern = new RegExp(
    `(?<![\\p{L}\\p{N}])(${list.map((d) => d.term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})(?![\\p{L}\\p{N}])`,
    "giu",
  )
  const skip = "pre, code, a, h1, h2, h3, h4, h5, h6, .katex, svg, figure, summary, .co-def, .co-head, .co-cellhead, .term, .mm, mark"
  let section = 0
  const used = new Set()
  const walker = document.createTreeWalker(article, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
    acceptNode: (n) => {
      if (n.nodeType === 1) {
        if (/^H[23]$/.test(n.tagName)) section++
        return n.matches(skip) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_SKIP
      }
      return NodeFilter.FILTER_ACCEPT
    },
  })
  const hits = []
  for (let n = walker.nextNode(); n; n = walker.nextNode()) {
    pattern.lastIndex = 0
    for (const m of n.textContent.matchAll(pattern)) {
      const d = byTerm.get(m[1].toLowerCase())
      const exact = d.term === d.term.toUpperCase() ? m[1] === d.term : true
      const tag = `${section}:${d.term}`
      if (!exact || used.has(tag)) continue
      used.add(tag)
      hits.push({ node: n, at: m.index, len: m[1].length, d })
    }
  }
  for (const h of hits.reverse()) {
    const range = document.createRange()
    range.setStart(h.node, h.at)
    range.setEnd(h.node, h.at + h.len)
    const span = document.createElement("span")
    span.className = "term"
    span.tabIndex = 0
    span.dataset.term = h.d.term
    range.surroundContents(span)
  }
  const card = document.createElement("div")
  card.id = "termcard"
  card.hidden = true
  document.body.append(card)
  let hide
  const show = (span) => {
    clearTimeout(hide)
    const d = byTerm.get(span.dataset.term.toLowerCase())
    const here = d.href === location.pathname
    card.innerHTML = `<div class="co co-def"><div class="co-head"><span>${md.renderInline(d.title)}</span></div><div class="co-body">${md.render(d.body)}</div></div>${here ? "" : `<a href="${d.href}">${decodeURIComponent(d.href.split("/").filter(Boolean).pop())}</a>`}`
    card.hidden = false
    const r = span.getBoundingClientRect()
    const w = Math.min(420, innerWidth - 16)
    card.style.width = `${w}px`
    card.style.left = `${Math.min(Math.max(8, r.left + scrollX), scrollX + innerWidth - w - 8)}px`
    const below = r.bottom + 8 + card.offsetHeight < innerHeight
    card.style.top = `${(below ? r.bottom + 8 : r.top - 8 - card.offsetHeight) + scrollY}px`
  }
  const later = () => (hide = setTimeout(() => (card.hidden = true), 250))
  article.addEventListener("mouseover", (e) => e.target.closest(".term") && show(e.target.closest(".term")))
  article.addEventListener("mouseout", (e) => e.target.closest(".term") && later())
  article.addEventListener("focusin", (e) => e.target.closest(".term") && show(e.target.closest(".term")))
  article.addEventListener("focusout", (e) => e.target.closest(".term") && later())
  card.addEventListener("mouseover", () => clearTimeout(hide))
  card.addEventListener("mouseout", later)
}
