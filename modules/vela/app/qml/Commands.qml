import QtQuick
import QtWebEngine
import Vela.Core

QtObject {
    id: cmd

    required property var win
    required property var browser

    readonly property var zoomLevels: [0.25, 0.33, 0.5, 0.67, 0.75, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5]
    readonly property string searchUrl: "https://www.google.com/search?q="

    readonly property var help: ({
            "open": "Open a url or search, -t tab, -b background, -w window, -p private",
            "tab-close": "Close the tab, -o select the left one",
            "tab-only": "Close every other unpinned tab",
            "tab-clone": "Duplicate the tab",
            "tab-next": "Next tab",
            "tab-prev": "Previous tab",
            "tab-focus": "Select tab n, -1 for the last, last for the previous one",
            "tab-select": "Find a tab by title or url",
            "tab-move": "Move the tab, + / - / position",
            "tab-pin": "Pin or unpin the tab",
            "tab-mute": "Mute or unmute the tab",
            "tab-give": "Move the tab to a new window",
            "split": "Open a url in a split view beside the tab, or focus the other side",
            "split-tab": "Show tab n, or the first tab matching the text, beside this one",
            "split-swap": "Swap the two sides of the split view",
            "unsplit": "Separate the split view into two tabs",
            "group": "Put the tab in a named group, no name removes it",
            "group-collapse": "Collapse or expand the tab's group",
            "group-close": "Close every tab in the group",
            "undo": "Reopen the last closed tab",
            "back": "Go back, -t in a new tab",
            "forward": "Go forward, -t in a new tab",
            "reload": "Reload, -f bypasses the cache",
            "stop": "Stop loading",
            "home": "Go to the start page",
            "navigate": "Prev, next or up",
            "scroll": "Scroll up/down/left/right",
            "scroll-page": "Scroll by a fraction of the page",
            "scroll-to-perc": "Scroll to a percentage",
            "zoom-in": "Zoom in",
            "zoom-out": "Zoom out",
            "zoom": "Set the zoom level in percent",
            "hint": "Show hints: group (all, links, images, inputs) and target",
            "search": "Find text in the page",
            "search-next": "Next match",
            "search-prev": "Previous match",
            "yank": "Copy url, title, domain, pretty-url or inline text",
            "quickmark-save": "Save the page as a quickmark",
            "quickmark-load": "Open a quickmark",
            "quickmark-del": "Delete a quickmark",
            "bookmark-add": "Bookmark the page, or remove the bookmark",
            "bookmark-load": "Open a bookmark",
            "bookmark-del": "Delete a bookmark",
            "cmd-set-text": "Open the command line with text, -s adds a space",
            "mode-enter": "Enter insert or passthrough mode",
            "mode-leave": "Back to normal mode",
            "jseval": "Run javascript in the page",
            "spawn": "Run a program, --userscript for a userscript",
            "message-info": "Show a message",
            "message-warning": "Show a warning",
            "message-error": "Show an error",
            "insert-text": "Type text into the focused field",
            "download": "Save the page",
            "download-cancel": "Cancel the newest download",
            "download-clear": "Remove finished downloads",
            "download-open": "Open the newest finished download",
            "download-retry": "Retry the newest failed download",
            "devtools": "Open the inspector",
            "view-source": "Show the page source",
            "reader": "Read the article without the page around it",
            "print": "Save the page as a pdf",
            "darkmode-site": "Toggle forced dark mode for this site",
            "adblock-site": "Toggle ad blocking for this site",
            "adblock-update": "Download the filter lists again",
            "greasemonkey-reload": "Reload user scripts",
            "config-source": "Reload key bindings and user scripts",
            "toggle-tabs": "Show or hide the tab bar",
            "fullscreen": "Toggle fullscreen",
            "overview": "Show every tab with a preview",
            "site": "Zoom, dark mode, ads and permissions for this site",
            "start-edit": "Open the start page in the editor",
            "history": "Open the history page",
            "help": "Open the key bindings page",
            "close": "Close the window",
            "quit": "Save the session and quit",
            "clear": "Clear the keychain, search and messages",
            "nop": "Do nothing"
        })

    function commandNames() {
        return Object.keys(help).sort();
    }

    function split(text) {
        const out = [];
        let cur = "";
        let quote = "";
        let any = false;
        for (let i = 0; i < text.length; i++) {
            const c = text[i];
            if (quote) {
                if (c === quote)
                    quote = "";
                else if (c === "\\" && quote === '"' && i + 1 < text.length)
                    cur += text[++i];
                else
                    cur += c;
            } else if (c === "'" || c === '"') {
                quote = c;
                any = true;
            } else if (/\s/.test(c)) {
                if (cur || any)
                    out.push(cur);
                cur = "";
                any = false;
            } else if (c === "\\" && i + 1 < text.length) {
                cur += text[++i];
            } else {
                cur += c;
            }
        }
        if (cur || any)
            out.push(cur);
        return out;
    }

    function flags(text, known) {
        const res = {
            rest: text
        };
        let rest = text;
        while (true) {
            const m = /^\s*(--?[a-z-]+)(?=\s|$)/.exec(rest);
            if (!m)
                break;
            if (m[1] === "--") {
                rest = rest.slice(m[0].length);
                break;
            }
            if (known.indexOf(m[1]) < 0)
                break;
            res[m[1]] = true;
            rest = rest.slice(m[0].length);
        }
        res.rest = rest.trim();
        return res;
    }

    function pretty(url) {
        try {
            return decodeURI(url);
        } catch (e) {
            return url;
        }
    }

    function substitute(text, extra) {
        const page = win.currentPage;
        const url = page ? page.url : "";
        return text.replace(/\{(url|url:pretty|title|clipboard|primary|hint-url|url:host)\}/g, (m, k) => {
            switch (k) {
            case "url":
                return url;
            case "url:pretty":
                return pretty(url);
            case "url:host":
                return page ? page.host : "";
            case "title":
                return page ? page.title : "";
            case "clipboard":
                return Sys.paste(false);
            case "primary":
                return Sys.paste(true);
            case "hint-url":
                return extra && extra.hintUrl !== undefined ? extra.hintUrl : m;
            }
            return m;
        });
    }

    function run(line, count, extra) {
        const parts = line.split(/\s;;\s/);
        for (const part of parts)
            runOne(part.trim().replace(/^:/, ""), count || 0, extra);
    }

    function isDevHost(host) {
        const h = host.replace(/^\[|\]$/g, "").toLowerCase();
        return /^(localhost|::1)$/.test(h) || /\.(localhost|local|test)$/.test(h) || /^(127|10)\./.test(h) || /^192\.168\./.test(h) || /^172\.(1[6-9]|2\d|3[01])\./.test(h) || /^[\d.]+$/.test(h);
    }

    function resolve(text) {
        text = text.trim();
        if (text === "")
            return "";
        const marks = Store.quickmarks;
        if (marks[text] !== undefined)
            return marks[text];
        if (/^(about|vela|view-source|data|file|chrome|devtools|javascript|mailto):/i.test(text))
            return text;
        if (/^[a-z][a-z0-9+.-]*:\/\//i.test(text) && !/\s/.test(text))
            return text;
        if (/^[~\/]/.test(text) && (!/\s/.test(text) || Sys.exists(text)))
            return "file://" + Sys.expand(text);
        if (/\s/.test(text))
            return searchUrl + encodeURIComponent(text);
        const hostPort = text.split(/[\/?#]/)[0];
        const host = hostPort.replace(/:\d+$/, "");
        if (/:\d+$/.test(hostPort) || isDevHost(host))
            return "http://" + text;
        if (/^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z][a-z0-9-]+$/i.test(host))
            return "https://" + text;
        return searchUrl + encodeURIComponent(text);
    }

    function engine(text) {
        const m = /^(\S+)\s+(\S[\s\S]*)$/.exec(text);
        const entry = m && (Core.bindings.search || {})[m[1]];
        if (!entry)
            return null;
        const cut = entry.lastIndexOf(" ");
        return {
            name: entry.slice(0, cut),
            query: m[2],
            url: entry.slice(cut + 1) + encodeURIComponent(m[2])
        };
    }

    function open(url, target, opts) {
        opts = opts || {};
        switch (target) {
        case "window":
            browser.newWindow({
                url: url
            });
            return;
        case "private":
            browser.newWindow({
                url: url,
                private: true
            });
            return;
        case "tab":
        case "tab-fg":
            win.openTab(url, {
                background: false,
                related: opts.related
            });
            return;
        case "tab-bg":
            win.openTab(url, {
                background: true,
                related: opts.related
            });
            return;
        }
        const page = win.currentPage;
        if (page)
            page.load(url);
        else
            win.openTab(url, {});
    }

    function openTarget(f) {
        if (f["-p"])
            return "private";
        if (f["-w"])
            return "window";
        if (f["-b"])
            return "tab-bg";
        if (f["-t"])
            return "tab";
        return "here";
    }

    function scroll(page, op, a, b) {
        page.call("scroll", [op, a, b], r => {
            if (r === -1 && page.front)
                scrollFrame(page, page.front.mainFrame, op, a, b);
            else if (typeof r === "number")
                page.scrollPerc = r;
        });
    }

    function scrollFrame(page, frame, op, a, b) {
        let best = null;
        for (const f of frame.children)
            if (!best || f.size.width * f.size.height > best.size.width * best.size.height)
                best = f;
        if (!best)
            return;
        const code = "(" + page.js("scroll") + ")(" + [op, a, b].map(v => JSON.stringify(v)).join(",") + ")";
        best.runJavaScript(code, 1, r => {
            if (r === -1)
                scrollFrame(page, best, op, a, b);
            else if (typeof r === "number")
                page.scrollPerc = r;
        });
    }

    function runOne(line, count, extra) {
        if (line === "")
            return;
        const space = line.search(/\s/);
        const name = space < 0 ? line : line.slice(0, space);
        const raw = space < 0 ? "" : line.slice(space + 1);
        const keepRaw = ["cmd-set-text", "jseval", "message-info", "message-warning", "message-error", "insert-text"];
        const text = keepRaw.indexOf(name) >= 0 ? raw : substitute(raw, extra);
        const page = win.currentPage;
        const n = Math.max(count, 1);

        switch (name) {
        case "nop":
            return;
        case "open":
            {
                const f = flags(text, ["-t", "-b", "-w", "-p", "-s", "-r", "-T"]);
                let url = resolve(f.rest);
                if (f["-s"] && url.startsWith("http://") && !isDevHost(url.replace(/^http:\/\/([^\/?#:]+).*$/, "$1")))
                    url = "https://" + url.slice(7);
                open(url, openTarget(f), {
                    related: f["-r"]
                });
                return;
            }
        case "tab-close":
            {
                const f = flags(text, ["-o", "-p", "-f"]);
                win.closeTab(win.currentUid, {
                    left: f["-o"],
                    force: f["-f"]
                });
                return;
            }
        case "close":
            win.close();
            return;
        case "quit":
        case "wq":
        case "q":
            browser.quit();
            return;
        case "tab-only":
            win.closeOthers();
            return;
        case "tab-clone":
            if (page)
                win.openTab(page.url, {
                    group: win.tabValue(page.uid, "group")
                });
            return;
        case "tab-give":
            win.giveTab(win.currentUid);
            return;
        case "undo":
            browser.undo(win);
            return;
        case "tab-next":
            win.step(n);
            return;
        case "tab-prev":
            win.step(-n);
            return;
        case "tab-focus":
            {
                const arg = text.trim() || (count ? String(count) : "last");
                if (arg === "last")
                    win.focusLast();
                else
                    win.focusIndex(parseInt(arg));
                return;
            }
        case "tab-select":
            browser.selectTab(win, text.trim());
            return;
        case "tab-move":
            win.moveTab(text.trim() || (count ? String(count) : "+"), n);
            return;
        case "tab-pin":
            win.togglePin(win.currentUid);
            return;
        case "tab-mute":
            win.toggleMute(win.currentUid);
            return;
        case "split":
            win.splitOpen(text.trim() ? resolve(text) : "");
            return;
        case "split-tab":
            {
                const arg = text.trim() || (count ? String(count) : "");
                let uid = "";
                if (/^\d+$/.test(arg)) {
                    const i = parseInt(arg) - 1;
                    if (i >= 0 && i < win.tabs.count)
                        uid = win.tabs.get(i).uid;
                } else if (arg) {
                    const words = arg.toLowerCase().split(/\s+/);
                    for (let i = 0; i < win.tabs.count && !uid; i++) {
                        const t = win.tabs.get(i);
                        if (t.uid !== win.currentUid && words.every(w => (t.title + " " + t.url).toLowerCase().indexOf(w) >= 0))
                            uid = t.uid;
                    }
                }
                if (!uid || uid === win.currentUid) {
                    win.message("error", "No other tab matches " + arg);
                    return;
                }
                win.splitWith(uid);
                return;
            }
        case "split-swap":
        case "unsplit":
            if (!win.currentSplit) {
                win.message("warning", "This tab is not in a split view");
                return;
            }
            if (name === "unsplit")
                win.unsplit(win.currentUid);
            else
                win.swapSplit();
            return;
        case "group":
            win.setGroup(win.currentUid, text.trim());
            return;
        case "group-collapse":
            win.toggleGroup(text.trim() || win.tabValue(win.currentUid, "group"));
            return;
        case "group-close":
            win.closeGroup(text.trim() || win.tabValue(win.currentUid, "group"));
            return;
        case "back":
        case "forward":
            {
                if (!page || !page.view)
                    return;
                const f = flags(text, ["-t", "-b", "-w"]);
                const items = page.view.history.items;
                const back = name === "back";
                if (f["-t"] || f["-b"] || f["-w"]) {
                    const list = back ? page.view.history.backItems : page.view.history.forwardItems;
                    const rows = list.rowCount();
                    if (rows === 0)
                        return;
                    const idx = back ? Math.max(rows - n, 0) : Math.min(n - 1, rows - 1);
                    const url = list.data(list.index(idx, 0), 257);
                    open(url ? url.toString() : "", openTarget(f));
                    return;
                }
                for (let i = 0; i < n; i++) {
                    if (back ? page.view.canGoBack : page.view.canGoForward) {
                        if (back)
                            page.view.goBack();
                        else
                            page.view.goForward();
                    } else {
                        if (i === 0)
                            win.message("warning", back ? "At the beginning of history" : "At the end of history");
                        break;
                    }
                }
                return;
            }
        case "reload":
            if (page && page.view) {
                if (flags(text, ["-f"])["-f"])
                    page.front.reloadAndBypassCache();
                else
                    page.front.reload();
            }
            return;
        case "stop":
            if (page && page.view)
                page.view.stop();
            return;
        case "home":
            if (page)
                page.load("");
            return;
        case "navigate":
            navigate(text, page);
            return;
        case "scroll":
            {
                if (!page)
                    return;
                const step = 40 * n;
                const d = {
                    "down": [0, step],
                    "up": [0, -step],
                    "left": [-step, 0],
                    "right": [step, 0],
                    "top": null,
                    "bottom": null
                }[text.trim()];
                if (text.trim() === "top")
                    scroll(page, "perc", 0, 0);
                else if (text.trim() === "bottom")
                    scroll(page, "perc", 0, null);
                else if (d)
                    scroll(page, "by", d[0], d[1]);
                return;
            }
        case "scroll-px":
            {
                const a = split(text).map(Number);
                if (page)
                    scroll(page, "by", (a[0] || 0) * n, (a[1] || 0) * n);
                return;
            }
        case "scroll-page":
            {
                const a = split(text).map(Number);
                if (page)
                    scroll(page, "page", (a[0] || 0) * n, (a[1] || 0) * n);
                return;
            }
        case "scroll-to-perc":
            {
                if (!page)
                    return;
                const v = text.trim() !== "" ? Number(text) : (count ? count : null);
                scroll(page, "perc", 0, v);
                return;
            }
        case "zoom-in":
        case "zoom-out":
            {
                if (!page)
                    return;
                let i = zoomLevels.findIndex(z => z >= page.zoom - 0.001);
                if (i < 0)
                    i = zoomLevels.length - 1;
                if (name === "zoom-in")
                    i = Math.min(zoomLevels.length - 1, (zoomLevels[i] > page.zoom + 0.001 ? i - 1 : i) + n);
                else
                    i = Math.max(0, i - n);
                page.setZoom(zoomLevels[i]);
                if (win.mode !== "site")
                    win.message("info", "Zoom " + Math.round(page.zoom * 100) + "%");
                return;
            }
        case "zoom":
            {
                if (!page)
                    return;
                const v = text.trim() !== "" ? parseFloat(text) : (count ? count : 100);
                page.setZoom(Math.min(Math.max(v / 100, 0.25), 5));
                if (win.mode !== "site")
                    win.message("info", "Zoom " + Math.round(page.zoom * 100) + "%");
                return;
            }
        case "hint":
            {
                const words = split(text);
                const opts = {
                    rapid: false,
                    first: false
                };
                const rest = [];
                for (const w of words) {
                    if (w === "--rapid" || w === "-r")
                        opts.rapid = true;
                    else if (w === "--first" || w === "-f")
                        opts.first = true;
                    else
                        rest.push(w);
                }
                win.startHints(rest[0] || "all", rest[1] || "normal", rest.slice(2).join(" "), opts);
                return;
            }
        case "search":
            if (page)
                page.find(text, false);
            return;
        case "search-next":
            if (page)
                for (let i = 0; i < n; i++)
                    page.findNext(false);
            return;
        case "search-prev":
            if (page)
                for (let i = 0; i < n; i++)
                    page.findNext(true);
            return;
        case "yank":
            {
                if (!page)
                    return;
                const f = flags(text, ["-s", "-q"]);
                const what = f.rest.split(/\s/)[0] || "url";
                let value = "";
                if (what === "inline")
                    value = f.rest.slice(6).trim();
                else if (what === "title")
                    value = page.title;
                else if (what === "domain")
                    value = page.url.replace(/^([a-z]+:\/\/[^\/?#]+).*$/i, "$1");
                else if (what === "pretty-url")
                    value = pretty(page.url);
                else if (what === "selection") {
                    page.run("window.getSelection().toString()", 0, s => {
                        if (s) {
                            Sys.copy(s, f["-s"]);
                            win.message("info", "Yanked selection");
                        }
                    });
                    return;
                } else
                    value = page.url;
                Sys.copy(value, !!f["-s"]);
                if (!f["-q"])
                    win.message("info", "Yanked " + (what === "inline" ? "text" : what) + (f["-s"] ? " to primary" : "") + ": " + value);
                return;
            }
        case "quickmark-save":
            {
                if (!page || !page.url)
                    return;
                const name2 = text.trim();
                if (name2 === "") {
                    win.ask({
                        kind: "text",
                        title: "Add quickmark",
                        text: "",
                        accept: v => {
                            if (v.trim())
                                runOne("quickmark-save " + v.trim(), 0);
                        }
                    });
                    return;
                }
                Store.setQuickmark(name2, page.url);
                win.message("info", "Quickmark " + name2 + " saved");
                return;
            }
        case "quickmark-load":
            {
                const f = flags(text, ["-t", "-b", "-w", "-p"]);
                const url = Store.quickmarks[f.rest];
                if (url === undefined) {
                    win.message("error", "No quickmark named " + f.rest);
                    return;
                }
                open(url, openTarget(f));
                return;
            }
        case "quickmark-del":
            {
                const key = text.trim() || Object.keys(Store.quickmarks).find(k => page && Store.quickmarks[k] === page.url);
                if (key && Store.dropQuickmark(key))
                    win.message("info", "Quickmark " + key + " deleted");
                else
                    win.message("error", "No such quickmark");
                return;
            }
        case "bookmark-add":
            if (page && page.url)
                win.message("info", Store.toggleBookmark(page.url, page.title) ? "Bookmarked " + page.url : "Bookmark removed");
            return;
        case "bookmark-load":
            {
                const f = flags(text, ["-t", "-b", "-w", "-p"]);
                open(resolve(f.rest), openTarget(f));
                return;
            }
        case "bookmark-del":
            {
                const url = text.trim() || (page ? page.url : "");
                if (Store.bookmarks[url] !== undefined) {
                    Store.toggleBookmark(url, "");
                    win.message("info", "Bookmark removed");
                }
                return;
            }
        case "cmd-set-text":
        case "set-cmd-text":
            {
                const f = flags(text, ["-s", "-a"]);
                let value = substitute(f.rest);
                if (f["-s"])
                    value += " ";
                if (f["-a"])
                    value = win.commandText + value;
                win.openCommand(value);
                return;
            }
        case "mode-enter":
            win.setMode(text.trim() || "normal");
            return;
        case "mode-leave":
            win.leaveMode();
            return;
        case "clear":
            win.clear();
            return;
        case "clear-keychain":
            win.keychain = "";
            win.countText = "";
            return;
        case "prompt-accept":
            win.promptAccept(text.trim());
            return;
        case "jseval":
            {
                if (!page)
                    return;
                let rest = text;
                let quiet = false;
                let world = 0;
                while (true) {
                    const m = /^\s*(-q|--quiet|-w\s+(\S+)|--world\s+(\S+))\s+/.exec(rest);
                    if (!m)
                        break;
                    if (m[1] === "-q" || m[1] === "--quiet")
                        quiet = true;
                    else {
                        const w = m[2] || m[3];
                        world = {
                            "main": 0,
                            "application": 1,
                            "user": 2,
                            "jseval": 2
                        }[w] ?? (parseInt(w) || 0);
                    }
                    rest = rest.slice(m[0].length);
                }
                page.run(rest, world, r => {
                    if (!quiet && r !== undefined && r !== null)
                        win.message("info", String(typeof r === "object" ? JSON.stringify(r) : r));
                });
                return;
            }
        case "spawn":
            {
                const words = split(text);
                let userscript = false;
                while (words.length && words[0].startsWith("-")) {
                    const w = words.shift();
                    if (w === "--userscript" || w === "-u")
                        userscript = true;
                }
                spawn(words, userscript, extra && extra.hintUrl);
                return;
            }
        case "message-info":
        case "message-warning":
        case "message-error":
            win.message(name.slice(8), split(text).join(" "));
            return;
        case "insert-text":
            if (page)
                page.run("document.execCommand('insertText', false, " + JSON.stringify(text) + ")", 1);
            return;
        case "download":
            if (page && page.view)
                page.view.triggerWebAction(WebEngineView.SavePage);
            return;
        case "download-cancel":
            browser.downloadAction("cancel");
            return;
        case "download-clear":
            browser.downloadAction("clear");
            return;
        case "download-open":
            browser.downloadAction("open");
            return;
        case "download-retry":
            browser.downloadAction("retry");
            return;
        case "devtools":
            if (page && page.view)
                browser.devtools(page.front);
            return;
        case "view-source":
            if (page && page.url)
                win.openTab("view-source:" + page.url, {
                    related: true
                });
            return;
        case "reader":
            win.reader(page);
            return;
        case "print":
            if (page && page.view) {
                const file = Sys.downloadDir + "/" + (page.title || "page").replace(/[\/\\:*?"<>|]+/g, " ").trim().slice(0, 80) + ".pdf";
                page.view.printToPdf(file);
                win.message("info", "Printing to " + file);
            }
            return;
        case "darkmode-site":
            if (page && page.host) {
                const isLight = Store.toggleLight(page.host);
                win.message("info", page.host + (isLight ? " stays light" : " is darkened again"));
            }
            return;
        case "adblock-site":
            if (page && page.host) {
                const on = Blocker.toggleHost(page.host);
                win.message("info", "Ad blocking " + (on ? "on" : "off") + " for " + page.host + ", reload to apply");
            }
            return;
        case "adblock-update":
            Blocker.update();
            return;
        case "greasemonkey-reload":
            Scripts.reload();
            win.message("info", "User scripts reloaded");
            return;
        case "config-source":
            Core.reloadBindings();
            Scripts.reload();
            win.message("info", "Bindings and user scripts reloaded");
            return;
        case "toggle-tabs":
            win.showTabs = !win.showTabs;
            return;
        case "fullscreen":
            if (flags(text, ["--leave"])["--leave"]) {
                if (win.fullscreen)
                    win.setFullscreen(false);
            } else
                win.setFullscreen(!win.fullscreen);
            return;
        case "overview":
            win.toggleOverview();
            return;
        case "site":
            win.toggleSite();
            return;
        case "start-edit":
            Sys.edit(Start.index);
            return;
        case "history":
            open("vela://history", "tab");
            return;
        case "help":
            open("vela://bindings", "tab");
            return;
        }
        win.message("error", "Unknown command: " + name);
    }

    function spawn(words, userscript, hintUrl) {
        if (!words.length)
            return;
        const page = win.currentPage;
        const env = {};
        if (page) {
            env.QUTE_URL = hintUrl || page.url;
            env.QUTE_TITLE = page.title;
        }
        Sys.spawn(win.winId, words, userscript, env);
    }

    function navigate(text, page) {
        if (!page || !page.url)
            return;
        const f = flags(text, ["-t", "-b", "-w"]);
        const where = f.rest.trim();
        if (where === "up") {
            const m = /^([a-z]+:\/\/[^\/?#]+)(\/[^?#]*)?/i.exec(page.url);
            if (!m)
                return;
            let path = (m[2] || "/").replace(/\/$/, "");
            path = path.slice(0, path.lastIndexOf("/") + 1);
            open(m[1] + (path || "/"), openTarget(f));
            return;
        }
        const rel = where === "prev" ? "prev" : "next";
        const words = rel === "prev" ? "^(prev(ious)?\\b|back\\b|<|«|‹|←)" : "^(next\\b|more\\b|>|»|›|→)";
        page.run("(function (rel, words) { const link = document.querySelector('link[rel~=' + rel + '][href], a[rel~=' + rel + '][href]'); if (link) return link.href; const re = new RegExp(words, 'i'); for (const a of document.querySelectorAll('a[href]')) { if (re.test((a.innerText || a.getAttribute('aria-label') || '').trim())) return a.href; } return null; })(" + JSON.stringify(rel) + "," + JSON.stringify(words) + ")", 1, url => {
            if (url)
                open(url, openTarget(f));
            else
                win.message("error", "No " + rel + " link found");
        });
    }
}
