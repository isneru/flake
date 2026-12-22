import QtQuick
import QtQuick.Effects
import "root:/singletons"
import "root:/store"
import "root:/components"

Rectangle {
    id: root

    property string name: ""
    property string source: ""
    property bool group: false
    property int size: 36

    readonly property bool shown: photo.status === Image.Ready

    implicitWidth: root.size
    implicitHeight: root.size
    radius: Style.r(Math.round(root.size * 0.32))
    color: root.shown ? Style.clear : Theme.alpha(Style.tint(root.name), 0.22)

    Text {
        anchors.centerIn: parent
        visible: !root.shown && !root.group
        text: Style.initials(root.name)
        font.family: Style.family
        font.pixelSize: Math.round(root.size * 0.38)
        font.weight: Font.DemiBold
        color: Style.tint(root.name)
    }

    Icon {
        anchors.centerIn: parent
        visible: !root.shown && root.group
        text: "users"
        size: Math.round(root.size * 0.5)
        color: Style.tint(root.name)
    }

    Image {
        id: photo
        anchors.fill: parent
        source: root.source ? `file://${root.source}` : ""
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.shown
        source: photo
        maskEnabled: true
        maskSource: shape
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    Rectangle {
        id: shape
        width: root.width
        height: root.height
        radius: root.radius
        visible: false
        layer.enabled: true
    }
}
