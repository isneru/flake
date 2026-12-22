import QtQuick
import "root:/singletons"
import "root:/components"

Column {
    id: root

    readonly property var st: Rebuild.st
    readonly property var now: (st.running ?? []).concat(st.fetching ?? [])

    spacing: 8

    component Label: Text {
        color: Theme.fgMuted
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Led {
        width: parent.width
        rows: 12
        lift: cell * 6
        glide: 600
        front: Rebuild.fraction
        heat: Rebuild.busy ? 1 : 0.25
        sparks: Rebuild.busy ? 0.55 : 0
        speed: Rebuild.busy ? 1 : 0.15
        segments: [{ key: "switch", start: 0, end: Rebuild.fraction, color: Rebuild.failed ? Theme.error : Theme.accent, density: 0.6, gain: 1 }]
    }

    Item {
        width: parent.width
        height: Mode.barFont + 2

        Label {
            width: Math.min(implicitWidth, parent.width / 2)
            text: (root.st.bytes ?? 0) > 0 ? `${Rebuild.bytes(root.st.bytes)} fetched` : ""
        }
        Label {
            anchors.right: parent.right
            width: Math.min(implicitWidth, parent.width / 2)
            text: Rebuild.busy ? Rebuild.clock(Rebuild.elapsed) : ""
        }
    }

    Repeater {
        model: Rebuild.phase === "building" ? root.now.slice(0, 3) : []

        Label {
            required property string modelData
            width: Math.min(implicitWidth, root.width)
            color: Theme.fg
            text: modelData
        }
    }
}
