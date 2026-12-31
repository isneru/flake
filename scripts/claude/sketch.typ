// Hand-drawn diagrams, one piece per line, x to the right and y down, on any canvas size
// (about 1200 wide fills the column):
//
//   box id x,y Text          oval id x,y Text          centred on the point, sized to the text
//   dot id x,y Text          a small circle with its name below
//   a -> b: label            a --> b (dashed)          a -- b (no head)
//   line x,y x,y ...         arrow x,y x,y             curve x,y x,y ...
//   rect x,y width,height    circle x,y radius         text x,y Text
//
// Options after " | ": a colour, filled, dashed, a text size, left or right (for text).
// $math$ is Typst math, \n breaks a line, // starts a comment.

#let unit = 0.35pt
#let reach = 11

#let noise(seed, i) = {
  let v = calc.sin((seed * 12.9898 + i * 78.233) * 1rad) * 43758.5453
  (v - calc.floor(v)) * 2 - 1
}

#let ring(x, y, a, b) = range(39).map(i => {
  let t = (i * 10deg) - 115deg
  (x + a * calc.cos(t), y + b * calc.sin(t))
})

#let frame(x, y, w, h, round) = {
  let r = calc.min(round, w / 2, h / 2)
  let corners = ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180))
  let out = ((x + r, y),)
  for (cx, cy, from) in corners {
    for k in range(5) {
      let t = (from + k * 22.5) * 1deg
      out.push((cx + r * calc.cos(t), cy + r * calc.sin(t)))
    }
  }
  out + (out.first(),)
}

#let far(a, b) = calc.sqrt(calc.pow(b.at(0) - a.at(0), 2) + calc.pow(b.at(1) - a.at(1), 2))

// The slight wobble of a line drawn by hand.
#let wobble(all, seed, closed) = {
  let out = (all.first(),)
  let n = 0
  for (a, b) in all.zip(all.slice(1)) {
    let d = calc.max(far(a, b), 0.001)
    let bow = noise(seed, n) * calc.min(5, d * 0.012)
    let steps = calc.max(1, int(calc.round(d / 26)))
    for k in range(1, steps + 1) {
      n += 1
      let f = k / steps
      let off = if k < steps {
        bow * calc.sin(f * 180deg) + noise(seed, n) * calc.min(0.7, d * 0.03)
      } else if closed { noise(seed, n) * calc.min(0.8, d * 0.05) } else { 0 }
      out.push((
        a.at(0) + (b.at(0) - a.at(0)) * f - (b.at(1) - a.at(1)) / d * off,
        a.at(1) + (b.at(1) - a.at(1)) * f + (b.at(0) - a.at(0)) / d * off,
      ))
    }
  }
  out
}

// From the edge of one box to the edge of the other, kept to its right so that a pair
// going both ways stays apart.
#let link(a, b) = {
  let d = far((a.x, a.y), (b.x, b.y))
  if d == 0 { return () }
  let (ux, uy) = ((b.x - a.x) / d, (b.y - a.y) / d)
  let reach = if a.dot or b.dot { 0 } else { reach }
  let (ox, oy) = (-uy * reach, ux * reach)
  let edge(r, way) = {
    let (x, y, w, h) = (ux * way, uy * way, r.w / 2, r.h / 2)
    if r.oval {
      let qa = calc.pow(x / w, 2) + calc.pow(y / h, 2)
      let qb = x * ox / (w * w) + y * oy / (h * h)
      let qc = calc.pow(ox / w, 2) + calc.pow(oy / h, 2) - 1
      return (calc.sqrt(calc.max(0, qb * qb - qa * qc)) - qb) / qa + if r.dot { 1 } else { 8 }
    }
    let side(v, half, o) = if calc.abs(v) < 0.0001 { 1e9 } else { ((if v > 0 { half } else { -half }) - o) / v }
    calc.min(side(x, w, ox), side(y, h, oy)) + 8
  }
  let at(t) = (a.x + ux * t + ox, a.y + uy * t + oy)
  let (start, stop) = (edge(a, 1), d - edge(b, -1))
  if stop > start { (at(start), at(stop)) } else { () }
}

