import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    property var spec: BareState.osd
    property var payload: BareState.osdData
    readonly property bool showing: BareState.isOsd

    readonly property string headline: BareState.osdKind === "shot" && payload.saved ? "Saved" : spec.label || payload.title || ""
    readonly property string detail: spec.sub || payload.artist || ""

    visible: reveal.mapped
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors.top: true
    margins.top: Math.round((root.screen?.height ?? 1080) * 0.1)
    implicitWidth: box.width
    implicitHeight: box.height

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Binding {
        target: root
        property: "spec"
        value: BareState.osd
        when: BareState.isOsd
        restoreMode: Binding.RestoreNone
    }

    Binding {
        target: root
        property: "payload"
        value: BareState.osdData
        when: BareState.isOsd
        restoreMode: Binding.RestoreNone
    }

    Reveal {
        id: reveal
        shown: root.showing
        width: box.width
        height: box.height

        Rectangle {
            id: box

            width: 340
            height: col.implicitHeight + 16
            radius: Mode.radius
            color: root.spec.color
            border.width: 1
            border.color: root.spec.color

            HoverHandler {
                onHoveredChanged: BareState.osdHovered = hovered
            }

            Column {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 4

                Row {
                    width: parent.width
                    spacing: 10
                    visible: root.headline !== ""

                    Text {
                        id: head
                        width: parent.width - (save.visible ? save.width + parent.spacing : 0)
                        text: root.headline
                        color: Theme.bg
                        elide: Text.ElideRight
                        font.family: Theme.themeMono
                        font.pixelSize: Theme.themeSize
                        renderType: Text.NativeRendering
                    }

                    Rectangle {
                        id: save
                        anchors.verticalCenter: head.verticalCenter
                        visible: root.spec.save
                        width: saveText.implicitWidth + 14
                        height: saveText.implicitHeight + 2
                        color: saveArea.containsMouse ? Theme.bg : "transparent"
                        border.width: 1
                        border.color: Theme.bg

                        Text {
                            id: saveText
                            anchors.centerIn: parent
                            text: "save"
                            color: saveArea.containsMouse ? root.spec.color : Theme.bg
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSize - 2
                            renderType: Text.NativeRendering
                        }

                        MouseArea {
                            id: saveArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: BareState.saveShot()
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: root.detail
                    visible: text !== ""
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    color: Theme.bg
                    elide: Text.ElideRight
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize - 2
                    renderType: Text.NativeRendering
                }

                Rectangle {
                    width: parent.width
                    height: 3
                    visible: root.spec.bar
                    color: Theme.alpha(Theme.bg, 0.25)

                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(100, root.spec.pct)) / 100
                        height: parent.height
                        color: Theme.bg

                        Behavior on width {
                            enabled: reveal.settled
                            NumberAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }
                    }
                }
            }
        }
    }
}
