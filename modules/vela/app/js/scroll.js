(function (op, a, b) {
    "use strict";

    const root = document.scrollingElement || document.documentElement;

    const vertical = op === "perc" || b !== 0;

    function scrollable(el) {
        if (!el || el === document.body || el === root) {
            return false;
        }
        const s = getComputedStyle(el);
        if (vertical) {
            return /(auto|scroll|overlay)/.test(s.overflowY) && el.scrollHeight > el.clientHeight + 1;
        }
        return /(auto|scroll|overlay)/.test(s.overflowX) && el.scrollWidth > el.clientWidth + 1;
    }

    function deepActive() {
        let el = document.activeElement;
        while (el && el.shadowRoot && el.shadowRoot.activeElement) {
            el = el.shadowRoot.activeElement;
        }
        return el;
    }

    function target() {
        for (let el = deepActive(); el && el !== document.body; el = el.parentElement) {
            if (scrollable(el)) {
                return el;
            }
        }
        if (vertical ? root.scrollHeight > root.clientHeight + 1 : root.scrollWidth > root.clientWidth + 1) {
            return root;
        }
        let best = null;
        let area = 0;
        for (const el of document.querySelectorAll("body *")) {
            if (scrollable(el)) {
                const r = el.getBoundingClientRect();
                const visible = Math.max(0, Math.min(r.right, innerWidth) - Math.max(r.left, 0)) * Math.max(0, Math.min(r.bottom, innerHeight) - Math.max(r.top, 0));
                if (visible > area) {
                    area = visible;
                    best = el;
                }
            }
        }
        return best;
    }

    const t = target();
    if (!t) {
        return -1;
    }
    const isRoot = t === root;
    const w = isRoot ? innerWidth : t.clientWidth;
    const h = isRoot ? innerHeight : t.clientHeight;
    if (op === "by") {
        t.scrollBy({ left: a, top: b, behavior: "instant" });
    } else if (op === "page") {
        t.scrollBy({ left: a * w, top: b * h, behavior: "instant" });
    } else if (op === "perc") {
        const max = t.scrollHeight - t.clientHeight;
        t.scrollTo({ top: b === null ? max : (max * b) / 100, behavior: "instant" });
    }
    const max = t.scrollHeight - t.clientHeight;
    return max > 0 ? Math.round((100 * t.scrollTop) / max) : 0;
});