// Words, with Typst math between dollar signs and \n for a new line.
#let words(raw, size, ink, most) = {
  let body = raw.split("\\n").map(line => line.split("$").enumerate().map(((i, part)) => {
    if calc.odd(i) { eval(part, mode: "math") } else { text(part) }
  }).join()).join(linebreak())
  let set-in = text(size: size * unit, fill: ink, body)
  let free = measure(set-in)
  let (w, it) = if free.width > most * unit {
    (most * unit, block(width: most * unit, align(center, par(leading: 0.4em, set-in))))
  } else { (free.width, align(center, set-in)) }
  (it: block(width: w, it), w: w / unit, h: measure(it, width: w).height / unit)
}

#let draw(source, inks) = context {
  let boxes = (:)
  let pieces = ()
  let points(s) = s.trim().split(regex("\s+")).map(p => p.split(",").map(float))
  for (n, raw) in source.split("\n").enumerate(start: 1) {
    let line = raw.trim()
    if line == "" or line.starts-with("//") { continue }
    let cut = line.split(" | ")
    let marks = if cut.len() > 1 { cut.pop().split(regex("[\s,]+")).filter(m => m != "") } else { () }
    let line = cut.join(" | ").trim()
    let size = marks.filter(m => m.match(regex("^\d+$")) != none).map(int).at(0, default: none)
    let tone = marks.filter(m => m in inks).at(0, default: none)
    let unknown = marks.filter(m => not (m in inks or m in ("filled", "dashed", "left", "right") or m.match(regex("^\d+$")) != none))
    if unknown.len() > 0 { panic("line " + str(n) + ": unknown option " + unknown.first()) }
    let piece = (
      seed: n,
      ink: inks.at(if tone == none { "fg" } else { tone }),
      dashed: "dashed" in marks,
      filled: "filled" in marks,
      closed: false,
      arrow: false,
      smooth: false,
      path: (),
      words: none,
    )
    let two = "(-?[\d.]+),\s*(-?[\d.]+)"
    let node = line.match(regex("^(box|oval)\s+(\S+)\s+" + two + "\s+(.+)$"))
    let wire = line.match(regex("^(\S+)\s+(-->|->|--)\s+([^\s:]+)\s*(?::\s*(.*))?$"))
    let dot = line.match(regex("^dot\s+(\S+)\s+" + two + "(?:\s+(.+))?$"))
    let note = line.match(regex("^text\s+" + two + "\s+(.+)$"))
    let disc = line.match(regex("^circle\s+" + two + "\s+([\d.]+)$"))
    let plate = line.match(regex("^rect\s+" + two + "\s+([\d.]+),\s*([\d.]+)$"))
    let free = line.match(regex("^(line|arrow|curve)\s+((?:-?[\d.]+,-?[\d.]+\s*){2,})$"))
    if node != none {
      let (kind, id, x, y, label) = node.captures
      let (x, y, oval) = (float(x), float(y), kind == "oval")
      let label = words(label, if size == none { 28 } else { size }, inks.fg, 250)
      let w = calc.max(110, label.w + if oval { 76 } else { 44 })
      let h = label.h + if oval { 50 } else { 38 }
      boxes.insert(id, (x: x, y: y, w: w, h: h, oval: oval, dot: false))
      let edge = if oval { ring(x, y, w / 2, h / 2) } else { frame(x - w / 2, y - h / 2, w, h, 16) }
      pieces.push(piece + (path: edge, closed: true, filled: true, words: label + (x: x - label.w / 2, y: y - label.h / 2)))
    } else if wire != none {
      let (from, dash, to, label) = wire.captures
      for id in (from, to) {
        if id not in boxes { panic("line " + str(n) + ": no box named " + id) }
      }
      let ends = link(boxes.at(from), boxes.at(to))
      if ends.len() == 0 { continue }
      let piece = piece + (path: ends, arrow: dash != "--", dashed: piece.dashed or dash == "-->")
      if label != none and label != "" {
        let label = words(label, if size == none { 22 } else { size }, piece.ink, 230)
        let ((x, y), (X, Y)) = ends
        let run = calc.max(1, far((x, y), (X, Y)))
        let (nx, ny) = ((y - Y) / run, (X - x) / run)
        let clear = calc.abs(nx) * label.w / 2 + calc.abs(ny) * label.h / 2 + 12
        piece.words = label + (x: (x + X) / 2 + nx * clear - label.w / 2, y: (y + Y) / 2 + ny * clear - label.h / 2)
      }
      pieces.push(piece)
    } else if dot != none {
      let (id, x, y, label) = dot.captures
      let (x, y) = (float(x), float(y))
      boxes.insert(id, (x: x, y: y, w: 34, h: 34, oval: true, dot: true))
      let piece = piece + (path: ring(x, y, 17, 17), closed: true, filled: true)
      if label != none {
        let label = words(label, if size == none { 24 } else { size }, piece.ink, 160)
        piece.words = label + (x: x - label.w / 2, y: y + 26)
      }
      pieces.push(piece)
    } else if note != none {
      let (x, y, label) = note.captures
      let label = words(label, if size == none { 28 } else { size }, piece.ink, 700)
      let shift = if "left" in marks { 0 } else if "right" in marks { label.w } else { label.w / 2 }
      pieces.push(piece + (words: label + (x: float(x) - shift, y: float(y) - label.h / 2)))
    } else if disc != none {
      let (x, y, r) = disc.captures.map(float)
      pieces.push(piece + (path: ring(x, y, r, r), closed: true))
    } else if plate != none {
      let (x, y, w, h) = plate.captures.map(float)
      pieces.push(piece + (path: frame(x, y, w, h, 8), closed: true))
    } else if free != none {
      let (kind, list) = free.captures
      pieces.push(piece + (path: points(list), arrow: kind == "arrow", smooth: kind == "curve"))
    } else {
      panic("line " + str(n) + ": cannot read " + line)
    }
  }
  if pieces.len() == 0 { panic("nothing to draw") }

  let xs = ()
  let ys = ()
  for p in pieces {
    xs += p.path.map(q => q.at(0))
    ys += p.path.map(q => q.at(1))
    if p.words != none {
      xs += (p.words.x, p.words.x + p.words.w)
      ys += (p.words.y, p.words.y + p.words.h)
    }
  }
  let (left, top) = (calc.min(..xs) - 8, calc.min(..ys) - 8)
  let on(q) = ((q.at(0) - left) * unit, (q.at(1) - top) * unit)
  // A smooth trace goes through every point, leaving each along the line between its neighbours.
  let trace(path, smooth: false, ..style) = {
    let last = path.len() - 1
    let lean(i) = {
      let (a, b) = (path.at(calc.max(0, i - 1)), path.at(calc.min(last, i + 1)))
      ((b.at(0) - a.at(0)) / 6, (b.at(1) - a.at(1)) / 6)
    }
    place(curve(..style, curve.move(on(path.first())), ..range(1, last + 1).map(i => {
      let (a, b) = (path.at(i - 1), path.at(i))
      if not smooth { return curve.line(on(b)) }
      let ((ax, ay), (bx, by)) = (lean(i - 1), lean(i))
      curve.cubic(on((a.at(0) + ax, a.at(1) + ay)), on((b.at(0) - bx, b.at(1) - by)), on(b))
    })))
  }

  box(width: (calc.max(..xs) + 8 - left) * unit, height: (calc.max(..ys) + 8 - top) * unit, {
    for p in pieces {
      if p.path.len() > 1 {
        let path = if p.smooth { p.path } else { wobble(p.path, p.seed, p.closed) }
        if p.arrow {
          let ((x, y), (X, Y)) = p.path.slice(-2)
          let turn = calc.atan2(X - x, Y - y)
          let tip(t) = (X - 14 * calc.cos(turn + t), Y - 14 * calc.sin(turn + t))
          trace(((X, Y), tip(24deg), tip(-24deg), (X, Y)), fill: p.ink)
          path.last() = (X - 9 * calc.cos(turn), Y - 9 * calc.sin(turn))
        }
        if p.closed and p.filled { trace(path, fill: p.ink.transparentize(84%)) }
        trace(path, smooth: p.smooth, stroke: (
          paint: p.ink,
          thickness: 3 * unit,
          cap: if p.dashed { "butt" } else { "round" },
          join: "round",
          dash: if p.dashed { (9 * unit, 8 * unit) } else { none },
        ))
      }
      if p.words != none { place(dx: (p.words.x - left) * unit, dy: (p.words.y - top) * unit, p.words.it) }
    }
  })
}
