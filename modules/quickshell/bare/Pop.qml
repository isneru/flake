import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    property var lines: []
    property int anchor: 0
    property string image: ""
    property bool leaving: false
    readonly property bool open: lines.length > 0 && !leaving

    visible: reveal.mapped
    color: "transparent"

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-pop"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    onLinesChanged: if (lines.length) {
        leaving = false;
        clear.stop();
    }

    function close(): void {
        root.leaving = true;
        clear.restart();
    }

    Timer {
        id: clear
        interval: Motion.exit + 30
        onTriggered: {
            root.lines = [];
            root.image = "";
            root.leaving = false;
        }
    }

    Reveal {
        id: reveal
        anchors.fill: parent
        shown: root.open

        Rectangle {
            id: box

            readonly property int pad: 10

            x: Math.round(Math.max(4, Math.min(parent.width - width - 4, root.anchor - width / 2)))
            y: parent.height - height
            implicitWidth: col.implicitWidth + box.pad * 2
            implicitHeight: col.implicitHeight + box.pad
            width: implicitWidth
            height: implicitHeight
            radius: Mode.radius
            color: Mode.alpha(Theme.bgDim, 0.94)
            border.width: 1
            border.color: Theme.border

            Column {
                id: col
                anchors.centerIn: parent
                spacing: 2

                Image {
                    visible: root.image !== ""
                    source: root.image
                    width: 240
                    height: 240
                    fillMode: Image.PreserveAspectFit
                    smooth: false
                    cache: false
                }

                Repeater {
                    model: root.lines

                    Text {
                        required property var modelData
                        width: Math.min(implicitWidth, root.width - 8 - box.pad * 2)
                        text: modelData
                        wrapMode: Text.Wrap
                        color: Theme.fg
                        font.family: Theme.themeMono
                        font.pixelSize: Mode.barFont
                        renderType: Text.NativeRendering
                    }
                }
            }
        }
    }
}
