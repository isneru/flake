import { md } from "./md.js"
import { draw as render, reveal, terms } from "./visual.js"
const src = document.getElementById("src")
src.parentElement.innerHTML = md.render(src.textContent)
const toc = document.getElementById("toc")
const outline = toc.querySelector("details")
const headings = [...document.querySelectorAll("article :is(h1, h2, h3, h4, h5)")]
if (headings.length > 1) {
  const top = Math.min(...headings.map((h) => Number(h.tagName[1])))
  const links = headings.map((h) => {
    const base =
      h.textContent
        .trim()
        .toLowerCase()
        .replace(/[^\p{L}\p{N}]+/gu, "-")
        .replace(/^-|-$/g, "") || "section"
    let id = base
    for (let n = 2; document.getElementById(id); n++) id = `${base}-${n}`
    h.id = id
    const a = document.createElement("a")
    a.href = `#${encodeURIComponent(id)}`
    a.textContent = h.textContent
    a.style.setProperty("--depth", Number(h.tagName[1]) - top)
    return a
  })
  outline.append(...links)
  toc.hidden = false
  const narrow = matchMedia("(max-width: 80rem)")
  const fit = () => (outline.open = !narrow.matches)
  narrow.addEventListener("change", fit)
  fit()
  outline.firstElementChild.addEventListener("click", (e) => narrow.matches || e.preventDefault())
  outline.addEventListener("click", (e) => narrow.matches && e.target.closest("a") && (outline.open = false))
  let current = -1
  const follow = () => {
    const box = toc.getBoundingClientRect()
    const row = links[current].getBoundingClientRect()
    const head = narrow.matches ? outline.firstElementChild.offsetHeight : 0
    if (row.top < box.top + head) toc.scrollTop -= box.top + head - row.top
    else if (row.bottom > box.bottom) toc.scrollTop += row.bottom - box.bottom
  }
  const spy = () => {
    const end = innerHeight + scrollY >= document.documentElement.scrollHeight - 2
    const i = Math.max(end ? headings.length - 1 : headings.findLastIndex((h) => h.getBoundingClientRect().top <= 40), 0)
    if (i === current) return
    current = i
    for (const [j, a] of links.entries()) {
      if (j === i) a.setAttribute("aria-current", "location")
      else a.removeAttribute("aria-current")
    }
    if (outline.open) follow()
  }
  outline.addEventListener("toggle", () => outline.open && follow())
  addEventListener("scroll", spy, { passive: true })
  spy()
  if (location.hash) document.getElementById(decodeURIComponent(location.hash.slice(1)))?.scrollIntoView()
}
const article = document.querySelector("article")
const course = decodeURIComponent(location.pathname.split("/")[1] || "")
const hues = ["func", "keyword", "string", "number", "type"]
const seed = [...course].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7)
const tone = hues[seed % hues.length]
article.parentElement.style.setProperty("--accent", `var(--${tone})`)
const liveFrame = (src) => {
  const frame = document.createElement("iframe")
  frame.setAttribute("sandbox", "allow-scripts")
  frame.title = "Figura ao vivo"
  frame.src = new URL(src, location.href).href
  frame.addEventListener("load", () => frame.contentWindow?.postMessage({ accent: tone }, "*"))
  return frame
}
const inlines = new Map()
for (const fig of article.querySelectorAll('.live-fig[data-mode="inline"]')) {
  const box = document.createElement("figure")
  box.className = "live-inline"
  const frame = liveFrame(fig.dataset.src)
  box.append(frame)
  fig.replaceWith(box)
  inlines.set(frame, box)
}
addEventListener("message", (e) => {
  for (const [frame] of inlines)
    if (e.source === frame.contentWindow && Number.isFinite(e.data?.liveHeight))
      frame.style.height = `${Math.min(1600, Math.max(160, Math.ceil(e.data.liveHeight)))}px`
})
const fig = article.querySelector(".live-fig")
if (fig) {
  const main = article.closest("main")
  const wrap = document.createElement("div")
  wrap.className = "livewrap"
  const col = document.createElement("div")
  col.className = "livecol"
  col.append(...main.childNodes)
  wrap.append(col)
  main.append(wrap)
  const aside = document.createElement("aside")
  aside.className = "live"
  const frame = liveFrame(fig.dataset.src)
  aside.append(frame)
  wrap.append(aside)
  fig.remove()
  const marks = [...article.querySelectorAll(".live-at")]
  let current
  const follow = () => {
    const line = innerHeight * 0.5
    const mark = marks.findLast((m) => m.getBoundingClientRect().top < line) || marks[0]
    if (!mark || mark === current) return
    current = mark
    try {
      frame.contentWindow?.postMessage({ live: JSON.parse(mark.dataset.state) }, "*")
    } catch {}
  }
  frame.addEventListener("load", () => {
    current = undefined
    follow()
  })
  addEventListener("scroll", follow, { passive: true })
}
const ticks = JSON.parse(localStorage.getItem("isep-ticks") || "{}")
for (const [n, box] of [...article.querySelectorAll("input.task-list-item-checkbox")].entries()) {
  const key = `${location.pathname}#${n}`
  box.checked = !!ticks[key]
  box.addEventListener("change", () => {
    if (box.checked) ticks[key] = 1
    else delete ticks[key]
    localStorage.setItem("isep-ticks", JSON.stringify(ticks))
  })
}
await render(article)
reveal(article)
if (article.querySelector(".cz, .cz-r, .oc")) {
  const test = document.createElement("button")
  test.type = "button"
  test.className = "save test"
  test.textContent = "Test me"
  test.addEventListener("click", () => {
    const on = article.classList.toggle("masked")
    test.textContent = on ? "Show all" : "Test me"
    test.setAttribute("aria-pressed", on)
    for (const el of article.querySelectorAll(".shown")) el.classList.remove("shown")
  })
  document.querySelector("header.top .acts")?.prepend(test)
}
terms(article, md).catch(() => {})

