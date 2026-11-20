import QtQuick
import Vela.Core

Rectangle {
    id: start

    property var win
    property bool active: false
    property date now: new Date()

    readonly property var groups: [
        {
            name: "nix",
            links: [["packages", "https://search.nixos.org/packages"], ["options", "https://search.nixos.org/options"], ["home manager", "https://home-manager-options.extranix.com/"], ["noogle", "https://noogle.dev/"]]
        },
        {
            name: "code",
            links: [["github", "https://github.com/"], ["arch wiki", "https://wiki.archlinux.org/"], ["quickshell", "https://quickshell.org/docs/"], ["hyprland", "https://wiki.hypr.land/"]]
        },
        {
            name: "watch",
            links: [["youtube", "https://www.youtube.com/"], ["subscriptions", "https://www.youtube.com/feed/subscriptions"]]
        },
        {
            name: "local",
            links: [["history", "vela://history"], ["keybindings", "vela://bindings"]]
        }
    ]

    color: Theme.bg

    function hintTargets() {
        const out = [];
        for (let i = 0; i < linkRepeater.count; i++) {
            const col = linkRepeater.itemAt(i);
            for (let j = 0; j < col.links.count; j++) {
                const it = col.links.itemAt(j);
                const p = it.mapToItem(start, 0, 0);
                out.push({
                    x: p.x,
                    y: p.y,
                    w: it.width,
                    h: it.height,
                    text: it.label,
                    href: it.href,
                    editable: false
                });
            }
        }
        return out;
    }

    Timer {
        interval: 1000
        running: start.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: start.now = new Date()
    }

    Column {
        id: body

        property real t: start.active ? 1 : 0

        anchors.centerIn: parent
        width: Math.min(880, start.width * 0.9)
        spacing: 0
        opacity: t
        transform: Translate {
            y: Math.round((1 - body.t) * Motion.shift)
        }

        Behavior on t {
            NumberAnimation {
                duration: Motion.enter
                easing.type: Motion.curve
            }
        }

        Text {
            text: Qt.formatTime(start.now, "HH:mm")
            color: Theme.fg
            font.family: Theme.mono
            font.pixelSize: Math.max(56, Math.min(104, start.width * 0.11))
            font.weight: Font.DemiBold
            font.letterSpacing: -2
        }

        Row {
            topPadding: 10
            spacing: 14

            Text {
                text: Qt.formatDate(start.now, "dddd, d MMMM").toLowerCase()
                color: Theme.fgMuted
                font.family: Theme.sans
                font.pixelSize: Theme.size
            }

            Text {
                text: Theme.colors.theme ?? ""
                color: Theme.accent
                font.family: Theme.sans
                font.pixelSize: Theme.size
            }
        }

        Item {
            width: 1
            height: 34
        }

        Rectangle {
            id: field

            width: parent.width
            height: Theme.size + 26
            color: Theme.bgDim
            border.width: 1
            border.color: fieldMouse.containsMouse ? Theme.accent : Theme.border

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 14
                text: "search or type a url"
                color: Theme.fgMuted
                font.family: Theme.sans
                font.pixelSize: Theme.size
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 14
                text: "o"
                color: Theme.fgMuted
                font.family: Theme.mono
                font.pixelSize: Theme.sizeSmall
            }

            MouseArea {
                id: fieldMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.IBeamCursor
                onClicked: start.win.commands.run("cmd-set-text -s :open", 0)
            }
        }

        Item {
            width: 1
            height: 30
        }

        Grid {
            width: parent.width
            columns: Math.max(1, Math.min(4, Math.floor(width / 180)))
            columnSpacing: 24
            rowSpacing: 24

            Repeater {
                id: linkRepeater
                model: start.groups

                Column {
                    id: group

                    required property var modelData
                    required property int index
                    property alias links: linkItems
                    property real t: start.active ? 1 : 0

                    width: 180
                    spacing: 6
                    opacity: t
                    transform: Translate {
                        y: Math.round((1 - group.t) * Motion.shift)
                    }

                    Behavior on t {
                        SequentialAnimation {
                            PauseAnimation {
                                duration: start.active ? Motion.delay(group.index + 1) : 0
                            }
                            NumberAnimation {
                                duration: start.active ? Motion.enter : Motion.exit
                                easing.type: Motion.curve
                            }
                        }
                    }

                    Text {
                        text: group.modelData.name
                        color: Theme.fgMuted
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeSmall
                        bottomPadding: 4
                    }

                    Repeater {
                        id: linkItems
                        model: group.modelData.links

                        Text {
                            required property var modelData
                            readonly property string label: modelData[0]
                            readonly property string href: modelData[1]

                            width: Math.min(implicitWidth, 180)
                            elide: Text.ElideRight
                            text: label
                            color: linkMouse.containsMouse ? Theme.accent : Theme.fg
                            font.family: Theme.sans
                            font.pixelSize: Theme.size

                            MouseArea {
                                id: linkMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: mouse => start.win.commands.open(parent.href, mouse.button === Qt.MiddleButton ? "tab-bg" : "here")
                            }
                        }
                    }
                }
            }
        }
    }
}
