import QtQuick
import Vela.Core

Rectangle {
    id: which

    required property var win
    property real maxWidth: 900
    property bool open: false
    property real t: open ? 1 : 0
    property var rows: []

    readonly property string chain: win.mode === "normal" ? win.keychain : ""
    readonly property int cellWidth: Math.min(320, Math.ceil(keyMetrics.advanceWidth + labelMetrics.advanceWidth) + 16)
    readonly property int columns: Math.max(1, Math.min(rows.length, Math.floor((maxWidth - 32 + grid.columnSpacing) / (cellWidth + grid.columnSpacing))))

    readonly property var labels: ({
            "cmd-set-text :open {url}": "Edit URL",
            "cmd-set-text :open -t {url}": "Edit URL in new tab",
            "cmd-set-text -s :open -b": "Open in background tab",
            "cmd-set-text -s :open -w": "Open in new window",
            "quit": "Quit",
            "tab-only": "Close other tabs",
            "tab-clone": "Duplicate tab",
            "cmd-set-text -s :tab-select": "Find tab",
            "tab-focus 1": "First tab",
            "tab-focus -1": "Last tab",
            "tab-move +": "Move tab right",
            "tab-move -": "Move tab left",
            "cmd-set-text -s :group": "Put tab in group",
            "group-collapse": "Collapse group",
            "group-close": "Close group",
            "split": "Split view",
            "unsplit": "Leave split view",
            "split-swap": "Swap split sides",
            "cmd-set-text -s :split-tab": "Split with tab",
            "back -t": "Back in new tab",
            "forward -t": "Forward in new tab",
            "scroll-to-perc 0": "Top of page",
            "navigate prev": "Previous page",
            "navigate next": "Next page",
            "navigate up": "Up one level",
            "navigate up -t": "Up one level in new tab",
            "hint all window": "Hint, open in new window",
            "hint all tab-bg": "Hint, open in background tab",
            "hint all tab-fg": "Hint, open in new tab",
            "hint all hover": "Hint, hover",
            "hint images": "Hint image",
            "hint images tab": "Hint image, open in new tab",
            "hint links fill :open {hint-url}": "Hint, edit link",
            "hint links fill :open -t {hint-url}": "Hint, edit link in new tab",
            "hint links yank": "Hint, copy link",
            "hint links yank-primary": "Hint, copy link to primary",
            "hint inputs": "Hint input",
            "hint --rapid links tab-bg": "Hint many, open in background",
            "hint links userscript qute-mpv": "Hint, play in mpv",
            "hint links userscript phone": "Hint, send to phone",
            "hint links split": "Hint, open in split view",
            "hint inputs --first": "Focus first input",
            "yank": "Copy URL",
            "yank -s": "Copy URL to primary",
            "yank title": "Copy title",
            "yank domain": "Copy domain",
            "yank pretty-url": "Copy readable URL",
            "yank inline [{title}]({url})": "Copy Markdown link",
            "open -- {clipboard}": "Open clipboard",
            "open -- {primary}": "Open primary selection",
            "open -t -- {clipboard}": "Open clipboard in new tab",
            "open -t -- {primary}": "Open primary in new tab",
            "open -w -- {clipboard}": "Open clipboard in new window",
            "cmd-set-text -s :bookmark-load": "Open bookmark",
            "cmd-set-text -s :bookmark-load -t": "Open bookmark in new tab",
            "open -t vela://history": "History",
            "open -t vela://bindings": "Key bindings",
            "site": "Site settings",
            "devtools": "Inspector",
            "view-source": "View source",
            "reader": "Reader mode",
            "download-clear": "Clear downloads",
            "download-cancel": "Cancel download",
            "download": "Save page",
            "darkmode-site": "Toggle dark mode for site",
            "adblock-site": "Toggle ad blocking for site",
            "toggle-tabs": "Show or hide tabs",
            "config-source": "Reload bindings and scripts",
            "spawn --userscript phone": "Send page to phone"
        })

    function shownKey(k) {
        return k === " " ? "Space" : k;
    }

    function refresh() {
        if (chain === "") {
            hold.stop();
            open = false;
            return;
        }
        const table = Core.bindings.normal || {};
        const seen = {};
        const out = [];
        for (const k in table) {
            if (k.length <= chain.length || !k.startsWith(chain))
                continue;
            const rest = k.slice(chain.length);
            const next = rest[0] === "<" && rest.indexOf(">") > 0 ? rest.slice(0, rest.indexOf(">") + 1) : rest[0];
            if (seen[next] !== undefined) {
                out[seen[next]].label = "More…";
                continue;
            }
            seen[next] = out.length;
            out.push({
                key: shownKey(next),
                label: next === rest ? labels[table[k]] ?? table[k] : "More…"
            });
        }
        out.sort((a, b) => a.key.toLowerCase() < b.key.toLowerCase() ? -1 : a.key.toLowerCase() > b.key.toLowerCase() ? 1 : a.key < b.key ? 1 : a.key > b.key ? -1 : 0);
        rows = out;
        let longKey = "", longLabel = "";
        for (const r of out) {
            if (r.key.length > longKey.length)
                longKey = r.key;
            if (r.label.length > longLabel.length)
                longLabel = r.label;
        }
        keyMetrics.text = longKey;
        labelMetrics.text = longLabel;
        if (!open)
            hold.restart();
    }

    onChainChanged: refresh()

    visible: t > 0
    width: grid.width + 32
    height: header.height + grid.height + 34
    radius: Theme.radius
    color: Theme.bgDim
    border.width: 1
    border.color: Theme.edge
    opacity: t
    transform: Translate {
        y: Math.round((1 - which.t) * Motion.shift)
    }

    Behavior on t {
        NumberAnimation {
            duration: which.open ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    Timer {
        id: hold
        interval: 300
        onTriggered: which.open = which.chain !== ""
    }

    TextMetrics {
        id: keyMetrics
        font.family: Theme.mono
        font.pixelSize: Theme.sizeSmall
    }

    TextMetrics {
        id: labelMetrics
        font.family: Theme.sans
        font.pixelSize: Theme.sizeSmall
    }

    Text {
        id: header
        x: 16
        y: 12
        width: Math.min(implicitWidth, which.width - 32)
        elide: Text.ElideRight
        text: which.win.countText + which.chain
        color: Theme.number
        font.family: Theme.mono
        font.pixelSize: Theme.sizeSmall
    }

    Grid {
        id: grid

        x: 16
        y: header.y + header.height + 10
        columnSpacing: 20
        rowSpacing: 6
        flow: Grid.TopToBottom
        rows: Math.ceil(which.rows.length / which.columns)

        Repeater {
            model: which.rows

            Row {
                id: cell

                required property var modelData

                width: which.cellWidth
                spacing: 10

                Text {
                    id: cellKey
                    width: Math.ceil(keyMetrics.advanceWidth)
                    text: cell.modelData.key
                    textFormat: Text.PlainText
                    color: Theme.accent
                    font.family: Theme.mono
                    font.pixelSize: Theme.sizeSmall
                }

                Text {
                    width: Math.min(implicitWidth, cell.width - cellKey.width - cell.spacing)
                    elide: Text.ElideRight
                    text: cell.modelData.label
                    color: cell.modelData.label === "More…" ? Theme.fgDim : Theme.fg
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeSmall
                }
            }
        }
    }
}