const zoom = document.getElementById("zoom")
const stage = document.getElementById("stage")
const touches = new Map()
let scale = 1
let x = 0
let y = 0
let moved = false
const draw = () => (stage.style.transform = `translate(${x}px, ${y}px) scale(${scale})`)
const zoomAt = (factor, px, py) => {
  const next = Math.min(Math.max(scale * factor, 0.5), 16)
  const cx = px - innerWidth / 2
  const cy = py - innerHeight / 2
  x = cx - ((cx - x) * next) / scale
  y = cy - ((cy - y) * next) / scale
  scale = next
  draw()
}
const reset = () => {
  scale = 1
  x = y = 0
  draw()
}
const show = (node) => {
  const copy = node.cloneNode(true)
  copy.removeAttribute("style")
  copy.removeAttribute("tabindex")
  stage.replaceChildren(copy)
  reset()
  zoom.showModal()
}
for (const node of document.querySelectorAll("article img, article figure.dg svg, article .pl, article .mm")) {
  node.tabIndex = 0
  node.addEventListener("click", () => show(node))
  node.addEventListener("keydown", (e) => e.key === "Enter" && show(node))
}
zoom.addEventListener("wheel", (e) => {
  e.preventDefault()
  zoomAt(Math.exp(-e.deltaY * 0.002), e.clientX, e.clientY)
})
zoom.addEventListener("pointerdown", (e) => {
  if (e.target.closest("menu")) return
  zoom.setPointerCapture(e.pointerId)
  touches.set(e.pointerId, e)
  moved = e.target !== zoom
})
zoom.addEventListener("pointermove", (e) => {
  const last = touches.get(e.pointerId)
  if (!last) return
  if (touches.size === 2) {
    const [other] = [...touches.values()].filter((t) => t.pointerId !== e.pointerId)
    const before = Math.hypot(last.clientX - other.clientX, last.clientY - other.clientY)
    const after = Math.hypot(e.clientX - other.clientX, e.clientY - other.clientY)
    zoomAt(after / before, (e.clientX + other.clientX) / 2, (e.clientY + other.clientY) / 2)
  } else {
    x += e.clientX - last.clientX
    y += e.clientY - last.clientY
    draw()
  }
  moved = true
  touches.set(e.pointerId, e)
})
for (const type of ["pointerup", "pointercancel"]) {
  zoom.addEventListener(type, (e) => {
    const held = touches.delete(e.pointerId)
    if (held && !moved && type === "pointerup") zoom.close()
  })
}
zoom.addEventListener("dblclick", (e) => e.target.closest("menu") || reset())
zoom.addEventListener("keydown", (e) => {
  if (e.key === "+" || e.key === "=") zoomAt(1.25, innerWidth / 2, innerHeight / 2)
  if (e.key === "-") zoomAt(0.8, innerWidth / 2, innerHeight / 2)
  if (e.key === "0") reset()
})
zoom.querySelector("menu").addEventListener("click", (e) => {
  const action = e.target.dataset.zoom
  if (action === "close") zoom.close()
  else if (action === "0") reset()
  else if (action) zoomAt(Number(action), innerWidth / 2, innerHeight / 2)
})
