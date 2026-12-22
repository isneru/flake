import QtQuick
import QtQuick.Effects
import "root:/singletons"

Item {
    id: root

    property Item wall: null
    property bool fromTop: false
    readonly property bool light: Theme.bg.hslLightness > 0.5
    readonly property real near: root.light ? 0.35 : 0.55
    readonly property real far: root.light ? 0.68 : 0.82

    layer.enabled: true
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    MultiEffect {
        anchors.fill: parent
        source: ShaderEffectSource {
            sourceItem: root.wall
            sourceRect: Qt.rect(root.x, root.y, root.width, root.height)
            textureSize: Qt.size(Math.ceil(root.width / 2), Math.ceil(root.height / 2))
        }
        blurEnabled: true
        blur: 0.4
        blurMax: 24
        saturation: root.light ? -0.6 : 0
        autoPaddingEnabled: false
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.alpha(Theme.bg, root.fromTop ? root.far : root.near) }
            GradientStop { position: 1; color: Theme.alpha(Theme.bg, root.fromTop ? root.near : root.far) }
        }
    }

    Rectangle {
        id: mask
        width: root.width
        height: root.height
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0; color: root.fromTop ? "white" : "transparent" }
            GradientStop { position: root.fromTop ? 0.55 : 0.15; color: root.fromTop ? "white" : Qt.rgba(1, 1, 1, 0.2) }
            GradientStop { position: root.fromTop ? 0.85 : 0.45; color: root.fromTop ? Qt.rgba(1, 1, 1, 0.2) : "white" }
            GradientStop { position: 1; color: root.fromTop ? "transparent" : "white" }
        }
    }
}
