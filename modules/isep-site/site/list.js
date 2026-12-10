const root = document.querySelector("main > ul.list")
const here = document.getElementById("here")
const cols = document.querySelector("main > .cols")

const fold = (text) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()
const name = (li) => li.querySelector(":scope > .name")
const sub = (li) => li.querySelector(":scope > ul")

const saved = "isep-sort"
let sort = { key: "name", dir: 1 }
try {
  sort = { ...sort, ...JSON.parse(localStorage.getItem(saved)) }
} catch {}
const value = (li, key) => (key === "name" ? +li.dataset.i : +(li.dataset[key] ?? -1))
const order = (ul) => {
  const rows = [...ul.children].sort(
    (a, b) =>
      b.classList.contains("dir") - a.classList.contains("dir") ||
      sort.dir * (value(a, sort.key) - value(b, sort.key)) ||
      value(a, "name") - value(b, "name"),
  )
  ul.append(...rows)
}
const prepare = (ul) => {
  ;[...ul.children].forEach((li, i) => (li.dataset.i = i))
  order(ul)
}
const paint = () => {
  for (const b of cols.querySelectorAll("button")) {
    const on = b.dataset.sort === sort.key
    b.setAttribute("aria-pressed", on)
    if (on) b.dataset.dir = sort.dir
    else delete b.dataset.dir
  }
}

const none = document.createElement("p")
none.className = "empty"
none.textContent = "Nothing in this folder matches."
none.hidden = true
const filter = () => {
  const q = fold(here.value.trim())
  const walk = (ul) => {
    let any = false
    for (const li of ul.children) {
      const inner = sub(li)
      const deep = inner && !inner.hidden ? walk(inner) : false
      const own = !q || fold(name(li).textContent).includes(q)
      if (own && inner) for (const c of inner.querySelectorAll("li")) c.hidden = false
      li.hidden = !own && !deep
      any ||= !li.hidden
    }
    return any
  }
  none.hidden = walk(root)
}

const depth = (li) => +(li.parentElement.style.getPropertyValue("--depth") || 0)
const toggle = async (li, open = !li.classList.contains("open")) => {
  let list = sub(li)
  if (open && !list) {
    if (li.classList.contains("busy")) return
    li.classList.add("busy")
    try {
      const res = await fetch(name(li).href)
      if (!res.ok) return
      const page = new DOMParser().parseFromString(await res.text(), "text/html")
      list = document.createElement("ul")
      list.className = "list"
      list.style.setProperty("--depth", depth(li) + 1)
      list.append(...page.querySelector("main > ul.list").children)
      prepare(list)
      li.append(list)
    } catch {
      return
    } finally {
      li.classList.remove("busy")
    }
  }
  if (!list) return
  list.hidden = !open
  li.classList.toggle("open", open)
  li.querySelector(":scope > .twist").setAttribute("aria-expanded", open)
  if (here.value) filter()
}

const visible = () => [...root.querySelectorAll(".name")].filter((a) => a.offsetParent)
const go = (a) => a?.focus()
const up = () => {
  const crumbs = document.querySelectorAll(".path a")
  if (crumbs.length > 1) location.href = crumbs[crumbs.length - 2].href
}
const keys = (e) => {
  if (e.ctrlKey || e.metaKey || e.altKey) return
  if (e.target === here) {
    if (e.key === "Escape") {
      here.value = ""
      filter()
      here.blur()
    } else if (e.key === "Enter" || e.key === "ArrowDown") {
      e.preventDefault()
      go(visible()[0])
    }
    return
  }
  if (e.target.matches("input, textarea, select, summary, [contenteditable]")) return
  const active = document.activeElement
  const inList = root.contains(active)
  if (!inList && active !== document.body && !/^[jkgGuh]$/.test(e.key)) return
  const all = visible()
  const li = inList ? active.closest("li") : null
  const i = li ? all.indexOf(name(li)) : -1
  const dir = li?.classList.contains("dir")
  const open = li?.classList.contains("open")
  switch (e.key) {
    case "j":
    case "ArrowDown":
      go(all[Math.min(i + 1, all.length - 1)])
      break
    case "k":
    case "ArrowUp":
      go(all[Math.max(i - 1, 0)])
      break
    case "g":
    case "Home":
      go(all[0])
      break
    case "G":
    case "End":
      go(all.at(-1))
      break
    case "l":
    case "ArrowRight":
      if (!dir) return
      if (open) go(name(sub(li).querySelector("li:not([hidden])") ?? li))
      else toggle(li, true)
      break
    case "h":
    case "ArrowLeft":
      if (!li) return
      if (open) toggle(li, false)
      else go(name(li.parentElement.closest("li") ?? li))
      break
    case " ":
      if (!dir) return
      toggle(li)
      break
    case "u":
    case "Backspace":
      up()
      break
    default:
      return
  }
  e.preventDefault()
}

if (new URLSearchParams(location.search).has("review")) here?.remove()
else if (root) {
  prepare(root)
  paint()
  cols.hidden = !root.children.length
  here.hidden = !root.children.length
  root.after(none)
  cols.addEventListener("click", (e) => {
    const key = e.target.closest("button")?.dataset.sort
    if (!key) return
    sort = key === sort.key ? { key, dir: -sort.dir } : { key, dir: key === "name" ? 1 : -1 }
    localStorage.setItem(saved, JSON.stringify(sort))
    paint()
    order(root)
    for (const ul of root.querySelectorAll("ul")) order(ul)
  })
  root.addEventListener("click", (e) => {
    const twist = e.target.closest("button.twist")
    if (twist) toggle(twist.parentElement)
  })
  here.addEventListener("input", filter)
  addEventListener("keydown", keys)
}
