import QtQuick
import "root:/singletons"

ShaderEffect {
    property real progress: 1
    property real cell: 3
    property real soft: 3
    property vector2d origin: Qt.vector2d(0.5, 0.5)
    readonly property vector2d dims: Qt.vector2d(width, height)

    fragmentShader: Motion.ditherShader
}
