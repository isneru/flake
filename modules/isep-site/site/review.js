if (new URLSearchParams(location.search).has("review")) {
  const main = document.querySelector("main")
  const head = main.querySelector(".top")
  head.querySelector(".review").remove()
  const view = document.createElement("section")
  view.id = "review"
  main.replaceChildren(head, view)
  const say = (text) => {
    const p = document.createElement("p")
    p.className = "empty"
    p.textContent = text
    return p
  }
  view.append(say("Loading questions…"))

  const load = (src) =>
    new Promise((ok, fail) => {
      const s = document.createElement("script")
      s.src = src
      s.onload = ok
      s.onerror = fail
      document.head.append(s)
    })
  const css = document.createElement("link")
  css.rel = "stylesheet"
  css.href = "/.site/lib/katex/katex.min.css"
  document.head.append(css)
  for (const f of [
    "markdown-it.min.js",
    "markdown-it-footnote.min.js",
    "markdown-it-task-lists.min.js",
    "katex/katex.min.js",
    "texmath.js",
    "highlight.min.js",
  ])
    await load(`/.site/lib/${f}`)
  const { md } = await import("./md.js")
  const { draw, reveal } = await import("./visual.js")
  const diagramLangs = /^language-(mermaid|plantuml|puml|dot|graphviz|typst)$/

  const here = decodeURIComponent(location.pathname)
  const notes = [...document.querySelectorAll("#tree a[data-note]")].filter((a) =>
    decodeURIComponent(a.dataset.note).startsWith(here),
  )
  const found = await Promise.all(
    notes.map(async (a) => {
      const href = a.dataset.note
      const res = await fetch(`${href}?download`)
      if (!res.ok) return []
      const text = (await res.text()).replace(/^---\r?\n[^]*?\r?\n---\r?\n/, "")
      const box = document.createElement("div")
      box.innerHTML = md.render(text)
      const base = new URL(href, location.origin)
      for (const [sel, attr] of [
        ["img[src]", "src"],
        ["a[href]", "href"],
      ])
        for (const el of box.querySelectorAll(sel)) {
          const v = el.getAttribute(attr)
          if (!/^(\/|#|[a-z]+:)/i.test(v)) el.setAttribute(attr, new URL(v, base).pathname)
        }
      const page = href.replace(/index\.md$/i, "")
      const name = decodeURIComponent(page).slice(here.length).replace(/\/$/, "")
      const heads = [...box.querySelectorAll("h1, h2, h3, h4")]
      const context = (el) =>
        heads.filter((h) => h.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING).at(-1)?.textContent.trim() ?? ""
      const out = [...box.querySelectorAll("details.co-q")].map((d) => ({
        key: d.querySelector(":scope > summary").textContent.trim(),
        q: d.querySelector(":scope > summary").innerHTML,
        a: d.querySelector(":scope > .co-body").innerHTML,
        text: d.querySelector(":scope > summary").textContent.trim(),
        href: page,
        name,
      }))
      const cloze = (el, key, html) =>
        out.push({ cloze: true, key, q: html, text: el.textContent.trim().slice(0, 140), context: context(el), href: page, name })
      const blocks = new Set()
      for (const cz of box.querySelectorAll(".cz")) {
        if (cz.closest("details.co-q")) continue
        blocks.add(cz.closest(".mm, li, p, tr, .co-cell") || cz.parentElement)
      }
      for (const b of blocks) {
        const html = b.matches("li") ? `<ul>${b.outerHTML}</ul>` : b.matches("tr") ? `<table>${b.outerHTML}</table>` : b.outerHTML
        cloze(b, `cz:${b.textContent.trim()}`, html)
      }
      for (const code of box.querySelectorAll("pre > code")) {
        if (diagramLangs.test(code.className) && code.textContent.includes("{?"))
          cloze(code, `cz:${code.textContent}`, code.parentElement.outerHTML)
      }
      await Promise.all(
        [...box.querySelectorAll("img[src$='.svg' i]")].map(async (img) => {
          const res = await fetch(img.getAttribute("src")).catch(() => null)
          if (res?.ok && (await res.text()).toLowerCase().includes("#ffc9c9"))
            cloze(img, `oc:${img.getAttribute("src")}`, `<p>${img.outerHTML}</p>`)
        }),
      )
      return out
    }),
  )
  const cards = found.flat()

  const KEY = "isep-review"
  const DAY = 864e5
  const gaps = [1, 3, 7, 14, 30, 60, 120]
  let store = {}
  try {
    store = JSON.parse(localStorage.getItem(KEY)) || {}
  } catch {}
  const save = () => {
    try {
      localStorage.setItem(KEY, JSON.stringify(store))
    } catch {}
  }
  const days = (n) => (n < 1 ? "today" : n === 1 ? "1 day" : `${n} days`)
  const plan = (card, grade) => {
    const box = store[card.key]?.box ?? 0
    if (grade === 0) return { box: 0, wait: 0 }
    if (grade === 1) return { box, wait: Math.max(1, Math.round(gaps[box] / 2)) }
    const next = Math.min(box + 1, gaps.length - 1)
    return { box: next, wait: gaps[next] }
  }

  const start = (queue, practise) => {
    const total = queue.length
    const next = () => {
      view.replaceChildren()
      if (!queue.length) return finish(practise)
      const card = queue[0]
      const meta = document.createElement("div")
      meta.className = "rv-meta"
      const left = document.createElement("span")
      left.textContent = `${queue.length} left${practise ? ", practising (not scheduled)" : ""}`
      const src = document.createElement("a")
      src.href = card.href
      src.textContent = card.context ? `${card.name}, ${card.context}` : card.name
      meta.append(left, src)
      const bar = document.createElement("div")
      bar.className = "rv-bar"
      const fill = document.createElement("i")
      fill.style.width = `${(100 * (total - queue.length)) / total}%`
      bar.append(fill)
      const box = document.createElement("div")
      box.className = "rv-card"
      const q = document.createElement("div")
      q.className = card.cloze ? "rv-q rv-cloze masked" : "rv-q"
      q.innerHTML = card.q
      const a = document.createElement("div")
      a.className = "rv-a"
      if (!card.cloze) a.innerHTML = card.a
      a.hidden = true
      box.append(q, a)
      const acts = document.createElement("div")
      acts.className = "rv-acts"
      const button = (label, key, run) => {
        const b = document.createElement("button")
        b.type = "button"
        b.textContent = label
        const k = document.createElement("small")
        k.textContent = key
        b.append(k)
        b.addEventListener("click", run)
        return b
      }
      const grade = (g) => {
        queue.shift()
        if (g === 0) queue.splice(Math.min(3, queue.length), 0, card)
        else if (!practise) {
          const { box, wait } = plan(card, g)
          store[card.key] = { box, due: Date.now() + wait * DAY }
          save()
        }
        next()
      }
      const uncover = () => {
        a.hidden = !!card.cloze
        q.classList.remove("masked")
        const grades = [
          ["Again", 0],
          ["Hard", 1],
          ["Good", 2],
        ].map(([label, g]) => {
          const b = button(
            practise || g === 0 ? label : `${label}, ${days(plan(card, g).wait)}`,
            String(g + 1),
            () => grade(g),
          )
          b.dataset.grade = g
          return b
        })
        acts.replaceChildren(...grades)
        keys = (e) => {
          const g = ["1", "2", "3"].indexOf(e.key)
          if (g >= 0) grade(g)
        }
      }
      const show = button("Show answer", "space", uncover)
      show.className = "main"
      acts.append(show)
      keys = (e) => {
        if (e.key === " " || e.key === "Enter") {
          e.preventDefault()
          uncover()
        }
      }
      view.append(meta, bar, box, acts)
      draw(box)
    }
    next()
  }

  let keys = () => {}
  addEventListener("keydown", (e) => {
    if (e.target.matches("input, textarea") || e.ctrlKey || e.metaKey || e.altKey) return
    keys(e)
  })

  const finish = (practised) => {
    keys = () => {}
    view.replaceChildren()
    if (!cards.length) {
      view.append(say("There are no questions in this folder yet. A note adds one with a > [!q] block."))
      return
    }
    const now = Date.now()
    const due = cards.filter((c) => !store[c.key] || store[c.key].due <= now)
    const seen = cards.filter((c) => store[c.key])
    const soonest = Math.min(...seen.map((c) => store[c.key].due))
    let text = `${cards.length} questions here, ${due.length} due now.`
    if (!due.length && Number.isFinite(soonest)) text += ` The next one is due in ${days(Math.ceil((soonest - now) / DAY))}.`
    if (practised) text = `Practice finished. ${text}`
    view.append(say(text))
    const acts = document.createElement("div")
    acts.className = "rv-acts"
    const add = (label, run, main) => {
      const b = document.createElement("button")
      b.type = "button"
      b.textContent = label
      if (main) b.className = "main"
      b.addEventListener("click", run)
      acts.append(b)
    }
    if (due.length) add(`Review ${due.length} due`, () => start(order(due), false), true)
    add(`Practise all ${cards.length}`, () => start(shuffle([...cards]), true), !due.length)
    view.append(acts, heat(now))
  }
  const state = (c, now) => {
    const s = store[c.key]
    if (!s) return "new"
    if (s.due <= now) return "due"
    return s.box >= 3 ? "known" : "learning"
  }
  const heat = (now) => {
    const wrap = document.createElement("section")
    wrap.className = "rv-heat"
    const legend = document.createElement("p")
    legend.className = "rv-legend"
    for (const [k, label] of [
      ["new", "not seen"],
      ["due", "due"],
      ["learning", "learning"],
      ["known", "known (two weeks or more)"],
    ]) {
      const i = document.createElement("span")
      i.className = `rv-${k}`
      i.textContent = label
      legend.append(i)
    }
    wrap.append(legend)
    const groups = new Map()
    for (const c of cards) groups.set(c.name, [...(groups.get(c.name) || []), c])
    for (const [name, list] of [...groups].sort((x, y) => x[0].localeCompare(y[0]))) {
      const row = document.createElement("div")
      row.className = "rv-row"
      const link = document.createElement("a")
      link.href = list[0].href
      link.textContent = name
      const known = list.filter((c) => state(c, now) === "known").length
      const pct = document.createElement("span")
      pct.className = "rv-pct"
      pct.textContent = `${Math.round((100 * known) / list.length)}%`
      const cells = document.createElement("div")
      cells.className = "rv-cells"
      for (const c of list) {
        const i = document.createElement("i")
        i.className = `rv-${state(c, now)}`
        i.title = c.text
        cells.append(i)
      }
      row.append(link, pct, cells)
      wrap.append(row)
    }
    return wrap
  }
  const order = (list) =>
    [...list].sort((x, y) => (store[x.key]?.due ?? Number.MAX_SAFE_INTEGER) - (store[y.key]?.due ?? Number.MAX_SAFE_INTEGER))
  const shuffle = (list) => {
    for (let i = list.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1))
      ;[list[i], list[j]] = [list[j], list[i]]
    }
    return list
  }

  reveal(view)
  finish(false)
}
