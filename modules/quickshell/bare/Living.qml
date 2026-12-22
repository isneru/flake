import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "root:/singletons"
import "root:/components"

PanelWindow {
    id: root

    required property var modelData
    property string wall: ""
    property int stamp: 0

    readonly property date clock: new Date(Desktop.now)
    readonly property real hour: root.clock.getHours() + root.clock.getMinutes() / 60
    readonly property bool bare: (Hyprland.monitorFor(root.screen)?.activeWorkspace?.toplevels.values.length ?? 1) === 0
    readonly property string deadlineCal: (Agenda.calendars.find(c => c.name === "Deadlines") ?? {}).id ?? ""

    screen: root.modelData
    color: Theme.bg
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    mask: Region {
        item: line
    }

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-bare-living"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/wallpaper`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.wall = text().trim();
            root.stamp++;
        }
    }

    Item {
        id: wallpaper
        property Image shown: null
        readonly property string want: root.wall ? `file://${root.wall}?${root.stamp}` : ""
        anchors.fill: parent

        onWantChanged: {
            const next = wallpaper.shown === one ? two : one;
            fade.stop();
            next.opacity = 0;
            next.z = 1;
            if (wallpaper.shown)
                wallpaper.shown.z = 0;
            next.source = wallpaper.want;
        }

        Image {
            id: one
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(root.width, root.height)
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: if (status === Image.Ready && source == wallpaper.want) fade.reveal(one)
        }

        Image {
            id: two
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(root.width, root.height)
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: if (status === Image.Ready && source == wallpaper.want) fade.reveal(two)
        }

        Recolored {
            id: preview
            readonly property bool shown: PaletteState.open && PaletteState.backdrop !== "" && (PaletteState.screen === "" || PaletteState.screen === root.screen?.name)
            property string path: ""
            property real t: shown ? 1 : 0
            z: 2
            visible: t > 0
            wall: preview.path
            anchors.fill: parent
            opacity: preview.t
            source: preview.path ? "file://" + preview.path : ""
            sourceSize: Qt.size(root.width, root.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            retainWhileLoading: true
            cache: true

            Behavior on t {
                NumberAnimation {
                    duration: preview.shown ? Motion.enter : Motion.exit
                    easing.type: Motion.curve
                }
            }

            Connections {
                target: PaletteState
                function onBackdropChanged() {
                    if (PaletteState.backdrop !== "")
                        preview.path = PaletteState.backdrop;
                }
            }
        }

        NumberAnimation {
            id: fade
            property Image old: null
            function reveal(img) {
                fade.old = wallpaper.shown;
                wallpaper.shown = img;
                fade.target = img;
                fade.restart();
            }
            property: "opacity"
            from: 0
            to: 1
            duration: 500
            onFinished: if (fade.old && fade.old !== wallpaper.shown) {
                fade.old.opacity = 0;
                fade.old.source = "";
            }
        }
    }

    Band {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.height - panel.y + 120
        wall: wallpaper
    }

    Band {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Math.max(art.visible ? art.y + art.height : 0, timer.visible ? timer.y + timer.height : 0) + 120
        wall: wallpaper
        fromTop: true
        visible: art.visible || timer.visible
        opacity: timer.visible ? 1 : art.opacity
    }

    Item {
        id: panel
        x: line.x
        width: line.width
        height: Math.max(clockCol.height, deadlines.height)
        anchors.bottom: weather.top
        anchors.bottomMargin: 36

        Column {
            id: clockCol
            anchors.bottom: parent.bottom
            spacing: 12

            DotClock {
                text: Qt.formatDateTime(root.clock, "HH:mm")
            }

            Text {
                text: Qt.formatDateTime(root.clock, "dddd d MMMM").toLowerCase()
                color: Theme.fgDim
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
            }
        }

        DeadlineDots {
            id: deadlines
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            items: Desktop.upcoming
            budget: panel.width - clockCol.width - 64
        }
    }

    WeatherDots {
        id: weather
        x: line.x
        width: line.width
        height: 64
        anchors.bottom: line.top
        anchors.bottomMargin: 4
        dayStart: Agenda.startOf(root.clock)
        now: line.now
        opacity: line.hovered ? 0.25 : 1

        Behavior on opacity {
            NumberAnimation { duration: Motion.enter; easing.type: Motion.curve }
        }
        slots: line.slots
        gap: line.gap
    }

    Item {
        id: line
        readonly property int slots: 96
        readonly property int gap: Math.max(4, Math.floor((root.width - 192) / slots))
        readonly property int now: Math.floor(root.hour * 4)
        readonly property var busy: {
            const out = {};
            const lo = Agenda.startOf(root.clock);
            for (const e of Agenda.eventsOn(root.clock)) {
                if (e.allDay)
                    continue;
                const deadline = e.calendarId === root.deadlineCal;
                const a = Math.max(0, Math.floor((new Date(e.start).getTime() - lo) / 900000));
                const b = Math.min(slots, Math.ceil((new Date(e.end).getTime() - lo) / 900000));
                for (let k = a; k < Math.max(a + 1, b); k++)
                    out[k] = deadline ? "deadline" : "event";
            }
            for (const d of Desktop.upcoming) {
                const k = Math.floor((d.due - lo) / 900000);
                if (k >= 0 && k < slots)
                    out[k] = "deadline";
            }
            return out;
        }

        readonly property var segments: {
            const lo = Agenda.startOf(root.clock);
            const tones = [Theme.ansiBlue, Theme.ansiGreen, Theme.ansiMagenta, Theme.ansiCyan, Theme.ansiYellow, Theme.ansiRed];
            const now = Desktop.now;
            return Agenda.eventsOn(root.clock)
                .filter(e => !e.allDay)
                .map(e => ({ e: e, s: new Date(e.start).getTime(), t: new Date(e.end).getTime() }))
                .sort((a, b) => a.s - b.s)
                .map((x, i) => ({
                    key: x.e.id,
                    title: x.e.title ?? "",
                    place: x.e.location ?? "",
                    from: x.s,
                    to: x.t,
                    event: true,
                    start: Math.max(0, (x.s - lo) / 86400000),
                    end: Math.min(1, Math.max((x.t - lo) / 86400000, (x.s - lo) / 86400000 + 1 / 96)),
                    color: x.e.calendarId === root.deadlineCal ? Theme.error : tones[i % tones.length],
                    density: x.t <= now ? 0.3 : (x.s <= now ? 0.7 : 0.5),
                    gain: x.t <= now ? 0.75 : (x.s <= now ? 1 : 0.9)
                }));
        }

        readonly property var marks: {
            const gcd = (a, b) => b ? gcd(b, a % b) : a;
            let g = 0;
            for (const x of segments)
                g = gcd(gcd(g, Math.round(x.start * 96)), Math.round(x.end * 96));
            const step = g === 0 ? 4 : (g % 4 === 0 ? g / 4 : 1);
            const out = [];
            for (let h = 0; h <= 24; h += step)
                out.push(h);
            return out;
        }

        property var hovered: null

        width: slots * gap
        height: Desktop.ledLine ? led.implicitHeight + 24 : 40

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onPositionChanged: mouse => {
                const f = mouse.x / line.width;
                const key = Desktop.ledLine ? led.keyAt(mouse.x, mouse.y) : "";
                line.hovered = line.segments.find(x => Desktop.ledLine ? key !== "" && x.key === key : f >= x.start && f < x.end) ?? null;
            }
            onExited: line.hovered = null
        }

        Item {
            id: tip
            property var ev: null
            readonly property real at: ev ? ev.start * line.width : 0
            z: 3
            x: Math.max(0, Math.min(line.width - width, at))
            y: -height
            width: tipText.width
            height: tipText.height + stem.height
            opacity: line.hovered ? 1 : 0
            visible: opacity > 0

            Connections {
                target: line
                function onHoveredChanged() {
                    if (line.hovered)
                        tip.ev = line.hovered;
                }
            }

            Behavior on opacity {
                NumberAnimation { duration: line.hovered ? Motion.enter : Motion.exit; easing.type: Motion.curve }
            }

            Column {
                id: tipText
                spacing: 2

                Text {
                    text: (tip.ev?.title ?? "").toLowerCase()
                    color: Theme.fg
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize
                    renderType: Text.NativeRendering
                }

                Text {
                    text: !tip.ev ? "" : Qt.formatDateTime(new Date(tip.ev.from), "HH:mm") + (tip.ev.to > tip.ev.from ? " to " + Qt.formatDateTime(new Date(tip.ev.to), "HH:mm") : "")
                    color: Theme.fgDim
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSizeSmall
                    renderType: Text.NativeRendering
                }

                Text {
                    visible: text !== ""
                    text: (tip.ev?.place ?? "").toLowerCase()
                    color: tip.ev?.color ?? Theme.accent
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSizeSmall
                    renderType: Text.NativeRendering
                }
            }

            Column {
                id: stem
                x: Math.max(0, Math.min(tip.width, tip.at - tip.x + line.gap / 2)) - 1.5
                y: tipText.height + 6
                spacing: 3
                height: 6 * 6

                Repeater {
                    model: 6

                    Rectangle {
                        width: 3
                        height: 3
                        color: tip.ev?.color ?? Theme.accent
                    }
                }
            }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Mode.barHeight + 36

        Led {
            id: led
            visible: Desktop.ledLine
            width: line.width
            cell: line.gap / 3
            pip: 0.5
            rows: 8
            outline: false
            track: Theme.alpha(Theme.fg, 0.06)
            running: root.bare && Desktop.ledLine
            hot: line.hovered?.key ?? ""
            interactive: false
            front: root.hour / 24
            heat: 0.8
            segments: line.segments
        }

        Repeater {
            model: Desktop.ledLine ? 0 : line.slots

            Rectangle {
                required property int index
                readonly property string kind: line.busy[index] ?? ""
                readonly property bool current: index === line.now
                readonly property int s: current ? 6 : kind ? 4 : 2
                x: index * line.gap + (line.gap - s) / 2
                y: 10 - s / 2
                width: s
                height: s
                color: current ? Theme.fg
                    : kind === "deadline" ? Theme.error
                    : kind === "event" ? Theme.accent
                    : Theme.alpha(Theme.fg, index < line.now ? 0.18 : 0.4)
            }
        }

        Repeater {
            model: line.marks

            Text {
                required property int modelData
                x: Math.min(line.width - implicitWidth, Math.max(0, modelData * 4 * line.gap - implicitWidth / 2))
                y: Desktop.ledLine ? led.implicitHeight + 4 : 20
                text: String(modelData).padStart(2, "0")
                color: Theme.fgMuted
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSizeSmall
                renderType: Text.NativeRendering
            }
        }
    }

    ArtDots {
        id: art
        x: line.x + line.width - width
        y: 48
    }

    DotClock {
        id: timer
        x: line.x
        y: 48
        visible: Countdown.active
        text: String(Math.floor(Math.ceil(Countdown.remaining) / 60)).padStart(2, "0") + ":" + String(Math.ceil(Countdown.remaining) % 60).padStart(2, "0")
        dot: 5
        step: 7
        ink: Countdown.paused ? Theme.fgMuted : Theme.fg
    }
}
