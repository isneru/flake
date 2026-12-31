.pragma library

const parse = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
const format = rgb => "#" + rgb.map(v => Math.round(v).toString(16).padStart(2, "0")).join("");

function mix(from, to, amount) {
    const a = parse(from), b = parse(to);
    return format(a.map((v, i) => v + (b[i] - v) * amount));
}

function light(rgb) {
    const [r, g, b] = rgb.map(v => v / 255).map(v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function luminance(hex) {
    return light(parse(hex));
}

function contrast(a, b) {
    const la = luminance(a), lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

function distance(a, b) {
    const x = parse(a), y = parse(b);
    return Math.hypot(x[0] - y[0], x[1] - y[1], x[2] - y[2]);
}

function readable(color, limits, poles = ["#ffffff", "#000000"]) {
    const from = parse(color), ends = poles.map(parse);
    const inks = limits.map(([other, ratio]) => [luminance(other), ratio]);
    const score = rgb => {
        const l = light(rgb);
        return Math.min(...inks.map(([o, ratio]) => (Math.max(l, o) + 0.05) / (Math.min(l, o) + 0.05) / ratio));
    };
    let best = from, top = score(from);
    for (let step = 0; step <= 50; step++) {
        for (const end of ends) {
            const c = from.map((v, i) => Math.round(v + (end[i] - v) * step / 50));
            const s = score(c);
            if (s >= 1)
                return format(c);
            if (s > top) {
                best = c;
                top = s;
            }
        }
    }
    return format(best);
}

function bodies(t) {
    const all = [t.blue, t.green, t.magenta, t.cyan, t.yellow];
    const others = all.filter(c => distance(c, t.accent) > 40);
    return [t.accent, ...(others.length > 0 ? others : all)];
}

function palette(t, slot) {
    const row = bodies(t);
    const base = slot === 0 ? row[0] : row[1 + (slot - 1) % (row.length - 1)];
    const on = ratio => [[t.bg, ratio], [t.bgDim, ratio]];

    const crownOn = body => {
        const limits = [...on(3), [body, 1.5]];
        const away = readable(t.yellow, limits, [luminance(t.fg) > luminance(t.bg) ? "#ffffff" : "#000000"]);
        return contrast(away, body) >= 1.5 ? away : readable(t.yellow, limits);
    };

    const body = readable(base, on(3.5));
    const paper = readable(t.fg, on(9.5));
    const dim = readable(t.fgMuted, on(3));
    const ocean = readable(t.blue, on(3));
    const wood = readable(mix(t.red, t.yellow, 0.5), [...on(3), [dim, 1.4], [paper, 2]]);
    const cap = [t.blue, t.magenta, t.red].reduce((a, b) => distance(b, body) > distance(a, body) ? b : a);
    const hat = readable(cap, [...on(3), [body, 1.8]]);

    return {
        body,
        shade: readable(mix(body, t.bgDim, 0.4), [[body, 2], [hat, 1.4]]),
        eye: t.bgDim,
        crown: crownOn(body),
        cap: hat,
        trim: readable(t.fg, [...on(3), [hat, 1.8]]),
        paper,
        ink: mix(t.bgDim, paper, 0.15),
        tea: readable(t.red, [...on(3), [paper, 3]]),
        dot: paper,
        steam: readable(t.fgDim, on(3)),
        lit: readable(t.yellow, [...on(3), [dim, 1.6]]),
        glow: readable(t.brightYellow, [...on(3), [dim, 2]]),
        unlit: dim,
        frame: dim,
        metal: readable(t.fgDim, [...on(3), [dim, 1.5], [paper, 1.5]]),
        wood,
        rim: readable(t.magenta, [...on(3), [paper, 3]]),
        glass: t.bgDim,
        eraser: readable(t.red, [...on(3), [paper, 2]]),
        pencil: readable(t.yellow, [...on(3), [paper, 2]]),
        screen: t.bgDim,
        code: readable(t.green, on(6)),
        codeTail: readable(mix(t.green, t.bgDim, 0.4), on(2.5)),
        ocean,
        land: readable(t.green, [...on(3), [ocean, 2]]),
        bubble: readable(t.cyan, [...on(3), [paper, 1.6]]),
        drop: readable(t.cyan, on(3)),
        dust: dim
    };
}
