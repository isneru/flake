import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import "root:/singletons"

Scope {
    id: root
    required property var modelData

    readonly property var mon: Hyprland.monitorFor(root.modelData)
    readonly property int activeWs: mon?.activeWorkspace?.id ?? 0

    readonly property var spaces: Hyprland.workspaces.values
        .filter(w => w.id > 0 && w.monitor === root.mon)
        .sort((a, b) => a.id - b.id)

    readonly property var focused: Hyprland.activeToplevel
    readonly property string title: root.activeHere ? Menu.short(focused?.wayland?.appId ?? "") : ""
    readonly property bool qute: root.activeHere && Qute.running && focused?.wayland?.appId === Qute.appId
    readonly property bool nvim: root.activeHere && Nvim.running
    readonly property bool nvimStatus: root.nvim && Nvim.row === null
    readonly property bool emacs: root.activeHere && Emacs.running
    readonly property bool yazi: root.activeHere && Yazi.running && !root.nvim
    readonly property string monName: root.mon?.name ?? ""
    property string special: root.mon?.lastIpcObject?.specialWorkspace?.name ?? ""

    readonly property bool activeHere: {
        const id = root.focused?.workspace?.id;
        if (id === undefined)
            return false;
        return id < 0 ? root.special !== "" : id === root.activeWs;
    }

    readonly property var columns: {
        const m = root.mon;
        if (!m)
            return [];
        const left = m.x, right = m.x + m.width / (m.scale || 1);
        const byX = {};
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o?.at || o.floating || o.workspace?.id !== root.activeWs)
                continue;
            const c = byX[o.at[0]] ?? (byX[o.at[0]] = { x: o.at[0], w: o.size[0], addr: o.address, focused: false });
            c.focused = c.focused || o.focusHistoryID === 0;
        }
        return Object.values(byX).sort((a, b) => a.x - b.x)
            .map(c => Object.assign(c, { shown: c.x + c.w / 2 > left && c.x + c.w / 2 < right }));
    }
    readonly property bool scrolled: root.columns.some(c => !c.shown)

    property real lockLeft: Lock.grace * 1000

    Timer {
        interval: 50
        running: Lock.dimmed
        repeat: true
        triggeredOnStart: true
        onTriggered: root.lockLeft = Math.max(0, Lock.dimmedAt + Lock.grace * 1000 - Date.now())
    }

    readonly property var tabs: {
        const ids = root.activeHere ? root.focused?.lastIpcObject?.grouped ?? [] : [];
        if (ids.length < 2)
            return [];
        const by = {};
        for (const t of Hyprland.toplevels.values)
            if (t.lastIpcObject?.address)
                by[t.lastIpcObject.address] = t.lastIpcObject;
        const wins = ids.map(a => by[a]).filter(o => o);
        const cls = wins.map(o => Menu.short(o.class));
        const cut = s => s.length > 28 ? s.slice(0, 27).replace(/\s+$/, "") + "\u2026" : s;
        const bare = s => Menu.line(s).replace(/^(?:[\s\u00B7\u2022\u2190-\u2BFF\uE000-\uF8FF]|[\uD83C-\uD83E][\uDC00-\uDFFF])+/, "") || Menu.line(s);
        return wins.map((o, i) => ({
            addr: o.address,
            here: o.address === root.focused?.lastIpcObject?.address,
            label: cut(cls.indexOf(cls[i]) !== cls.lastIndexOf(cls[i]) ? bare(o.title) : cls[i])
        }));
    }

    Timer {
        id: relayout
        interval: 60
        onTriggered: Hyprland.refreshToplevels()
    }

    readonly property var battery: BareState.battery
    readonly property int pct: battery ? Math.round(battery.percentage * 100) : -1
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging

    readonly property color batteryFg: {
        if (root.pct < 0)
            return Theme.fgMuted;
        if (root.charging)
            return Theme.ansiGreen;
        if (root.pct <= 15)
            return Theme.ansiRed;
        if (root.pct <= 30)
            return Theme.ansiYellow;
        return Theme.fg;
    }

    property string uptimeText: ""
    property string popKind: ""
    readonly property bool popOpen: pop.open

    function pick(source) {
        PaletteState.show(source);
    }

    function popAt(item) {
        return item.mapToItem(null, item.width / 2, 0).x;
    }

    function openPop(kind, x, toggle) {
        if (toggle && root.popOpen && root.popKind === kind) {
            pop.close();
            return;
        }
        root.popKind = kind;
        pop.anchor = x;
        root.refreshPop();
    }

    function refreshPop() {
        if (root.popKind === "clock")
            return;
        pop.image = "";
        pop.lines = root.linesFor(root.popKind);
    }

    function eta(s) {
        return s >= 3600 ? Math.floor(s / 3600) + "h " + Math.floor(s % 3600 / 60) + "m" : Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    function linesFor(kind) {
        switch (kind) {
        case "downloads":
            if (!Downloads.count)
                return ["no downloads"];
            return Downloads.items.map(d => `"${d.name}" `
                + (d.total > 0 ? Math.floor(100 * d.done / d.total) + "%" : Downloads.fmtBytes(d.done ?? 0))
                + (d.speed > 0 ? `  ${Downloads.fmtBytes(d.speed)}/s` : "")
                + (d.eta !== null && d.eta !== undefined ? `  ${root.eta(d.eta)} left` : ""));
        }
        return [kind];
    }

    Timer {
        interval: 1000
        running: root.popOpen && root.popKind !== "clock"
        repeat: true
        onTriggered: root.refreshPop()
    }

    Connections {
        target: pop
        function onVisibleChanged(): void {
            if (pop.visible)
                return;
            root.popKind = "";
        }
    }

    Connections {
        target: Mode
        function onPopRequested(kind): void {
            if (kind === "")
                pop.close();
            else if ((Hyprland.focusedMonitor?.name ?? "") === root.monName)
                root.openPop(kind, bar.width / 2, false);
        }
    }

    function agenda(): void {
        const d = new Date();
        pop.anchor = clock.mapToItem(null, clock.width / 2, 0).x;
        pop.lines = [
            Qt.formatDateTime(d, "dddd d MMMM yyyy"),
            Qt.formatDateTime(d, "HH:mm:ss"),
            root.uptimeText
        ].filter(l => l !== "");
    }

    Process {
        id: uptime
        command: ["uptime", "-p"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.uptimeText = text.trim();
                if (root.popKind === "clock")
                    root.agenda();
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event): void {
            if (["activewindowv2", "openwindow", "closewindow", "movewindowv2", "changefloatingmode", "workspacev2", "fullscreen", "togglegroup", "moveintogroup", "moveoutofgroup", "windowtitlev2", "renameworkspace"].includes(event.name))
                relayout.restart();
            if (event.name !== "activespecialv2")
                return;
            const args = event.parse(3);
            if (args[2] !== root.monName)
                return;
            root.special = args[1];
        }
    }

    Pop {
        id: pop
        screen: root.modelData
    }

    Clawd {
        id: clawd
        modelData: root.modelData
        rightInset: status.width + 8
        room: bar.width - left.width - status.width - 16
    }

    Dock {
        id: dock
        modelData: root.modelData
        barDrag: drop.containsDrag
    }

    PanelWindow {
        id: bar

        screen: root.modelData
        color: Mode.alpha(Theme.bgDim, 0.80)
        implicitHeight: Mode.barHeight

        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        WlrLayershell.namespace: "quickshell-bare-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        IdleInhibitor {
            window: bar
            enabled: BareState.idleInhibit
        }

        Rectangle {
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: drop.containsDrag ? Theme.accent : Theme.border
        }

        Rectangle {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(parent.width * root.lockLeft / (Lock.grace * 1000))
            height: 2
            visible: Lock.dimmed
            color: Theme.warning
        }

        DropArea {
            id: drop
            anchors.fill: parent
            onEntered: drag => {
                drag.accepted = drag.hasUrls || drag.hasText;
                dock.describe(drag);
            }
            onDropped: drop => drop.accepted = false
        }

        TextMetrics {
            id: barCell
            font.family: Theme.themeMono
            font.pixelSize: Mode.barFont
            text: "0"
        }

        Row {
            id: left
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.bottom: parent.bottom

            Item {
                id: picker
                readonly property int cap: 3
                readonly property int mid: Math.floor(cap / 2)
                readonly property real cellW: Math.round(barCell.advanceWidth * 3) + 16
                readonly property int at: {
                    const i = root.spaces.findIndex(w => w.id === root.activeWs);
                    return i >= 0 ? i : root.spaces.length;
                }
                readonly property int target: Math.max(0, Math.min(at - mid, root.spaces.length - cap))
                readonly property int restCell: at - target
                property real pos: target
                property real slot: restCell

                function fade(c) {
                    const out = c < 0 ? -c : Math.max(0, c - (cap - 1));
                    return Math.max(0, 1 - out * 1.6) * Math.max(0.3, 1 - Math.abs(c - slot) * 0.25);
                }

                width: Math.max(1, Math.min(cap, root.spaces.length - pos)) * cellW
                height: parent.height
                clip: true

                Behavior on pos {
                    NumberAnimation {
                        duration: Math.min(420, 170 + 60 * Math.abs(picker.target - picker.pos))
                        easing.type: Motion.curve
                    }
                }
                Behavior on slot {
                    NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                }

                Repeater {
                    id: spaceSegs
                    model: root.spaces
                    Seg {
                        required property var modelData
                        required property int index
                        readonly property bool here: modelData.id === root.activeWs && root.special === ""
                        readonly property real c: index - picker.pos
                        x: Math.round(c * picker.cellW + (picker.cellW - width) / 2)
                        opacity: picker.fade(c)
                        visible: opacity > 0
                        text: ` ${modelData.id} `
                        fg: here ? Theme.accent : (modelData.toplevels.values.length ? Theme.fg : Theme.fgMuted)
                        onClicked: Hyprland.dispatch(`hl.dsp.focus{ workspace = ${modelData.id} }`)
                    }
                }
            }

            Repeater {
                id: tabSegs
                model: root.tabs
                Seg {
                    required property var modelData
                    animated: false
                    text: modelData.label
                    fg: modelData.here ? Theme.accent : Theme.fgDim
                    onClicked: Hyprland.dispatch(`hl.dsp.focus{ window = "address:${modelData.addr}" }`)
                }
            }

            Seg {
                animated: false
                text: root.title ? root.title.slice(0, 72) : ""
                fg: Theme.fgDim
                shown: root.title !== "" && !root.tabs.length && !root.qute && !root.yazi && !root.nvim && !root.emacs
                onClicked: root.pick("windows")
            }

            Seg {
                animated: false
                shown: root.qute
                richText: true
                minChars: 6
                text: `<b>${Qute.modeName}</b>`
                fg: Qute.modeColor
                interactive: Qute.mode !== "normal"
                onClicked: Qute.send(":mode-leave")
            }

            Seg {
                animated: false
                shown: root.qute
                richText: true
                text: `<font color="${Qute.state.back ? Theme.fg : Theme.fgMuted}">&lt;</font>`
                interactive: Qute.state.back === true
                onClicked: Qute.send(":back")
            }

            Seg {
                animated: false
                shown: root.qute
                richText: true
                text: `<font color="${Qute.state.forward ? Theme.fg : Theme.fgMuted}">&gt;</font>`
                interactive: Qute.state.forward === true
                onClicked: Qute.send(":forward")
            }

            Seg {
                animated: false
                shown: root.qute
                text: Qute.scrollLabel
                onClicked: Qute.send(Qute.scroll <= 0 ? ":scroll-to-perc" : ":scroll-to-perc 0")
            }

            Seg {
                animated: false
                shown: root.qute
                minChars: 1 + 2 * String(Qute.state.tabs ?? 0).length
                text: `${Qute.state.tab ?? 0}/${Qute.state.tabs ?? 0}`
                onClicked: Qute.send(":cmd-set-text -s :tab-select")
            }

            Seg {
                animated: false
                shown: root.qute && Qute.url !== ""
                text: Qute.elide(Qute.url, 64)
                fg: Qute.urlColor
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => Qute.send(button === Qt.RightButton ? ":yank" : ":cmd-set-text :open {url:pretty}")
            }

            Seg {
                animated: false
                shown: root.qute && Qute.state.private === true
                text: "private"
                fg: Theme.accent
                interactive: false
            }

            Seg {
                animated: false
                shown: root.qute && Qute.match !== null
                minChars: Qute.match ? 7 + 2 * String(Qute.match[1]).length : 0
                text: Qute.match ? `match ${Qute.match[0]}/${Qute.match[1]}` : ""
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => Qute.send(button === Qt.RightButton ? ":search-prev" : ":search-next")
            }

            Seg {
                animated: false
                shown: root.qute && Qute.loading
                minChars: 9
                text: `load ${Qute.state.progress ?? 0}%`
                fg: Theme.accent
                onClicked: Qute.send(":stop")
            }

            Seg {
                animated: false
                shown: root.qute && Qute.keys !== ""
                text: Qute.keys
                onClicked: Qute.send(":clear-keychain")
            }

            Seg {
                animated: false
                shown: root.yazi
                minChars: 1 + 2 * String(Yazi.files).length
                text: `${Math.min(Yazi.cursor + 1, Yazi.files)}/${Yazi.files}`
                interactive: false
            }

            Seg {
                animated: false
                shown: root.yazi
                text: Yazi.percentLabel
                onClicked: Yazi.send("arrow", Yazi.cursor === 0 ? "bot" : "top")
            }

            Seg {
                animated: false
                shown: root.yazi && Yazi.permRich !== ""
                richText: true
                text: Yazi.permRich
                interactive: false
            }

            Seg {
                animated: false
                shown: root.yazi && (Yazi.state.size ?? "") !== ""
                minChars: 6
                text: Yazi.state.size ?? ""
                interactive: false
            }

            Seg {
                animated: false
                shown: root.yazi && (Yazi.state.name ?? "") !== ""
                text: Qute.elide(Yazi.state.name ?? "", 64)
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => button === Qt.RightButton ? Yazi.send("copy", "path") : Yazi.send("rename", "--cursor=before_ext")
            }

            Seg {
                animated: false
                shown: root.yazi && Yazi.mode !== "normal"
                tight: true
                text: Yazi.mode.toUpperCase()
                fg: Theme.bg
                fill: Theme.ansiRed
                onClicked: Yazi.send("escape", "--visual")
            }

            Seg {
                animated: false
                shown: root.yazi && Yazi.tasks > 0
                text: `${Yazi.state.percent !== undefined ? Yazi.state.percent + "%, " : ""}${Yazi.tasks} left`
                fg: (Yazi.state.failed ?? 0) > 0 ? Theme.ansiRed : Theme.accent
                onClicked: Yazi.send("tasks:show")
            }

            Seg {
                animated: false
                shown: root.nvimStatus
                richText: true
                text: `<b>${Nvim.mode}</b>`
                fg: Nvim.modeColor
                interactive: Nvim.mode !== "NORMAL"
                onClicked: Nvim.send("<C-\\><C-n>")
            }

            Seg {
                animated: false
                shown: root.nvimStatus && (Nvim.state.file ?? "") !== ""
                text: Qute.elide(Nvim.state.file ?? "", 64)
                interactive: false
            }

            Seg {
                animated: false
                shown: root.nvimStatus && (Nvim.state.branch ?? "") !== ""
                text: Nvim.state.branch ?? ""
                fg: Nvim.modeColor
                interactive: false
            }

            Seg {
                animated: false
                shown: root.nvimStatus
                text: Nvim.state.diagnostics ?? ""
                fg: Nvim.modeColor
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => Nvim.send(`<Cmd>lua vim.diagnostic.jump({ count = ${button === Qt.RightButton ? -1 : 1}, float = true })<CR>`)
            }

            Seg {
                animated: false
                shown: root.nvimStatus && (Nvim.state.search ?? "") !== ""
                text: Nvim.state.search ?? ""
                fg: Theme.fgDim
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => Nvim.send(button === Qt.RightButton ? "<C-\\><C-n>N" : "<C-\\><C-n>n")
            }

            Seg {
                animated: false
                shown: root.nvimStatus
                minChars: 11 + String(Nvim.state.lines ?? 0).length
                text: Nvim.state.position ?? ""
                fg: Theme.fgDim
                onClicked: Nvim.send("<C-\\><C-n>:")
            }

            Repeater {
                model: ["indent", "encoding", "eol", "language", "formatter"]
                Seg {
                    animated: false
                    required property string modelData
                    shown: root.nvimStatus && (Nvim.state[modelData] ?? "") !== ""
                    text: Nvim.state[modelData] ?? ""
                    fg: Theme.fgDim
                    interactive: false
                }
            }

            Seg {
                animated: false
                id: nvimRow
                shown: root.nvim && Nvim.row !== null
                html: true
                text: Nvim.rich(Math.max(8, Math.floor((bar.width - status.width - 16 - nvimRow.x - nvimRow.pad * 2) / barCell.advanceWidth)))
                interactive: Nvim.row?.cursor === null
                onClicked: Nvim.click()
            }

            Seg {
                animated: false
                shown: root.emacs && Emacs.mode !== ""
                richText: true
                text: `<b>${Emacs.mode}</b>`
                fg: Emacs.modeColor
                interactive: Emacs.mode === "INSERT"
                onClicked: Emacs.click("mode", Qt.LeftButton)
            }

            Seg {
                animated: false
                shown: root.emacs && (Emacs.state.file ?? "") !== ""
                text: Qute.elide(Emacs.state.file ?? "", 64)
                interactive: false
            }

            Seg {
                animated: false
                shown: root.emacs && (Emacs.state.branch ?? "") !== ""
                text: Emacs.state.branch ?? ""
                fg: Theme.accent
                interactive: false
            }

            Seg {
                animated: false
                shown: root.emacs && (Emacs.state.diagnostics ?? "") !== ""
                text: Emacs.state.diagnostics ?? ""
                fg: Theme.accent
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => Emacs.click("diagnostics", button)
            }

            Seg {
                animated: false
                shown: root.emacs && (Emacs.state.search ?? "") !== ""
                text: Emacs.state.search ?? ""
                fg: Theme.fgDim
                interactive: false
            }

            Seg {
                animated: false
                shown: root.emacs
                minChars: 11 + String(Emacs.state.lines ?? 0).length
                text: Emacs.state.position ?? ""
                fg: Theme.fgDim
                onClicked: Emacs.click("position", Qt.LeftButton)
            }

            Repeater {
                model: ["indent", "encoding", "eol", "language", "formatter"]
                Seg {
                    animated: false
                    required property string modelData
                    shown: root.emacs && (Emacs.state[modelData] ?? "") !== ""
                    text: Emacs.state[modelData] ?? ""
                    fg: Theme.fgDim
                    interactive: false
                }
            }
        }

        MouseArea {
            x: clawd.stripX
            width: clawd.stripWidth
            height: parent.height
            visible: clawd.visible
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? clawd.dismissAt(mouse.x) : clawd.clickAt(mouse.x)
        }

        Rectangle {
            readonly property Item seg: {
                for (let i = 0; i < spaceSegs.count; i++) {
                    const it = spaceSegs.itemAt(i);
                    if (it && it.here)
                        return it;
                }
                return null;
            }
            visible: !!seg
            x: seg ? left.x + picker.x + picker.restCell * picker.cellW + Math.round((picker.cellW - seg.width) / 2) + seg.pad : 0
            width: seg ? seg.width - seg.pad * 2 : 0
            height: 2
            color: Theme.accent

            Behavior on x {
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
            Behavior on width {
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
        }

        Rectangle {
            readonly property Item seg: {
                for (let i = 0; i < tabSegs.count; i++) {
                    const it = tabSegs.itemAt(i);
                    if (it && it.modelData.here)
                        return it;
                }
                return null;
            }
            visible: !!seg
            x: seg ? left.x + seg.x + seg.pad : 0
            width: seg ? seg.width - seg.pad * 2 : 0
            height: 2
            color: Theme.accent

            Behavior on x {
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
            Behavior on width {
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
        }

        Row {
            id: status
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.bottom: parent.bottom

            Seg {
                shown: Lock.dimmed
                text: `locking in ${Math.max(1, Math.ceil(root.lockLeft / 1000))}`
                fg: Theme.bg
                fill: Theme.warning
                onClicked: Lock.undim()
            }

            Seg {
                shown: BareState.webcam !== ""
                text: BareState.webcam === "front" ? "webcam front" : "webcam"
                fg: Theme.ansiRed
                onClicked: Quickshell.execDetached(["system-manager", "phone", "screen", "camera", "off"])
            }

            Seg {
                shown: BareState.recording
                text: `rec ${BareState.fmt(BareState.recElapsed)}`
                fg: Theme.ansiRed
                onClicked: Quickshell.execDetached(["system-manager", "rec"])
            }

            Seg {
                readonly property var run: LocalSend.running
                readonly property var got: LocalSend.arrival?.files ?? []
                shown: text !== ""
                text: run ? `${run.dir === "in" ? "receiving" : "sending"} ${Math.floor(100 * run.sent / Math.max(1, run.total))}%`
                    : LocalSend.waiting ? `waiting for ${LocalSend.waiting.peer}`
                    : LocalSend.unseen ? `received ${got.length === 1 ? got[0].name : got.length + " files"}` : ""
                fg: !run && LocalSend.waiting ? Theme.fgMuted : Theme.accent
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => {
                    if (button === Qt.RightButton && LocalSend.unseen && !run)
                        LocalSend.unseen = false;
                    else
                        LocalSend.openStrip();
                }
            }

            Seg {
                shown: Discord.call
                text: "vc"
                fg: Discord.speaking ? Theme.accent : Theme.fgMuted
                onClicked: Hyprland.dispatch(`hl.dsp.workspace.toggle_special("pad")`)
            }

            Seg {
                id: dlSeg
                keepsPop: true
                shown: Downloads.count > 0
                text: `downloading ${Downloads.label}`
                fg: Theme.accent
                onHoveredChanged: {
                    if (hovered)
                        root.openPop("downloads", root.popAt(dlSeg), false);
                    else if (root.popKind === "downloads")
                        pop.close();
                }
            }

            Seg {
                id: agendaSeg
                shown: Agenda.flash && !!Agenda.nextEvent
                text: `${Agenda.nextEvent?.short ?? Agenda.nextEvent?.title ?? ""} in ${Agenda.minutesTo}m`
                fg: Agenda.nextEvent?.color ?? Theme.accent
                onClicked: root.pick("calendar")

                SequentialAnimation on opacity {
                    running: agendaSeg.visible
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) agendaSeg.opacity = 1
                    NumberAnimation { to: 0.4; duration: 1000; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 1000; easing.type: Easing.InOutSine }
                }
            }

            Seg {
                shown: Rebuild.busy || Rebuild.unseen
                text: Rebuild.phase === "building" ? `switch ${Rebuild.percent}%`
                    : Rebuild.phase === "evaluating" ? "switch evaluating"
                    : Rebuild.phase === "password" ? "switch needs password"
                    : Rebuild.phase === "activating" ? "activating"
                    : Rebuild.failed ? "switch failed" : "switched"
                fg: Rebuild.failed ? Theme.error : Rebuild.phase === "evaluating" ? Theme.fgMuted : Theme.accent
                buttons: Qt.LeftButton | Qt.RightButton
                onClicked: button => {
                    if (button === Qt.RightButton && !Rebuild.busy)
                        Rebuild.unseen = false;
                    else
                        root.pick("rebuild");
                }
            }

            Seg {
                shown: Countdown.active
                text: `${Countdown.title.toLowerCase()} ${Countdown.label}${Countdown.paused ? " paused" : ""}`
                fg: Countdown.paused ? Theme.fgMuted : Theme.accent
                onClicked: root.pick("timer")
            }

            Seg {
                shown: Audio.muted
                text: "muted"
                fg: Theme.ansiYellow
                onClicked: Audio.toggleMute()
            }

            Seg {
                shown: BareState.dnd
                text: "dnd"
                fg: Theme.ansiRed
                onClicked: BareState.toggle("dnd")
            }

            Seg {
                shown: NightLight.enabled
                text: "night light"
                fg: Theme.ansiMagenta
                onClicked: BareState.toggle("night")
            }

            Seg {
                shown: Weather.ready
                text: `${Weather.temp} ${Weather.info.label.toLowerCase()}`
                onClicked: root.pick("weather")
            }

            Repeater {
                model: ["headset", "earbuds", "mouse"]
                Seg {
                    required property string modelData
                    readonly property var dev: Peripherals[modelData]
                    shown: !!dev
                    text: dev ? `${modelData} ${dev.charging ? "+" : ""}${dev.level}%` : `${modelData} 00%`
                    fg: !dev || dev.asleep ? Theme.fgMuted : dev.level <= 15 && !dev.charging ? Theme.ansiRed : Theme.fg
                    onClicked: Peripherals.refresh()
                }
            }

            Seg {
                shown: !(root.pct >= 99 && root.battery?.state !== UPowerDeviceState.Discharging)
                text: root.pct < 0 ? "no battery" : `battery ${root.charging ? "+" : ""}${root.pct}%`
                fg: root.batteryFg
                onClicked: root.pick("power")
            }

            Seg {
                text: BareState.networkName || "offline"
                fg: BareState.networkName ? Theme.fg : Theme.fgMuted
                onClicked: root.pick("wifi")
            }

            Seg {
                id: clock
                keepsPop: true
                property string now: ""
                text: now
                fg: root.popOpen && root.popKind === "clock" ? Theme.accent : Theme.fg

                onHoveredChanged: {
                    if (!hovered) {
                        if (root.popKind === "clock")
                            pop.close();
                        return;
                    }
                    root.popKind = "clock";
                    pop.image = "";
                    uptime.running = false;
                    uptime.running = true;
                }

                function tick() {
                    clock.now = Qt.formatDateTime(new Date(), "dd/MM HH:mm");
                    if (root.popOpen && root.popKind === "clock")
                        root.agenda();
                }
                Component.onCompleted: tick()
                Timer {
                    interval: 1000
                    running: true
                    repeat: true
                    onTriggered: clock.tick()
                }
            }
        }
    }
}
