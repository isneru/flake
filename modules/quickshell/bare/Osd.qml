import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    property string kind: ""
    property var spec: BareState.specFor("")
    property var payload: ({})
    property bool showing: false

    readonly property string headline: kind === "shot" && payload.saved ? "Saved" : spec.label || payload.title || ""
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

    Connections {
        target: BareState

        function onOsdChanged() {
            if (BareState.osdKind !== "")
                root.spec = BareState.osd;
        }
        function onOsdDataChanged() {
            if (BareState.osdKind !== "")
                root.payload = BareState.osdData;
        }
        function onOsdKindChanged() {
            if (BareState.osdKind !== "") {
                root.kind = BareState.osdKind;
                root.spec = BareState.specFor(BareState.osdKind);
                root.payload = BareState.osdData;
            }
            root.showing = BareState.osdKind !== "";
        }
    }

    Reveal {
        id: reveal
        shown: root.showing
        width: box.width
        height: box.height

        Rectangle {
            id: box

            readonly property int pad: 8
            readonly property int cover: root.spec.art ? Math.round(Theme.themeSize * 3.6) : 0
            readonly property var lines: [
                root.headline !== "" ? head.implicitHeight : -1,
                root.detail !== "" ? sub.implicitHeight : -1,
                root.spec.bar ? 3 : -1
            ].filter(h => h >= 0)
            readonly property real textHeight: lines.reduce((a, h) => a + h, 0) + col.spacing * Math.max(0, lines.length - 1)

            width: root.spec.art ? 380 : 340
            height: Math.max(cover, textHeight) + pad * 2
            color: root.spec.color
            border.width: 1
            border.color: root.spec.color

            HoverHandler {
                onHoveredChanged: BareState.osdHovered = hovered
            }

            Item {
                visible: box.cover > 0
                x: box.pad
                anchors.verticalCenter: parent.verticalCenter
                width: box.cover
                height: box.cover
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: Theme.alpha(Theme.bg, 0.2)
                }

                Image {
                    readonly property bool letterboxed: /ytimg\.com\/vi\/[^/]+\/hqdefault/.test(root.spec.art)

                    anchors.centerIn: parent
                    width: letterboxed ? parent.width * 16 / 9 : parent.width
                    height: letterboxed ? parent.height * 4 / 3 : parent.height
                    source: root.spec.art
                    sourceSize: Qt.size(Math.round(width * 2), Math.round(height * 2))
                    fillMode: letterboxed ? Image.Stretch : Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: Motion.glide }
                    }
                }
            }

            Column {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: box.cover > 0 ? box.pad + box.cover + 10 : 10
                anchors.rightMargin: 10
                spacing: 4

                Row {
                    width: parent.width
                    spacing: 10
                    visible: root.headline !== ""

                    Text {
                        id: head
                        width: parent.width - (root.spec.save ? save.width + parent.spacing : 0)
                        text: root.headline
                        color: Theme.bg
                        wrapMode: root.spec.art ? Text.Wrap : Text.NoWrap
                        maximumLineCount: 2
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
                    id: sub
                    width: parent.width
                    text: root.detail
                    visible: text !== ""
                    wrapMode: Text.Wrap
                    maximumLineCount: root.spec.art ? 1 : 3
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
