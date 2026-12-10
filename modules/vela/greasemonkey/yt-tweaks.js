// ==UserScript==
// @name         YouTube declutter
// @namespace    bare
// @version      3.0
// @description  Hide Shorts, shelves, ads and chrome clutter, and fold comments behind a toggle.
// @match        *://www.youtube.com/*
// @match        *://youtube.com/*
// @run-at       document-start
// @grant        none
// ==/UserScript==


(function () {
    "use strict";

    const CSS = `
#items.ytd-grid-renderer > ytd-grid-video-renderer:has(
    ytd-thumbnail-overlay-time-status-renderer[overlay-style="SHORTS"]) {
    display: none;
}

ytd-item-section-renderer:not(:has(ytd-grid-renderer)):has(
    ytd-thumbnail-overlay-time-status-renderer[overlay-style="SHORTS"]) {
    display: none;
}

ytd-reel-shelf-renderer,
ytd-rich-shelf-renderer[is-shorts],
ytd-rich-section-renderer:has(ytd-rich-shelf-renderer[is-shorts]),
ytd-video-renderer:has(a[href^="/shorts/"]),
ytd-rich-item-renderer:has(a[href^="/shorts/"]) {
    display: none !important;
}

ytd-guide-entry-renderer:has(a#endpoint[title="Shorts"]),
ytd-mini-guide-entry-renderer[aria-label="Shorts"] {
    display: none !important;
}

ytd-merch-shelf-renderer,
ytd-donation-shelf-renderer,
#player-ads,
ytd-video-masthead-ad-v3-renderer,
ytd-statement-banner-renderer {
    display: none !important;
}

.ytp-gradient-bottom {
    display: none !important;
}

ytd-rich-item-renderer:has(ytd-ad-slot-renderer) {
    display: none !important;
}

ytd-browse[page-subtype="home"] ytd-rich-grid-renderer > #header,
#secondary yt-related-chip-cloud-renderer {
    display: none !important;
}

ytd-app:has(ytd-browse[page-subtype="home"]:not([hidden])) #frosted-glass.with-chipbar {
    height: 56px !important;
}

ytd-guide-section-renderer:has(a[href="/gaming"]),
ytd-guide-section-renderer:has(a[href="/premium"]),
ytd-guide-section-renderer:has(a[href="/reporthistory"]),
ytd-guide-renderer #footer {
    display: none !important;
}

#masthead #voice-search-button,
#masthead ytd-button-renderer:has(button[aria-label="Create"]) {
    display: none !important;
}

.ytThumbnailOverlayBadgeViewModelTopStart {
    display: none !important;
}

.ytLockupMetadataViewModelMenuButton {
    opacity: 0;
    transition: opacity 120ms ease;
}

.ytLockupViewModelHost:hover .ytLockupMetadataViewModelMenuButton,
.ytLockupMetadataViewModelMenuButton:focus-within {
    opacity: 1;
}

ytd-watch-metadata yt-button-view-model:has(button[aria-label="Share"]),
ytd-watch-metadata yt-button-view-model:has(button[aria-label="Ask"]),
ytd-watch-metadata ytd-download-button-renderer,
ytd-watch-metadata ytd-menu-renderer > yt-icon-button.dropdown-trigger,
ytd-watch-metadata ytd-menu-renderer > yt-button-shape {
    display: none !important;
}

.ytp-ce-element,
.ytp-ce-hide-button-container,
.ytp-cards-teaser,
.ytp-cards-button,
.ytp-endscreen-content {
    display: none !important;
}

html:not(.yt-comments) ytd-watch-flexy ytd-comments#comments {
    display: none !important;
}

#yt-comments-toggle {
    display: block;
    margin: 24px 0;
    padding: 8px 16px;
    border: 1px solid var(--yt-sys-color-baseline--outline);
    border-radius: 9999px;
    background: transparent;
    color: var(--yt-sys-color-baseline--text-secondary);
    font: 500 14px "Roboto", "Arial", sans-serif;
    cursor: pointer;
}

#yt-comments-toggle:hover {
    border-color: var(--yt-sys-color-baseline--call-to-action);
    color: var(--yt-sys-color-baseline--call-to-action);
}
`;

    const style = document.createElement("style");
    style.textContent = CSS;

    function attach() {
        const parent = document.head || document.documentElement;
        if (!parent) {
            return false;
        }
        parent.appendChild(style);
        return true;
    }

    if (!attach()) {
        const observer = new MutationObserver(function (_records, obs) {
            if (attach()) {
                obs.disconnect();
            }
        });
        observer.observe(document, { childList: true, subtree: true });
    }

    const toggle = document.createElement("button");
    toggle.id = "yt-comments-toggle";
    toggle.type = "button";

    function label() {
        const open = document.documentElement.classList.contains("yt-comments");
        toggle.textContent = open ? "Hide comments" : "Show comments";
    }

    function place() {
        const comments = document.querySelector("ytd-watch-flexy ytd-comments#comments");
        if (comments && toggle.nextElementSibling !== comments) {
            comments.before(toggle);
        }
    }

    toggle.addEventListener("click", function () {
        document.documentElement.classList.toggle("yt-comments");
        label();
    });

    let watching = false;
    const popups = new MutationObserver(function () {
        const container = document.querySelector("ytd-popup-container");
        if (!container) {
            return;
        }
        for (const child of container.children) {
            child.style.display = /Experiencing interruptions/i.test(child.textContent)
                ? "none"
                : "";
        }
    });

    document.addEventListener("yt-navigate-finish", function () {
        document.documentElement.classList.remove("yt-comments");
        label();
        place();
        const container = document.querySelector("ytd-popup-container");
        if (container && !watching) {
            popups.observe(container, { childList: true, subtree: true, characterData: true });
            watching = true;
        }
    });
})();
