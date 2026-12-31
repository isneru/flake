import QtQuick
import QtQuick.Effects
import "root:/singletons"

Item {
    id: root

    property real radius: Mode.roundRow
    default property alias content: body.data

    Item {
        id: body
        anchors.fill: parent
        layer.enabled: root.visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }
}
