import QtQuick
import "root:/components"
import "root:/singletons"

Item {
    id: root

    required property int rowH
    signal acted

    height: visible ? headCol.implicitHeight + 12 : 0

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
    }

    Column {
        id: headCol
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: [PaletteState.header.filter(c => c.type !== "seg" && c.type !== "btn"), PaletteState.header.filter(c => c.type === "btn"), PaletteState.header.filter(c => c.type === "seg")].filter(l => l.length > 0)

            Flow {
                id: ctlRow
                required property var modelData
                width: root.width - 24
                spacing: modelData[0].type === "btn" ? 0 : 20

                Repeater {
                    model: parent.modelData

                    Rectangle {
                        id: ctl
                        required property var modelData
                        readonly property bool focused: modelData.ci !== undefined && modelData.ci === PaletteState.head
                        readonly property bool btn: modelData.type === "btn"
                        width: btn ? Math.floor(ctlRow.width / ctlRow.modelData.length) : inner.implicitWidth + 12
                        height: btn ? root.rowH + 8 : root.rowH + 4
                        color: btn && modelData.on ? Theme.accent : "transparent"

                        Icon {
                            visible: ctl.btn
                            anchors.centerIn: parent
                            size: Mode.barFont * 1.6
                            text: ctl.modelData.glyph ?? ""
                            color: ctl.modelData.on ? Theme.bg : ctl.focused ? Theme.accent : Theme.fg
                        }

                        Rectangle {
                            visible: ctl.focused && ctl.modelData.type !== "seg"
                            anchors.horizontalCenter: ctl.btn ? parent.horizontalCenter : undefined
                            x: ctl.btn ? 0 : inner.x
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 2
                            width: ctl.btn ? Math.round(Mode.barFont * 1.4) : inner.width
                            height: 2
                            color: ctl.btn && ctl.modelData.on ? Theme.bg : Theme.accent
                        }

                        Row {
                            id: inner
                            visible: !ctl.btn
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Check {
                                visible: ctl.modelData.type === "check"
                                anchors.verticalCenter: parent.verticalCenter
                                checked: !!ctl.modelData.on
                            }

                            Label {
                                width: Math.min(implicitWidth, root.width - 80)
                                elide: Text.ElideRight
                                text: PaletteState.styled(ctl.modelData.label ?? "", [], Theme.fgMuted, Theme.fg, "")
                                textFormat: Text.StyledText
                                color: ctl.focused ? Theme.accent : ctl.modelData.type === "check" ? Theme.fg : Theme.fgMuted
                            }

                            Row {
                                visible: ctl.modelData.type === "seg"
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Repeater {
                                    model: ctl.modelData.options ?? []

                                    Rectangle {
                                        id: opt
                                        required property var modelData
                                        required property int index
                                        readonly property bool picked: index === ctl.modelData.value
                                        width: optText.implicitWidth + 16
                                        height: root.rowH - 4
                                        color: picked ? Theme.accent : "transparent"

                                        Label {
                                            id: optText
                                            anchors.centerIn: parent
                                            text: opt.modelData
                                            color: opt.picked ? Theme.bg : ctl.focused ? Theme.fg : Theme.fgDim
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: PaletteSources.of("power").setProfile(opt.index)
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            visible: ctl.modelData.type === "check" || ctl.btn
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                PaletteState.headAct(ctl.modelData.ci);
                                root.acted();
                            }
                        }
                    }
                }
            }
        }
    }
}
