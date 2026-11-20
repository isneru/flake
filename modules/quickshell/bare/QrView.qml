import QtQuick
import "root:/singletons"

Item {
    id: root

    readonly property int size: Math.round(Mode.barFont * 18)

    implicitHeight: size

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        wrapMode: Text.WordWrap
    }

    Rectangle {
        id: frame
        width: root.size
        height: root.size
        color: Net.qrPath ? "white" : Theme.bgAlt
        border.width: 1
        border.color: Theme.border

        Image {
            anchors.fill: parent
            anchors.margins: 6
            visible: !!Net.qrPath
            source: Net.qrPath ? "file://" + Net.qrPath : ""
            cache: false
            smooth: false
            fillMode: Image.PreserveAspectFit
        }
        Label {
            visible: !Net.qrPath
            anchors.centerIn: parent
            width: parent.width - 32
            horizontalAlignment: Text.AlignHCenter
            text: Net.qrError ? "no code" : "making the code"
            color: Theme.fgMuted
        }
    }

    Column {
        x: root.size + 24
        width: root.width - x
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Label {
            width: parent.width
            text: Net.qrError ? "Could not make the code" : "Scan to join"
            color: Theme.fgMuted
        }
        Label {
            width: parent.width
            text: Net.qrError ? Net.qrError : BareState.ssid || "no network"
            font.pixelSize: Math.round(Mode.barFont * 2)
            color: Net.qrError ? Theme.error : Theme.fg
        }
        Label {
            width: parent.width
            visible: !Net.qrError
            text: "Point a phone camera at the code. It carries the network name and password, so anyone who sees it can join."
            color: Theme.fgMuted
        }
    }
}
