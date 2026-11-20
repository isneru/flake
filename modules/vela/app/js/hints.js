(function (group) {
    "use strict";

    const SELECTORS = {
        all: "a, area, textarea, select, input:not([type=hidden]), button, frame, iframe, summary, label[for], [contenteditable]:not([contenteditable=false]), [onclick], [onmousedown], [role=link], [role=option], [role=button], [role=tab], [role=checkbox], [role=radio], [role=switch], [role=menuitem], [role=menuitemcheckbox], [role=menuitemradio], [role=treeitem], [role=combobox], [aria-haspopup], [ng-click], [data-ng-click], [tabindex]:not([tabindex='-1'])",
        links: "a[href], area[href], link[href], [role=link][href]",
        images: "img",
        inputs: "input:not([type]), input[type=text], input[type=date], input[type=datetime-local], input[type=email], input[type=month], input[type=number], input[type=password], input[type=search], input[type=tel], input[type=time], input[type=url], input[type=week], textarea, [contenteditable]:not([contenteditable=false]), [role=textbox]",
    };
    const sel = SELECTORS[group] || SELECTORS.all;
    const found = [];
    const seen = new Set();

    function walk(root) {
        for (const el of root.querySelectorAll(sel)) {
            if (!seen.has(el)) {
                seen.add(el);
                found.push(el);
            }
        }
        for (const host of root.querySelectorAll("*")) {
            if (host.shadowRoot) {
                walk(host.shadowRoot);
            }
        }
    }
    walk(document);

    function href(el) {
        if (el.tagName === "IMG") {
            return el.currentSrc || el.src || "";
        }
        const h = el.href;
        if (h && typeof h === "object" && "baseVal" in h) {
            return new URL(h.baseVal, document.baseURI).href;
        }
        return typeof h === "string" ? h : "";
    }

    function editable(el) {
        if (el.isContentEditable || el.getAttribute("role") === "textbox") {
            return true;
        }
        if (el.tagName === "TEXTAREA" || el.tagName === "SELECT") {
            return true;
        }
        if (el.tagName !== "INPUT") {
            return false;
        }
        return !["button", "checkbox", "radio", "submit", "reset", "image", "file", "color", "range", "hidden"].includes((el.type || "").toLowerCase());
    }

    function visibleRect(el) {
        const style = getComputedStyle(el);
        if (style.visibility === "hidden" || style.display === "none" || Number(style.opacity) === 0) {
            return null;
        }
        for (const r of el.getClientRects()) {
            if (r.width < 2 || r.height < 2) {
                continue;
            }
            if (r.bottom <= 0 || r.right <= 0 || r.top >= innerHeight || r.left >= innerWidth) {
                continue;
            }
            const x = Math.min(Math.max(r.left + Math.min(r.width / 2, 12), 0), innerWidth - 1);
            const y = Math.min(Math.max(r.top + r.height / 2, 0), innerHeight - 1);
            if (group === "inputs") {
                return r;
            }
            const root = el.getRootNode();
            const hit = (root.elementFromPoint ? root : document).elementFromPoint(x, y);
            if (hit && hit !== el && !el.contains(hit) && !hit.contains(el)) {
                const label = hit.closest && hit.closest("label");
                if (!(label && label.control === el)) {
                    continue;
                }
            }
            return r;
        }
        return null;
    }

    const out = [];
    const keep = [];
    for (const el of found) {
        const r = visibleRect(el);
        if (!r) {
            continue;
        }
        keep.push(el);
        out.push({
            x: r.left,
            y: r.top,
            w: r.width,
            h: r.height,
            text: (el.innerText || el.value || el.alt || el.title || el.getAttribute("aria-label") || "").trim().replace(/\s+/g, " ").slice(0, 120),
            href: href(el),
            editable: editable(el),
        });
    }
    window.__velaHints = keep;
    return out;
});
