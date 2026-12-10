import QtQuick
import "root:/singletons"

ShaderEffect {
    property real progress: 0
    property real cell: 4
    property Item old
    property vector2d was: Qt.vector2d(width, height)
    property vector2d origin: Qt.vector2d(0.5, 1.12)
    readonly property vector2d dims: Qt.vector2d(width, height)
    readonly property color c0: Qt.lighter(Theme.accent, 1.15)
    readonly property color c1: Qt.darker(Theme.accent, 1.6)
    readonly property color c2: Theme.accent
    readonly property color c3: Qt.darker(Theme.accent, 2.2)
    readonly property color c4: Qt.lighter(Theme.accent, 1.08)
    readonly property color c5: Qt.darker(Theme.accent, 1.35)

    fragmentShader: Motion.waveShader
}
