import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    color: Theme.bg

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 440)
        spacing: 14

        Icon {
            Layout.alignment: Qt.AlignHCenter
            text: "mail"
            size: 40
            color: Theme.accent
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "Sign in to ISEP mail"
            font.family: Style.family
            font.pixelSize: Style.title
            font.weight: Font.DemiBold
            color: Style.text
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: Mail.login ? "Open the Microsoft page, enter this code and sign in with your ISEP account." : "Microsoft asks you to sign in once in the browser. The app keeps you signed in after that."
            font.family: Style.family
            font.pixelSize: Style.body
            color: Style.dim
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: !!Mail.login
            text: Mail.login ? Mail.login.code : ""
            font.family: Style.monoFamily
            font.pixelSize: Math.round(Style.title * 1.6)
            font.weight: Font.DemiBold
            font.letterSpacing: 3
            color: Theme.accent
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            Repeater {
                model: Mail.login ? [["Copy code", "copy"], ["Open sign-in page", "external-link"]] : [["Sign in", "log-in"]]

                delegate: Rectangle {
                    id: button

                    required property var modelData
                    required property int index
                    readonly property bool primary: index === (Mail.login ? 1 : 0)

                    implicitWidth: label.implicitWidth + 28
                    implicitHeight: 34
                    radius: Style.r(10)
                    color: button.primary ? (hover.hovered ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : (hover.hovered ? Theme.bgAlt : Style.well)

                    HoverHandler {
                        id: hover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            if (!Mail.login)
                                Mail.signIn();
                            else if (button.index === 0)
                                Quickshell.execDetached(["wl-copy", Mail.login.code]);
                            else
                                Qt.openUrlExternally(Mail.login.url);
                        }
                    }

                    Row {
                        id: label
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: button.modelData[1]
                            size: 15
                            color: button.primary ? Style.onAccent : Style.text
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: button.modelData[0]
                            font.family: Style.family
                            font.pixelSize: Style.body
                            font.weight: Font.DemiBold
                            color: button.primary ? Style.onAccent : Style.text
                        }
                    }
                }
            }
        }
    }
}
