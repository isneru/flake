import QtQuick
import Vela.Core

Flow {
    id: bar

    required property var browser

    layoutDirection: Qt.RightToLeft
    spacing: 6

    Repeater {
        model: bar.browser.downloads

        Rectangle {
            id: chip

            required property int key
            required property string name
            required property real received
            required property real total
            required property int state
            required property string path
            property real t: 0

            readonly property bool running: state === 1 || state === 0
            readonly property real ratio: total > 0 ? Math.min(received / total, 1) : 0

            width: Math.min(row.implicitWidth + 24, 300)
            height: row.implicitHeight + 14
            radius: Theme.radius - 2
            color: Theme.bgDim
            border.width: 1
            border.color: state === 4 ? Theme.error : state === 2 ? Theme.success : Theme.border
            clip: true
            opacity: t
            Component.onCompleted: t = 1

            Behavior on t {
                NumberAnimation {
                    duration: Motion.enter
                    easing.type: Motion.curve
                }
            }

            Rectangle {
                visible: chip.running
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 2
                width: parent.width * chip.ratio
                color: Theme.accent
                Behavior on width {
                    NumberAnimation {
                        duration: Motion.glide
                    }
                }
            }

            Row {
                id: row
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Text {
                    width: Math.min(implicitWidth, 190)
                    elide: Text.ElideMiddle
                    text: chip.name
                    color: Theme.fg
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeTiny
                }

                Text {
                    text: chip.state === 2 ? "done" : chip.state === 3 ? "cancelled" : chip.state === 4 ? "failed" : chip.total > 0 ? Math.floor(chip.ratio * 100) + "%" : bar.browser.fmtBytes(chip.received)
                    color: chip.state === 4 ? Theme.error : chip.state === 2 ? Theme.success : Theme.fgMuted
                    font.family: Theme.mono
                    font.pixelSize: Theme.sizeTiny
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton && chip.state === 2)
                        Sys.open(chip.path);
                    else if (mouse.button === Qt.LeftButton && chip.state === 4)
                        bar.browser.downloadAction("retry", chip.key);
                    else if (chip.running)
                        bar.browser.downloadAction("cancel", chip.key);
                    else
                        bar.browser.downloadAction("remove", chip.key);
                }
            }
        }
    }
}
