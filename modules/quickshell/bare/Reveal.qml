import QtQuick
import "root:/singletons"

Item {
    id: root

    property bool shown: false
    property int dir: 1
    property real t: 0
    readonly property bool mapped: shown || t > 0
    readonly property bool settled: t >= 1
    default property alias content: body.data

    Component.onCompleted: t = Qt.binding(() => shown ? 1 : 0)

    Behavior on t {
        NumberAnimation {
            duration: root.shown ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    Item {
        id: body
        width: root.width
        height: root.height
        x: Math.round((1 - root.t) * -Motion.shift * root.dir)
        opacity: root.t
        layer.enabled: !root.settled
    }
}
