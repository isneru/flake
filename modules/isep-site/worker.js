const csp =
  "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'"

export default {
  async fetch(request, env) {
    const origin = await Promise.race([
      fetch(request).catch(() => null),
      new Promise((resolve) => setTimeout(resolve, 15000, null)),
    ])
    if (origin && origin.status < 500) return origin
    return offline(request, env)
  },
}

async function asset(request, env, key, conditional = true) {
  const url = new URL(key, request.url)
  const res = await env.ASSETS.fetch(conditional ? new Request(url, request) : url)
  return res.ok || res.status === 304 ? res : null
}

function respond(res, headers) {
  const out = new Response(res.body, res)
  out.headers.set("X-Robots-Tag", "noindex, nofollow")
  out.headers.set("X-Content-Type-Options", "nosniff")
  for (const [k, v] of Object.entries(headers)) out.headers.set(k, v)
  return out
}

function escape(s) {
  return s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)
}

async function missing(request, env, path, status = 404) {
  const note =
    status === 404
      ? `There is nothing at <code>${escape(path)}</code>. Only the current courses, listed on the left, are published; past courses are not.`
      : "This file is too large for the offline copy, which is what you are seeing while the server is off. It comes back when the server does."
  const res = await asset(request, env, "/_missing.html", false)
  if (!res) return new Response(note.replace(/<[^>]+>/g, ""), { status })
  const html = (await res.text()).replace(/<p class="empty">[^]*?<\/p>/, `<p class="empty">${note}</p>`)
  return respond(new Response(html, { status, headers: { "Content-Type": "text/html; charset=utf-8" } }), {
    "Content-Security-Policy": csp,
  })
}

async function offline(request, env) {
  const { pathname: path, searchParams } = new URL(request.url)
  let decoded
  try {
    decoded = decodeURIComponent(path)
  } catch {
    return missing(request, env, path)
  }
  const key = decoded.split("/").map(encodeURIComponent).join("/")
  const download = searchParams.has("download")
  if (path === "/robots.txt") return new Response("User-agent: *\nDisallow: /")
  if (path.startsWith("/.site/")) {
    const res = await asset(request, env, `/_site/${key.slice(7).replace(/^v[0-9a-f]{12}\//, "")}`)
    return res ? respond(res, {}) : missing(request, env, decoded)
  }
  if (path.startsWith("/_") || /\/(\.|node_modules(\/|$))/.test(decoded)) return missing(request, env, decoded)

  if (!path.endsWith("/") && (download || !path.endsWith(".md"))) {
    const res = await asset(request, env, key)
    if (res && download) return respond(res, { "Content-Disposition": "attachment" })
    if (res) return respond(res, /\.pdf$/i.test(path) ? {} : { "Content-Security-Policy": "sandbox allow-scripts" })
    if (await asset(request, env, `/_big${key}`, false)) return missing(request, env, decoded, 503)
    if (download) return missing(request, env, decoded)
  }

  if (!download && /^\/[^/]+\/.+\/index\.md$/.test(path) && (await asset(request, env, key, false)))
    return Response.redirect(new URL(path.replace(/index\.md$/, ""), request.url), 308)
  const page = await asset(request, env, `/_page${key.replace(/\/+$/, "")}/index.html`)
  if (page && !path.endsWith("/") && !path.endsWith(".md"))
    return Response.redirect(new URL(`${path}/${new URL(request.url).search}`, request.url), 308)
  return page ? respond(page, { "Content-Security-Policy": csp }) : missing(request, env, decoded)
}
