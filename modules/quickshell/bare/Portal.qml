import QtQuick
import "root:/singletons"

ShaderEffect {
    id: root

    property bool running: visible
    property real base: 0
    property real surge: 0
    readonly property real time: base + surge
    property real cell: 2
    property real horizon: 0.55
    property real arms: 3
    property color ink: Theme.accent
    property color paper: Theme.bgDim
    readonly property vector2d dims: Qt.vector2d(width, height)

    fragmentShader: Motion.portalShader

    NumberAnimation on base {
        from: 0
        to: 1
        duration: 2400
        loops: Animation.Infinite
        running: root.running
    }
}
