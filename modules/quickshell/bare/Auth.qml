import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

Sheet {
    id: root

    shown: Auth.pending
    visible: Auth.pending
    title: Auth.caption.charAt(0) + Auth.caption.slice(1).toLowerCase()
    sub: Auth.queue.length > 1 ? `${Auth.queue.length - 1} more waiting after this one` : ""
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
        width: Math.min(parent.width, 760)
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

        Rectangle {
            width: parent.width
            height: field.implicitHeight + 20
            visible: !Auth.confirming && !Auth.displaying
            color: Theme.bg
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: field
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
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
        Hint {
            key: "Enter"
            label: Auth.confirmLabel.toLowerCase()
            primary: true
            interactive: true
            onClicked: root.submit()
        },
        Hint {
            key: "Tab"
            label: "remember"
            visible: Auth.canRemember
            interactive: true
            onClicked: remember.on = !remember.on
        },
        Hint {
            key: "Esc"
            label: Auth.denyLabel.toLowerCase()
            interactive: true
            onClicked: Auth.cancel()
        }
    ]
}
