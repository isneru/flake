import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    readonly property var dirs: ({ left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1] })
    readonly property int spanX: screen.width
    readonly property int spanY: screen.height - Mode.barHeight
    readonly property int midX: Math.round(spanX / 2)
    readonly property int midY: Math.round(spanY / 2)
    readonly property int step: 6
    readonly property int pip: 4

    property bool showing: false
    property var before: null
    property var armed: null
    property int here: -1
    property real movedAt: 0
    property int serial: 0

    property var view: null
    property real steppedAt: 0

    function rect(o) {
        return { id: o.id, app: o.app_id ?? "", title: o.title ?? "", x: o.position[0] - o.size[0] / 2, y: -o.position[1] - o.size[1] / 2, w: o.size[0], h: o.size[1] };
    }

    function mid(r) {
        return { x: r.x + r.w / 2, y: r.y + r.h / 2 };
    }

    function rects(s) {
        return s.windows.filter(o => !o.is_widget).map(root.rect);
    }

    function nearest(all, from, dir) {
        const o = root.mid(from), [ux, uy] = root.dirs[dir];
        let best = null, top = Infinity;
        for (const r of all) {
            if (r.id === from.id)
                continue;
            let dx = Math.max(r.x, Math.min(o.x, r.x + r.w)) - o.x, dy = Math.max(r.y, Math.min(o.y, r.y + r.h)) - o.y;
            if (dx === 0 && dy === 0) {
                const c = root.mid(r);
                dx = c.x - o.x;
                dy = c.y - o.y;
            }
            const dot = dx * ux + dy * uy, cross = Math.abs(dx * uy - dy * ux);
            const score = (dx * dx + dy * dy) / dot;
            if (dot > 0 && cross <= dot && score < top) {
                best = r;
                top = score;
            }
        }
        return best;
    }

    function tone(app) {
        const kinds = [
            [/^(kitty|foot)/, Theme.ansiBlue],
            [/vela/, Theme.ansiGreen],
            [/^(emacs|nvim)/i, Theme.ansiMagenta],
            [/vesktop|discord|whatsapp/i, Theme.ansiCyan],
            [/^steam_app|^gamescope/, Theme.ansiRed]
        ];
        const c = kinds.find(k => k[0].test(app))?.[1] ?? Theme.ansiYellow;
        const near = Math.abs(c.r - Theme.accent.r) + Math.abs(c.g - Theme.accent.g) + Math.abs(c.b - Theme.accent.b);
        return near < 0.15 ? Theme.fg : Theme.readable(c);
    }

    function add(dir, to, went) {
        const ux = root.dirs[dir][0], size = Math.min(1, ux ? to.h / root.spanY : to.w / root.spanX);
        sides.append({ uid: ++root.serial, win: to.id, dir: dir, along: ux ? root.midY : root.midX, size: size, app: to.app, title: Menu.line(to.title), went: went, gone: false });
    }

    function clear(keep) {
        for (let i = 0; i < sides.count; i++)
            if (sides.get(i).win !== keep)
                sides.setProperty(i, "gone", true);
    }

    function drop(uid) {
        for (let i = 0; i < sides.count; i++)
            if (sides.get(i).uid === uid)
                return sides.remove(i);
    }

    function go(from, to, all) {
        const a = root.mid(from), b = root.mid(to), dx = b.x - a.x, dy = b.y - a.y;
        const dir = Object.keys(root.dirs).find(d => root.nearest(all, from, d)?.id === to.id) ?? (Math.abs(dx) > Math.abs(dy) ? (dx < 0 ? "left" : "right") : (dy < 0 ? "up" : "down"));
        root.steppedAt = Date.now();
        root.showing = true;
        root.here = to.id;
        root.clear(to.id);
        let lit = false;
        for (let i = 0; i < sides.count; i++)
            if (sides.get(i).win === to.id && !sides.get(i).gone) {
                sides.setProperty(i, "went", true);
                lit = true;
            }
        if (!lit && root.backingWindowVisible)
            root.add(dir, to, true);
        hide.stop();
        settle.restart();
    }

    function land() {
        settle.stop();
        if (!root.showing || !Wm.last)
            return;
        const all = root.rects(Wm.last), at = all.find(r => r.id === root.here) ?? root.eye();
        root.clear(-1);
        if (!all.length)
            return root.close();
        for (const d in root.dirs) {
            const to = root.nearest(all, at, d);
            if (to)
                root.add(d, to, false);
        }
        hide.restart();
    }

    function eye() {
        return { id: -1, x: root.view.x, y: root.view.y, w: root.view.w, h: root.view.h };
    }

    function look(out) {
        const w = out.size[0] / out.zoom, h = out.size[1] / out.zoom;
        root.view = { x: out.camera[0] - w / 2, y: -out.camera[1] - h / 2, w: w, h: h };
    }

    function stay() {
        const s = Wm.last, out = s?.outputs.find(o => o.active) ?? s?.outputs[0];
        if (!out || s.fullscreen.length || out.zoom < 0.75 || Date.now() - root.steppedAt < 400)
            return;
        if (root.showing && root.here === (Wm.focusedIn(s) ?? -1))
            return hide.restart();
        root.here = Wm.focusedIn(s) ?? -1;
        root.look(out);
        root.showing = true;
        root.land();
    }

    function close() {
        root.showing = false;
        root.clear(-1);
        settle.stop();
        hide.stop();
    }

    function read(s) {
        const out = s.outputs.find(o => o.active) ?? s.outputs[0];
        const was = root.before, now = Date.now(), id = Wm.focusedIn(s);
        if (!out)
            return;
        root.before = { id: id, full: s.fullscreen.length > 0, cam: out.camera, ids: s.windows.concat(s.fullscreen).map(o => o.id), all: root.rects(s) };
        if (!was)
            return;
        const moved = Math.abs(out.camera[0] - was.cam[0]) + Math.abs(out.camera[1] - was.cam[1]) > 0.5;
        if (root.showing && (s.fullscreen.length || out.zoom < 0.75))
            root.close();
        const all = root.rects(s), to = all.find(r => r.id === id), from = was.all.find(r => r.id === was.id) ?? all.find(r => r.id === was.id);
        if (id !== was.id && to && from && was.ids.includes(id) && root.before.ids.includes(was.id) && now - Wm.jumpedAt > 700) {
            if (root.showing)
                root.go(from, to, all);
            else if (now - root.movedAt > 100 || was.full)
                root.armed = { from: from, to: to, at: now };
        }
        if (moved) {
            if (root.armed && now - root.armed.at < 200 && !s.fullscreen.length && out.zoom >= 0.75)
                root.go(root.armed.from, root.armed.to, all);
            root.armed = null;
            root.movedAt = now;
        }
        if (!root.showing)
            return;
        root.look(out);
        if (moved) {
            const goal = all.find(r => r.id === root.here);
            if (settle.running && goal) {
                const c = root.mid(goal);
                if (Math.hypot(c.x - out.camera[0], c.y + out.camera[1]) < 40)
                    root.land();
                else
                    settle.restart();
            }
        }
    }

    screen: Quickshell.screens.find(s => s.name === Wm.api.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: root.showing || sides.count > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    mask: Region {}

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-edges"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Connections {
        target: Wm.canvas ? Wm : null
        function onLastChanged() {
            root.read(Wm.last);
        }
        function onStepped() {
            idle.restart();
        }
    }

    Timer {
        id: settle
        interval: 90
        onTriggered: root.land()
    }

    Timer {
        id: hide
        interval: 1500
        onTriggered: root.close()
    }

    Timer {
        id: idle
        interval: 60
        onTriggered: root.stay()
    }

    ListModel { id: sides }

    Repeater {
        model: sides

        Item {
            id: side
            required property int uid
            required property string dir
            required property int along
            required property real size
            required property string app
            required property string title
            required property bool went
            required property bool gone

            readonly property int ux: root.dirs[side.dir][0]
            readonly property int uy: root.dirs[side.dir][1]
            readonly property color ink: side.went ? Theme.accent : root.tone(side.app)
            property real t: 0
            property real push: 0

            anchors.fill: parent
            opacity: side.t

            readonly property bool ready: root.backingWindowVisible
            onReadyChanged: if (side.ready && !side.gone) enter.start()
            Component.onCompleted: if (side.ready) enter.start()
            onWentChanged: if (side.went) rush.start()
            onGoneChanged: if (side.gone) {
                enter.stop();
                leave.start();
            }

            SequentialAnimation {
                id: enter
                onStarted: if (side.went) rush.start()
                PauseAnimation { duration: 130 }
                NumberAnimation { target: side; property: "t"; to: 1; duration: 280; easing.type: Easing.OutCubic }
            }
            NumberAnimation { id: rush; target: side; property: "push"; to: 1; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { id: leave; target: side; property: "t"; to: 0; duration: 160; onFinished: root.drop(side.uid) }

            Canvas {
                id: shade
                readonly property color ground: Theme.bgDim
                width: side.ux ? 810 : 730
                height: side.ux ? 432 : 406
                x: side.ux ? (side.ux < 0 ? 0 : side.width) - width / 2 : side.along - width / 2
                y: side.uy ? (side.uy < 0 ? 0 : side.height) - height / 2 : side.along - height / 2
                onGroundChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d"), r = 200;
                    g.reset();
                    g.translate(width / 2, height / 2);
                    g.scale(width / 2 / r, height / 2 / r);
                    const s = g.createRadialGradient(0, 0, 0, 0, 0, r);
                    for (const [at, a] of [[0, 0.94], [0.35, 0.86], [0.6, 0.55], [0.82, 0.18], [1, 0]])
                        s.addColorStop(at, Theme.alpha(shade.ground, a));
                    g.fillStyle = s;
                    g.fillRect(-r, -r, r * 2, r * 2);
                }
            }

            Canvas {
                id: light
                readonly property int reach: 42
                readonly property var redraw: [side.t, side.push, side.ink]
                width: side.ux ? 7 * root.step : (reach * 2 + 1) * root.step
                height: side.ux ? (reach * 2 + 1) * root.step : 7 * root.step
                x: side.ux ? (side.ux < 0 ? 0 : side.width - width) : side.along - width / 2
                y: side.uy ? (side.uy < 0 ? 0 : side.height - height) : side.along - height / 2
                onRedrawChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d"), w = side.push;
                    g.clearRect(0, 0, width, height);
                    g.fillStyle = side.ink;
                    const far = Math.min(light.reach, Math.round((10 + 14 * side.size) * (0.35 + 0.65 * side.t) * (1 + 0.7 * w)));
                    for (let i = -far; i <= far; i++)
                        for (let k = 0; k < 7; k++) {
                            const v = Math.sin((i + 40) * 127.1 + k * 311.7) * 43758.5453;
                            const a = Math.exp(-k / (1.5 + 1.1 * w)) * Math.pow(1 - Math.pow(i / (far + 1), 2), 1.6) * (0.8 + 0.2 * (v - Math.floor(v)));
                            if (a < 0.05)
                                continue;
                            g.globalAlpha = Math.min(1, a * 1.15);
                            const u = (light.reach + i) * root.step + 1, d = k * root.step;
                            const across = side.ux + side.uy < 0 ? d : 7 * root.step - d - root.pip;
                            g.fillRect(side.ux ? across : u, side.ux ? u : across, root.pip, root.pip);
                        }
                }
            }

            Column {
                id: words
                readonly property int drift: Math.round((1 - side.t) * 14)
                x: (side.ux < 0 ? 54 : side.ux > 0 ? side.width - width - 54 : side.along - Math.round(width / 2)) + side.ux * drift
                y: (side.uy < 0 ? 48 : side.uy > 0 ? side.height - height - 48 : side.along - Math.round(height / 2)) + side.uy * drift
                width: Math.max(name.width, sub.width)

                FadeText {
                    id: name
                    x: side.ux < 0 ? 0 : side.ux > 0 ? words.width - width : Math.round((words.width - width) / 2)
                    width: Math.min(implicitWidth, 240)
                    height: implicitHeight
                    text: Menu.short(side.app)
                    textFormat: Text.PlainText
                    color: side.ink
                    font.family: Theme.themeMono
                    font.pixelSize: Math.round(Theme.themeSize * 1.35)
                }

                FadeText {
                    id: sub
                    visible: text !== "" && text !== name.text
                    x: side.ux < 0 ? 0 : side.ux > 0 ? words.width - width : Math.round((words.width - width) / 2)
                    width: visible ? Math.min(implicitWidth, 240) : 0
                    height: implicitHeight
                    text: side.title
                    textFormat: Text.PlainText
                    color: Theme.fgDim
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSizeSmall
                }
            }
        }
    }
}
