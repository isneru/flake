import QtQuick
import "root:/singletons"

Image {
    id: root

    property string wall: ""
    readonly property var tint: PaletteSources.of("wall").tint(wall)

    layer.enabled: tint !== null
    layer.effect: ShaderEffect {
        property variant source
        property real shift: root.tint?.shift ?? 0
        property real ratio: root.tint?.ratio ?? 1
        fragmentShader: PaletteSources.of("wall").recolorShader
    }
}
