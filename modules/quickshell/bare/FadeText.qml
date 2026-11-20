import QtQuick
import QtQuick.Effects
import "root:/singletons"

Item {
    id: root

    property alias text: label.text
    property alias color: label.color
    property alias textFormat: label.textFormat
    property alias font: label.font
    property bool scroll: false
    property bool keepEnd: false
    property int fade: 24
    readonly property real excess: Math.max(0, label.implicitWidth - width)
    readonly property bool overflow: excess > 0.5

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    clip: true

    Item {
        id: body
        anchors.fill: parent
        layer.enabled: root.overflow
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        Text {
            id: label
            x: root.keepEnd ? -root.excess : 0
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.fg
            font.family: Theme.themeMono
            font.pixelSize: Mode.barFont
            renderType: Text.NativeRendering
        }
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: label.x < -0.5 ? "transparent" : "white" }
            GradientStop { position: Math.min(0.5, root.fade / Math.max(1, root.width)); color: "white" }
            GradientStop { position: Math.max(0.5, 1 - root.fade / Math.max(1, root.width)); color: "white" }
            GradientStop { position: 1; color: label.x > -root.excess + 0.5 ? "transparent" : "white" }
        }
    }

    SequentialAnimation {
        running: root.scroll && !root.keepEnd && root.overflow && root.visible
        loops: Animation.Infinite
        onRunningChanged: if (!running) label.x = 0

        PauseAnimation { duration: 1200 }
        NumberAnimation { target: label; property: "x"; to: -root.excess; duration: Math.max(600, root.excess * 28); easing.type: Easing.InOutSine }
        PauseAnimation { duration: 1600 }
        NumberAnimation { target: label; property: "x"; to: 0; duration: Math.max(600, root.excess * 28); easing.type: Easing.InOutSine }
    }
}
