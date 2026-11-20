import QtQuick
import Vela.Core

Rectangle {
    id: tip

    property string text: ""
    property bool shown: false

    function show(value, x, y) {
        text = value;
        tip.x = Math.max(4, Math.min(parent.width - width - 4, x));
        tip.y = Math.max(4, Math.min(parent.height - height - 4, y + 20));
        shown = value !== "";
    }

    function hide() {
        shown = false;
    }

    visible: shown
    width: Math.min(label.implicitWidth + 16, 480)
    height: label.implicitHeight + 10
    radius: Theme.radius - 4
    color: Theme.bgDim
    border.width: 1
    border.color: Theme.border
    z: 20

    Text {
        id: label
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 464)
        text: tip.text
        color: Theme.fg
        font.family: Theme.sans
        font.pixelSize: Theme.sizeTiny
        wrapMode: Text.Wrap
        maximumLineCount: 8
        elide: Text.ElideRight
    }
}
