// ==UserScript==
// @name         X minimal
// @namespace    bare
// @version      1.0
// @description  Drop the trends rail, view counts and upsells, and centre the timeline.
// @match        *://x.com/*
// @match        *://twitter.com/*
// @run-at       document-start
// @grant        none
// ==/UserScript==


(function () {
    "use strict";

    const CSS = `
div:has(> main) > aside,
html:not(.x-nav) div:has(> div > main) > div:has(nav[aria-label="Primary"]) {
    display: none !important;
}

html.x-nav div:has(> div > main) > div:has(nav[aria-label="Primary"]) {
    position: fixed !important;
    top: 0;
    bottom: 0;
    left: 0;
    z-index: 10;
    padding-top: 48px;
    background: var(--x-bg-primary);
}

div:has(> div > div > main) {
    --x-main-column-width: 1100px !important;
    max-width: none !important;
}

div:has(> main) {
    grid-template-columns: minmax(0, 1fr) !important;
}

main {
    --x-timeline-max-width: none;
}

[data-testid="premium-signup-tab"],
article a[href$="/analytics"] {
    display: none !important;
}

article button[aria-label="More"] {
    opacity: 0;
    transition: opacity 120ms ease;
}

article:hover button[aria-label="More"] {
    opacity: 1;
}

#x-nav-toggle {
    position: fixed;
    top: 12px;
    left: 12px;
    z-index: 1000;
    width: 36px;
    height: 36px;
    border: 1px solid var(--x-border-normal);
    border-radius: 9999px;
    background: transparent;
    color: var(--x-fg-secondary);
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 0;
    cursor: pointer;
}

html:has([data-immersive-viewer]) #x-nav-toggle {
    display: none;
}

#x-nav-toggle:hover {
    border-color: var(--x-fg-brand);
    color: var(--x-fg-brand);
}
`;

    const style = document.createElement("style");
    style.textContent = CSS;

    const button = document.createElement("button");
    button.id = "x-nav-toggle";
    button.title = "Toggle navigation";
    const SVG = "http://www.w3.org/2000/svg";
    const icon = document.createElementNS(SVG, "svg");
    icon.setAttribute("width", "18");
    icon.setAttribute("height", "18");
    icon.setAttribute("viewBox", "0 0 18 18");
    icon.setAttribute("stroke", "currentColor");
    icon.setAttribute("stroke-width", "1.75");
    icon.setAttribute("stroke-linecap", "round");
    for (const y of [4, 9, 14]) {
        const line = document.createElementNS(SVG, "line");
        line.setAttribute("x1", "3");
        line.setAttribute("x2", "15");
        line.setAttribute("y1", String(y));
        line.setAttribute("y2", String(y));
        icon.appendChild(line);
    }
    button.appendChild(icon);
    button.addEventListener("click", function () {
        document.documentElement.classList.toggle("x-nav");
    });

    function attach() {
        const parent = document.head || document.documentElement;
        if (parent && !style.isConnected) {
            parent.appendChild(style);
        }
        if (document.body && !button.isConnected) {
            document.body.appendChild(button);
        }
        return style.isConnected && button.isConnected;
    }

    if (!attach()) {
        const observer = new MutationObserver(function (_records, obs) {
            if (attach()) {
                obs.disconnect();
            }
        });
        observer.observe(document, { childList: true, subtree: true });
    }
})();
