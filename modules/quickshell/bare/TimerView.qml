import QtQuick
import "root:/singletons"
import "root:/components"

Column {
    id: root

    readonly property bool pomo: Countdown.kind === "focus"
    readonly property real span: Math.max(1, Countdown.total + (pomo ? Countdown.breakSecs : 0))
    readonly property real done: (Countdown.total - Countdown.remaining) / span
    readonly property real cut: Countdown.total / span
    readonly property double ends: Countdown.paused ? 0 : Countdown.endsAt

    spacing: 8

    component Label: Text {
        color: Theme.fgMuted
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
    }

    Led {
        width: parent.width
        rows: 12
        lift: cell * 6
        glide: 1000
        front: root.done
        heat: Countdown.paused ? 0.25 : 1
        sparks: Countdown.paused ? 0 : 0.55
        speed: Countdown.paused ? 0.15 : 1
        segments: [{ key: Countdown.kind, start: root.done, end: root.cut, color: Theme.accent, density: 0.6, gain: 1 }].concat(root.pomo ? [{ key: "break", start: root.cut, end: 1, color: Theme.success, density: 0.35, gain: 0.7 }] : [])
    }

    Item {
        width: parent.width
        height: Mode.barFont + 2

        Label {
            text: Countdown.paused ? "paused" : "ends " + Qt.formatDateTime(new Date(root.ends), "HH:mm")
            color: Countdown.paused ? Theme.warning : Theme.time
        }
        Label {
            anchors.right: parent.right
            text: root.pomo ? "then a " + Math.round(Countdown.breakSecs / 60) + "m break" : (Countdown.kind === "break" ? "focus round " + (Countdown.rounds + 1) + " next" : "")
        }
    }
}
