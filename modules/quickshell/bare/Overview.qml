import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "root:/singletons"

Drop {
    id: root

    property var rows: []
    property var lanes: []
    property string sel: ""
    property string dragged: ""
    property bool dropped: false
    property bool grab: true
    property var pending: []
    property point dragAt: Qt.point(0, 0)
    property point grabAt: Qt.point(0, 0)
    property var aim: null
    property string home: ""
    property string special: ""
    property bool fresh: false
    property var lost: []
    property var last: null
    readonly property bool open: Mode.overview && rows.length > 0

    readonly property int widest: rows.reduce((a, r) => Math.max(a, root.groups(r).length), 0) + 1
    readonly property int cell: Math.max(28, Math.min(Theme.themeSize * 10, Math.floor(root.availH / (rows.length + 1) / 1.2), Math.floor((root.availW - labelWidth.advanceWidth - 40) / root.widest / 1.2 / root.aspect)))
    readonly property int availW: (screen ? screen.width : 1920) - pad * 4
    readonly property int availH: Math.round((screen ? screen.height : 1080) * 0.8) - Theme.themeSize * 7 - Mode.barHeight
    readonly property int gap: Math.round(cell * 0.2)
    readonly property real aspect: rows.length > 0 && rows[0].vh > 0 ? rows[0].vw / rows[0].vh : 16 / 9
    readonly property int cellW: Math.round(cell * aspect)
    readonly property int pitch: cellW + gap
    readonly property int nextId: rows.reduce((a, r) => Math.max(a, r.id), 0) + 1
    readonly property var chosen: rows.reduce((a, r) => a.concat(r.wins), []).find(w => w.addr === root.sel) ?? null

    shown: root.open
    dismissable: true
    bodyWidth: card.width
    bodyHeight: card.height
    title: "overview"
    sub: root.chosen ? Menu.short(root.chosen.cls) + (root.chosen.title ? ": " + Menu.line(root.chosen.title) : "") : ""
    WlrLayershell.namespace: "quickshell-bare-overview"
    WlrLayershell.keyboardFocus: root.grab && !root.yielded && Mode.overview ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onDismissed: Mode.overview = false
    onOpenChanged: if (open)
        card.forceActiveFocus()
    onRowsChanged: if (fresh && rows.length)
        freshEnd.restart()

    Connections {
        target: Mode
        function onOverviewChanged() {
            root.home = "";
            if (Mode.overview) {
                clearRows.stop();
                root.fresh = true;
                root.lost = [];
                root.last = null;
                reader.running = true;
                lostReader.running = true;
            } else
                clearRows.restart();
        }
    }

    Timer {
        id: clearRows
        interval: Motion.exit + 30
        onTriggered: root.rows = []
    }

    Timer {
        id: freshEnd
        interval: Motion.enter
        onTriggered: root.fresh = false
    }

    Process {
        id: reader
        command: ["sh", "-c", "printf '[%s,%s]' \"$(hyprctl -j clients)\" \"$(hyprctl -j monitors)\""]
        stdout: StdioCollector {
            onStreamFinished: if (Mode.overview)
                root.build(JSON.parse(text))
        }
    }

    Process {
        id: lostReader
        command: ["system-manager", "lost"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lost = JSON.parse(text || "[]");
                if (!Mode.overview || !lost.length)
                    return;
                root.lost = lost;
                if (root.last)
                    root.build(root.last);
            }
        }
    }

    function surface(addr) {
        const hex = addr.replace(/^0x/, "").toLowerCase();
        return Wm.api.toplevels.values.find(t => (t.address ?? "").replace(/^0x/, "").toLowerCase() === hex)?.wayland ?? null;
    }

    function build(data) {
        root.last = data;
        const [clients, monitors] = data;
        const lost = root.lost;
        const mons = {};
        const byWs = {};
        const add = (id, name, m) => byWs[id] || (byWs[id] = { id, name, m, wins: [] });
        let here = 0;
        for (const m of monitors) {
            mons[m.id] = m;
            add(m.activeWorkspace.id, m.activeWorkspace.name, m);
            if (m.focused) {
                here = m.activeWorkspace.id;
                root.special = m.specialWorkspace.name.replace("special:", "");
            }
        }
        let focused = "";
        const first = root.home === "";
        for (const c of clients) {
            const m = mons[c.monitor];
            if (!m || !c.mapped || c.hidden || c.workspace.id < 0)
                continue;
            add(c.workspace.id, c.workspace.name, m).wins.push({
                addr: c.address,
                label: Menu.short(c.class),
                cls: c.class,
                title: c.title,
                icon: Quickshell.iconPath(DesktopEntries.heuristicLookup(c.class)?.icon || c.class.toLowerCase(), true),
                tabs: c.grouped.length,
                x: c.at[0] - m.x,
                y: c.at[1] - m.y,
                w: c.size[0],
                h: c.size[1],
                floating: c.floating,
                focused: c.focusHistoryID === 0
            });
            if (c.focusHistoryID === 0)
                focused = c.address;
        }
        const rows = Object.values(byWs).map(r => {
            const vw = r.m.width / r.m.scale;
            const vh = r.m.height / r.m.scale;
            r.wins.sort((a, b) => a.x - b.x || a.y - b.y);
            return {
                label: r.name.replace("special:", ""),
                current: r.id === here,
                vw,
                vh,
                wins: r.wins,
                id: r.id
            };
        });
        rows.sort((a, b) => a.id - b.id);
        const m = monitors.find(o => o.focused) ?? monitors[0];
        if (lost.length && m)
            rows.unshift({
                label: "lost",
                lost: true,
                vw: m.width / m.scale,
                vh: m.height / m.scale,
                id: -1,
                wins: lost.map((o, i) => ({
                    addr: "x11:" + o.id,
                    lost: true,
                    label: Menu.short(o.cls),
                    cls: o.cls,
                    title: o.title,
                    icon: Quickshell.iconPath(DesktopEntries.heuristicLookup(o.cls)?.icon || o.cls.toLowerCase(), true),
                    tabs: 0,
                    x: i - lost.length,
                    y: 0,
                    w: 0,
                    h: 0,
                    floating: true,
                    focused: false
                }))
            });
        if (first)
            root.home = focused || "none";
        root.lanes = [];
        const cur = rows.find(r => r.current);
        if (!rows.some(r => r.wins.some(w => w.addr === root.sel)))
            root.sel = focused || (cur?.wins[0] ?? rows.find(r => r.wins.length)?.wins[0])?.addr || "";
        root.rows = rows;
    }

    function move(dx, dy) {
        let r = rows.findIndex(row => row.wins.some(w => w.addr === sel));
        if (r < 0)
            return;
        const wins = rows[r].wins;
        const i = wins.findIndex(w => w.addr === sel);
        const w = wins[i];
        if (dx) {
            if (wins[i + dx])
                sel = wins[i + dx].addr;
            return;
        }
        const column = wins.filter(o => !o.floating && !w.floating && o.x === w.x);
        const k = column.findIndex(o => o.addr === sel);
        if (column[k + dy]) {
            sel = column[k + dy].addr;
            return;
        }
        const cx = w.x + w.w / 2;
        for (r += dy; r >= 0 && r < rows.length; r += dy) {
            let best = null;
            let d = Infinity;
            for (const o of rows[r].wins) {
                const e = Math.abs(o.x + o.w / 2 - cx) * 10000 + (dy > 0 ? o.y : -o.y);
                if (e < d) {
                    d = e;
                    best = o;
                }
            }
            if (best) {
                sel = best.addr;
                return;
            }
        }
    }

    function columns(row) {
        return [...new Set(row.wins.filter(w => !w.floating).map(w => w.x))].sort((a, b) => a - b);
    }

    function shift(addr, steps) {
        if (!steps)
            return;
        root.run([`hl.dsp.focus{ window = "address:${addr}" }`]
            .concat(Array(Math.abs(steps)).fill(`hl.dsp.layout("swapcol ${steps < 0 ? "l" : "r"}")`)));
    }

    function run(dispatches) {
        root.pending = dispatches.concat(root.home !== "none" ? [`hl.dsp.focus{ window = "address:${root.home}" }`] : []);
        root.grab = false;
        released.restart();
    }

    Timer {
        id: released
        interval: 40
        onTriggered: {
            for (const d of root.pending)
                Wm.api.dispatch(d);
            root.pending = [];
            root.grab = true;
            card.forceActiveFocus();
            reread.restart();
        }
    }

    function send(addr, ws) {
        root.sel = addr;
        root.run([`hl.dsp.window.move{ workspace = ${ws}, window = "address:${addr}" }`]);
    }

    function nudge(dx, dy) {
        const r = rows.findIndex(row => row.wins.some(w => w.addr === sel));
        if (r < 0 || rows[r].lost)
            return;
        if (dx) {
            const w = rows[r].wins.find(o => o.addr === sel);
            const cols = root.columns(rows[r]);
            const slot = cols.indexOf(w.x) + dx;
            if (w.floating || slot < 0 || slot >= cols.length)
                return;
            root.reorder(r, sel, slot);
            return root.shift(sel, dx);
        }
        const next = rows[r + dy]?.lost ? null : rows[r + dy];
        const target = next?.id ?? rows[r].id + dy;
        if (target <= 0)
            return;
        if (next)
            root.carry(r, r + dy, sel);
        root.send(sel, target);
    }

    function groups(row) {
        const out = [];
        for (const w of row.wins) {
            const g = !w.floating && out.find(o => !o[0].floating && o[0].x === w.x);
            if (g)
                g.push(w);
            else
                out.push([w]);
        }
        return out;
    }

    function where(addr) {
        for (let r = 0; r < rows.length; r++) {
            const gs = root.groups(rows[r]);
            const g = gs.findIndex(o => o.some(w => w.addr === addr));
            if (g >= 0)
                return { r, g, solo: gs[g].length === 1, win: gs[g].find(w => w.addr === addr) };
        }
        return null;
    }

    function slotOf(r, gi) {
        if (!root.dragged)
            return gi;
        const src = root.where(root.dragged);
        let i = gi;
        if (src && src.r === r && src.solo && gi > src.g)
            i--;
        if (root.aim && root.aim.lane === r && i >= root.aim.slot)
            i++;
        return i;
    }

    function aimAt(addr, sx, sy) {
        const src = root.where(addr);
        if (!src)
            return null;
        const lane = root.lanes.findIndex(l => {
            const p = l?.mapFromItem(null, sx, sy);
            return p && p.y >= -root.gap / 2 && p.y < l.height + root.gap / 2;
        });
        if (lane < 0 || rows[lane]?.lost || rows[src.r].lost)
            return null;
        if (lane === rows.length)
            return { lane, from: src.r, cross: true, ws: root.nextId, slot: 0 };
        if (lane !== src.r)
            return { lane, from: src.r, cross: true, ws: rows[lane].id, slot: root.groups(rows[lane]).length };
        if (src.win.floating || !src.solo)
            return null;
        const gs = root.groups(rows[lane]);
        const others = gs.filter((g, i) => i !== src.g);
        const x = root.lanes[lane].mapFromItem(null, sx, sy).x;
        const slot = Math.max(0, Math.min(others.length, Math.floor((x + root.gap / 2) / root.pitch)));
        const col = others.slice(0, slot).filter(g => !g[0].floating).length;
        return { lane, from: src.r, cross: false, slot, col, steps: col - root.columns(rows[lane]).indexOf(src.win.x) };
    }

    function width(row, x) {
        return row.wins.filter(w => !w.floating && w.x === x).reduce((a, w) => Math.max(a, w.w), 0);
    }

    function drop(addr, sx, sy) {
        const t = root.aimAt(addr, sx, sy);
        if (!t)
            return;
        if (t.cross) {
            if (t.lane < rows.length)
                root.carry(t.from, t.lane, addr);
            return root.send(addr, t.ws);
        }
        if (!t.steps)
            return;
        root.reorder(t.from, addr, t.col);
        root.shift(addr, t.steps);
    }

    function reorder(r, addr, slot) {
        const row = rows[r];
        const xs = root.columns(row);
        const gap = xs.length > 1 ? xs[1] - xs[0] - root.width(row, xs[0]) : 0;
        const mine = row.wins.find(w => w.addr === addr).x;
        const order = xs.filter(x => x !== mine);
        order.splice(slot, 0, mine);
        const moved = {};
        let at = xs[0];
        for (const x of order) {
            moved[x] = at;
            at += root.width(row, x) + gap;
        }
        const wins = row.wins.map(w => w.floating ? w : Object.assign({}, w, { x: moved[w.x] }));
        root.patch(r, Object.assign({}, row, { wins }));
    }

    function carry(from, to, addr) {
        const w = rows[from].wins.find(o => o.addr === addr);
        const dest = rows[to];
        const xs = root.columns(dest);
        const end = xs.length ? xs[xs.length - 1] + root.width(dest, xs[xs.length - 1]) + 16 : 0;
        root.patch(from, Object.assign({}, rows[from], { wins: rows[from].wins.filter(o => o.addr !== addr) }));
        root.patch(to, Object.assign({}, dest, { wins: dest.wins.concat([Object.assign({}, w, { x: end, y: 0, floating: false })]) }));
    }

    function patch(r, row) {
        const next = rows.slice();
        next[r] = row;
        root.lanes = [];
        root.rows = next;
    }

    Timer {
        id: reread
        interval: 150
        onTriggered: if (Mode.overview)
            reader.running = true
    }

    function pick(addr) {
        const row = rows.find(r => r.wins.some(w => w.addr === addr));
        Mode.overview = false;
        if (!row)
            return;
        if (row.lost)
            return Menu.spawn(["system-manager", "lost", addr.slice(4)]);
        if (root.special)
            Wm.api.dispatch(`hl.dsp.workspace.toggle_special("${root.special}")`);
        Wm.focusWindow(addr);
    }

    TextMetrics {
        id: labelWidth
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        text: root.rows.some(r => r.lost) ? "lost" : "000"
    }

    Item {
        id: card
        width: body.implicitWidth
        height: body.implicitHeight
        focus: true

        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Escape && root.dragged) {
                root.dragged = "";
                root.dropped = true;
                root.aim = null;
            } else if (k === Qt.Key_Escape)
                Mode.overview = false;
            else if (k === Qt.Key_Return || k === Qt.Key_Enter)
                root.pick(root.sel);
            else if (event.modifiers & Qt.ShiftModifier && (k === Qt.Key_Left || k === Qt.Key_H))
                root.nudge(-1, 0);
            else if (event.modifiers & Qt.ShiftModifier && (k === Qt.Key_Right || k === Qt.Key_L))
                root.nudge(1, 0);
            else if (event.modifiers & Qt.ShiftModifier && (k === Qt.Key_Up || k === Qt.Key_K))
                root.nudge(0, -1);
            else if (event.modifiers & Qt.ShiftModifier && (k === Qt.Key_Down || k === Qt.Key_J))
                root.nudge(0, 1);
            else if (k === Qt.Key_Left || k === Qt.Key_H)
                root.move(-1, 0);
            else if (k === Qt.Key_Right || k === Qt.Key_L)
                root.move(1, 0);
            else if (k === Qt.Key_Up || k === Qt.Key_K)
                root.move(0, -1);
            else if (k === Qt.Key_Down || k === Qt.Key_J)
                root.move(0, 1);
            else
                return;
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body
            spacing: root.gap

            Repeater {
                model: root.rows.concat([{ id: root.nextId, label: String(root.nextId), extra: true, wins: [], vw: 0 }])

                Row {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property var groups: root.groups(line.modelData)
                    readonly property bool extra: !!line.modelData.extra
                    readonly property bool target: !!root.aim && root.aim.lane === line.index
                    readonly property int count: line.groups.length
                        - (root.dragged && root.where(root.dragged)?.r === line.index && root.where(root.dragged)?.solo ? 1 : 0)
                        + (line.target ? 1 : 0)
                    property real rise: 1
                    spacing: 24
                    opacity: rise

                    Component.onCompleted: if (root.fresh) {
                        rise = 0;
                        lineIn.start();
                    }

                    SequentialAnimation {
                        id: lineIn
                        NumberAnimation { target: line; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                    }

                    Rectangle {
                        id: tab
                        width: labelWidth.advanceWidth + 16
                        height: root.cell
                        radius: Mode.roundRow
                        anchors.verticalCenter: parent.verticalCenter
                        color: line.modelData.current ? Theme.accent : line.target ? Theme.bgAlt : "transparent"

                        Text {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 4)
                            elide: Text.ElideRight
                            text: line.modelData.label
                            color: line.modelData.current ? Theme.bg : line.extra && !line.target ? Theme.border : Theme.named
                            font.family: Theme.themeMono
                            font.pixelSize: Mode.barFont
                            renderType: Text.NativeRendering
                        }
                    }

                    Item {
                        id: strip
                        width: (line.count + 1) * root.pitch
                        height: root.cell
                        Component.onCompleted: {
                            const l = root.lanes.slice();
                            l[line.index] = strip;
                            root.lanes = l;
                        }

                        Repeater {
                            model: line.groups

                            Item {
                                id: group
                                required property var modelData
                                required property int index
                                readonly property bool lifted: root.dragged !== "" && group.modelData.length === 1 && group.modelData[0].addr === root.dragged
                                readonly property real mid: group.modelData[0].x + group.modelData[0].w / 2
                                x: root.slotOf(line.index, group.index) * root.pitch
                                width: root.cellW
                                height: root.cell
                                opacity: group.lifted ? 0 : 1

                                Behavior on x {
                                    enabled: !root.fresh
                                    NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                                }

                                Column {
                                    spacing: 2

                                    Repeater {
                                        model: group.modelData

                                        Rectangle {
                                            id: tile
                                            required property var modelData
                                            readonly property var win: modelData
                                            readonly property real onscreen: group.mid > 0 && group.mid < line.modelData.vw ? 1 : 0.45
                                            width: root.cellW
                                            height: Math.floor((root.cell - 2 * (group.modelData.length - 1)) / group.modelData.length)
                                            readonly property bool chosen: tile.win.addr === root.sel
                                            color: tile.win.focused ? Theme.bgAlt : Theme.bg
                                            opacity: root.dragged === tile.win.addr ? 0.3 : tile.chosen ? 1 : tile.onscreen

                                            readonly property bool captioned: height >= Mode.barFont * 4
                                            radius: Mode.roundRow

                                            Rounded {
                                                anchors.fill: parent

                                                Item {
                                                    anchors.fill: parent
                                                    anchors.bottomMargin: tile.captioned ? caption.height : 0
                                                    clip: true

                                                    ScreencopyView {
                                                        id: shot
                                                        readonly property real ar: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 16 / 9
                                                        x: Math.round((parent.width - width) / 2)
                                                        width: Math.max(parent.width, parent.height * ar)
                                                        height: width / ar
                                                        captureSource: tile.win.addr.startsWith("x11:") ? null : root.surface(tile.win.addr)
                                                        live: false
                                                        paintCursor: false
                                                        visible: hasContent
                                                    }

                                                    Image {
                                                        id: glyph
                                                        anchors.centerIn: parent
                                                        width: Math.round(Math.min(parent.width, parent.height) * 0.56)
                                                        height: width
                                                        visible: !shot.visible && status === Image.Ready
                                                        source: tile.win.icon
                                                        sourceSize: Qt.size(width * 2, height * 2)
                                                        smooth: true
                                                    }
                                                }

                                                Rectangle {
                                                    id: caption
                                                    visible: tile.captioned
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    height: Mode.barFont + 10
                                                    color: tile.chosen ? Theme.accent : Theme.bgDim

                                                    Image {
                                                        id: badge
                                                        x: 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: Mode.barFont
                                                        height: width
                                                        visible: status === Image.Ready
                                                        source: tile.win.icon
                                                        sourceSize: Qt.size(width * 2, height * 2)
                                                        smooth: true
                                                    }

                                                    Text {
                                                        anchors.left: badge.visible ? badge.right : parent.left
                                                        anchors.leftMargin: 6
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: tile.win.tabs > 1 ? 28 : 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: tile.win.title || tile.win.label
                                                        elide: Text.ElideRight
                                                        color: tile.chosen ? Theme.bg : Theme.fgDim
                                                        font.family: Theme.themeMono
                                                        font.pixelSize: Math.round(Mode.barFont * 0.85)
                                                        renderType: Text.NativeRendering
                                                    }
                                                }

                                                Rectangle {
                                                    visible: tile.chosen && !tile.captioned
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    height: 2
                                                    color: Theme.accent
                                                }
                                            }

                                            Text {
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                visible: !tile.captioned && !glyph.visible && !shot.visible
                                                text: tile.win.label
                                                elide: Text.ElideRight
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                color: tile.chosen ? Theme.accent : Theme.fgDim
                                                font.family: Theme.themeMono
                                                font.pixelSize: Math.round(Mode.barFont * 0.85)
                                                renderType: Text.NativeRendering
                                            }

                                            Text {
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 4
                                                visible: tile.win.tabs > 1
                                                text: tile.win.tabs
                                                color: tile.chosen && tile.captioned ? Theme.bg : Theme.fgMuted
                                                font.family: Theme.themeMono
                                                font.pixelSize: Math.round(Mode.barFont * 0.75)
                                                renderType: Text.NativeRendering
                                            }

                                            MouseArea {
                                                property point from: Qt.point(0, 0)
                                                property bool armed: false
                                                anchors.fill: parent
                                                cursorShape: root.dragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                                onPressed: mouse => {
                                                    from = Qt.point(mouse.x, mouse.y);
                                                    armed = true;
                                                    root.dropped = false;
                                                }
                                                onPositionChanged: mouse => {
                                                    if (armed && !tile.win.lost && !root.dragged && !root.dropped && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 6) {
                                                        root.dragged = tile.win.addr;
                                                        root.grabAt = Qt.point(root.cellW / 2, root.cell / 2);
                                                    }
                                                    if (root.dragged !== tile.win.addr)
                                                        return;
                                                    root.dragAt = mapToItem(null, mouse.x, mouse.y);
                                                    root.aim = root.aimAt(root.dragged, root.dragAt.x, root.dragAt.y);
                                                }
                                                onReleased: mouse => {
                                                    const was = armed;
                                                    armed = false;
                                                    if (!was)
                                                        return;
                                                    if (!root.dragged) {
                                                        if (!root.dropped && Math.hypot(mouse.x - from.x, mouse.y - from.y) <= 6)
                                                            root.pick(tile.win.addr);
                                                        return;
                                                    }
                                                    const p = mapToItem(null, mouse.x, mouse.y);
                                                    const addr = root.dragged;
                                                    root.dragged = "";
                                                    root.aim = null;
                                                    root.drop(addr, p.x, p.y);
                                                }
                                                onCanceled: {
                                                    armed = false;
                                                    root.dragged = "";
                                                    root.aim = null;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: line.target
                            x: (root.aim?.slot ?? 0) * root.pitch
                            width: root.cellW
                            height: root.cell
                            radius: Mode.roundRow
                            color: Theme.alpha(Theme.accent, 0.2)
                        }

                        Rectangle {
                            readonly property int at: line.count
                            x: at * root.pitch + (root.cellW - width) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(4, Math.round(root.cell * 0.08))
                            height: width
                            color: Theme.border

                            Behavior on x {
                                enabled: !root.fresh
                                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        parent: root.stage
        readonly property var win: root.rows.reduce((a, r) => a.concat(r.wins), []).find(w => w.addr === root.dragged) ?? null
        visible: root.dragged !== ""
        x: root.dragAt.x - root.grabAt.x
        y: root.dragAt.y - root.grabAt.y
        width: root.cellW
        height: root.cell
        scale: 1.08
        radius: Mode.roundRow
        color: Theme.bgAlt
        border.width: 1
        border.color: Theme.edge

        Image {
            id: ghostGlyph
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.56)
            height: width
            visible: status === Image.Ready
            source: parent.win?.icon ?? ""
            sourceSize: Qt.size(width * 2, height * 2)
            smooth: true
        }

        Text {
            anchors.fill: parent
            anchors.margins: 4
            visible: !ghostGlyph.visible
            text: parent.win?.label ?? ""
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Theme.accent
            font.family: Theme.themeMono
            font.pixelSize: Math.round(Mode.barFont * 0.85)
            renderType: Text.NativeRendering
        }
    }
}
