import QtQuick
import Vela.Core

Rectangle {
    id: pill

    property string url: ""
    property real maxWidth: 600
    property string held: ""
    property real t: url ? 1 : 0

    onUrlChanged: {
        if (url)
            held = url;
    }

    visible: t > 0
    opacity: t
    width: Math.min(label.implicitWidth + 20, maxWidth)
    height: label.implicitHeight + 10
    radius: Theme.radius - 4
    color: Theme.bgDim
    border.width: 1
    border.color: Theme.border

    Behavior on t {
        NumberAnimation {
            duration: pill.url ? Motion.glide : Motion.exit
            easing.type: Motion.curve
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, pill.maxWidth - 20)
        text: pill.held
        elide: Text.ElideMiddle
        color: Theme.fgDim
        font.family: Theme.mono
        font.pixelSize: Theme.sizeTiny
    }
}
