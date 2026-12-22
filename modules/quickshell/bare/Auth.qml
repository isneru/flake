import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

Drop {
    id: root

    shown: Auth.pending
    visible: Auth.pending
    title: Auth.caption.toLowerCase()
    sub: Auth.queue.length > 1 ? `${Auth.queue.length - 1} more waiting after this one` : ""
    bodyWidth: 480
    bodyHeight: col.implicitHeight
    WlrLayershell.namespace: "quickshell-bare-auth"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    onShownChanged: if (shown) {
        field.text = "";
        remember.on = false;
        field.forceActiveFocus();
        BareState.checkCaps();
    }

    function submit() {
        if (Auth.confirming || Auth.displaying)
            Auth.confirm();
        else
            Auth.submit(field.text, remember.on);
        field.text = "";
        remember.on = false;
    }

    Column {
        id: col
        width: parent.width
        spacing: 16

        Keys.onEscapePressed: Auth.cancel()

        Text {
            width: parent.width
            text: Auth.message
            visible: text !== ""
            wrapMode: Text.Wrap
            color: Theme.fg
            font.family: Theme.themeMono
            font.pixelSize: Math.round(Theme.themeSize * 1.2)
            renderType: Text.NativeRendering
        }

        Row {
            visible: Auth.detail !== ""
            width: parent.width
            spacing: 12

            Text {
                id: detailLabel
                text: Auth.detailLabel.toLowerCase()
                color: Theme.fgMuted
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
            }

            Text {
                width: parent.width - detailLabel.implicitWidth - 12
                text: Auth.detail
                elide: Text.ElideRight
                color: Theme.fgDim
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
            }
        }

        Item {
            id: line
            readonly property int step: 16
            readonly property int cells: field.length < 13 ? 13 : field.length < 17 ? 17 : 21 + Math.ceil(Math.max(0, field.length - 20) / 4) * 4
            readonly property bool busy: !Auth.inputEnabled && field.length > 0
            property real sweep: -3
            width: Auth.echo ? parent.width : Math.min(cells * step, parent.width)
            height: 36
            visible: !Auth.confirming && !Auth.displaying
            transform: Translate {
                id: nudge
            }

            NumberAnimation on sweep {
                running: line.busy
                from: -3
                to: line.cells + 3
                duration: 900
                loops: Animation.Infinite
            }

            Repeater {
                model: Auth.echo ? 0 : line.cells

                Rectangle {
                    required property int index
                    readonly property bool lit: index < field.length
                    readonly property bool caret: index === field.length && field.activeFocus && !line.busy
                    x: index * line.step
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    color: line.busy && lit && Math.abs(index - line.sweep) < 2 ? Theme.accent : lit ? Theme.fg : caret ? Theme.accent : Theme.alpha(Theme.fg, 0.12)

                    Behavior on color {
                        ColorAnimation { duration: 90 }
                    }
                }
            }

            Rectangle {
                visible: Auth.echo
                anchors.bottom: parent.bottom
                width: parent.width
                height: field.activeFocus ? 2 : 1
                color: field.activeFocus ? Theme.accent : Theme.border
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -10; duration: 40 }
                NumberAnimation { target: nudge; property: "x"; to: 10; duration: 70 }
                NumberAnimation { target: nudge; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 4; duration: 50 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 40 }
            }

            Connections {
                target: Auth
                function onStatusChanged() {
                    if (Auth.statusIsError)
                        shake.restart();
                }
            }

            TextInput {
                id: field
                anchors.fill: parent
                opacity: Auth.echo ? 1 : 0
                cursorVisible: Auth.echo && activeFocus
                verticalAlignment: TextInput.AlignVCenter
                enabled: Auth.inputEnabled
                echoMode: Auth.echo ? TextInput.Normal : TextInput.Password
                passwordCharacter: "*"
                color: Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Math.round(Theme.themeSize * 1.2)
                renderType: Text.NativeRendering
                onAccepted: root.submit()
                Keys.onPressed: event => {
                    BareState.checkCaps();
                    event.accepted = false;
                }
                Keys.onEscapePressed: Auth.cancel()
                Keys.onTabPressed: if (Auth.canRemember) remember.on = !remember.on
            }
        }

        Text {
            width: parent.width
            text: "caps lock is on"
            visible: BareState.capsLock && field.visible && !Auth.echo
            color: Theme.ansiYellow
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSize
            renderType: Text.NativeRendering
        }

        Text {
            width: parent.width
            text: Auth.status
            visible: text !== ""
            wrapMode: Text.Wrap
            color: Auth.statusIsError ? Theme.ansiRed : Theme.fgDim
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSize
            renderType: Text.NativeRendering
        }

        Item {
            id: remember
            property bool on: false
            visible: Auth.canRemember
            width: rememberRow.implicitWidth
            height: rememberRow.implicitHeight

            Row {
                id: rememberRow
                spacing: 10

                Check {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Theme.themeSize
                    checked: remember.on
                }

                Text {
                    text: "remember"
                    color: rememberArea.containsMouse ? Theme.fg : Theme.fgDim
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize
                    renderType: Text.NativeRendering
                }
            }

            MouseArea {
                id: rememberArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: remember.on = !remember.on
            }
        }
    }

    footer: [
        TextButton {
            label: Auth.confirmLabel.toLowerCase()
            primary: true
            onClicked: root.submit()
        },
        TextButton {
            label: Auth.denyLabel.toLowerCase()
            onClicked: Auth.cancel()
        }
    ]
}
