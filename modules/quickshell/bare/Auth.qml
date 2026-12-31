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
                color: Theme.named
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
            }
        }

        Item {
            id: line
            width: parent.width
            height: Auth.echo ? 36 : 72
            visible: !Auth.confirming && !Auth.displaying
            transform: Translate {
                id: nudge
            }

            Portal {
                id: wave
                visible: !Auth.echo
                anchors.fill: parent
                cell: 3
                ink: Theme.alpha(Theme.accent, 0.5)
                paper: "transparent"
                length: field.length
                busy: !Auth.inputEnabled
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
                    if (Auth.statusIsError) {
                        shake.restart();
                        wave.reject();
                    }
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

                Kbd {
                    anchors.verticalCenter: parent.verticalCenter
                    key: "Tab"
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
            key: "Enter"
            primary: true
            onClicked: root.submit()
        },
        TextButton {
            label: Auth.denyLabel.toLowerCase()
            key: "Esc"
            onClicked: Auth.cancel()
        }
    ]
}
