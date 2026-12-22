import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

Drop {
    id: root

    readonly property bool open: Screencast.pending && !Screencast.picking
    readonly property int cols: 4

    shown: open
    title: "share your screen"
    readonly property int cellW: Math.floor(Math.min(1400, width * 0.72) / cols)
    bodyWidth: Math.max(440, Math.min(rows.length, cols) * cellW - 28)
    bodyHeight: Math.min(Math.ceil(rows.length / cols), 2) * grid.cellHeight
    WlrLayershell.namespace: "quickshell-bare-share"

    readonly property var rows: {
        const out = [];
        for (const s of Quickshell.screens)
            out.push({ sel: "screen:" + s.name, label: /^eDP/.test(s.name) ? "laptop screen" : (s.model || s.name), right: `${s.name}, ${s.width}×${s.height}`, source: s });
        for (const w of Screencast.windows) {
            const app = Menu.short(w.appId) || "unknown app";
            out.push({ sel: "window:" + w.handle, label: Menu.line(w.title) || "untitled", right: app, source: Screencast.toplevelFor(w) });
        }
        return out;
    }

    onOpenChanged: if (open) {
        grid.currentIndex = 0;
        grid.forceActiveFocus();
    }

    function accept() {
        const r = rows[grid.currentIndex];
        if (r)
            Screencast.pick(r.sel);
    }

    GridView {
        id: grid
        width: parent.width + 28
        height: parent.height
        cellWidth: root.cellW
        cellHeight: Math.round((cellWidth - 28) * 9 / 16) + Theme.themeSize * 3 + 28
        clip: true
        focus: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)

        Keys.onReturnPressed: root.accept()
        Keys.onEnterPressed: root.accept()
        Keys.onEscapePressed: Screencast.cancel()
        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_R)
                Screencast.pickRegion();
            else if (k === Qt.Key_H)
                grid.moveCurrentIndexLeft();
            else if (k === Qt.Key_L)
                grid.moveCurrentIndexRight();
            else if (k === Qt.Key_K)
                grid.moveCurrentIndexUp();
            else if (k === Qt.Key_J)
                grid.moveCurrentIndexDown();
            else
                return;
            event.accepted = true;
        }

        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool picked: index === grid.currentIndex
            property real rise: 1
            width: grid.cellWidth
            height: grid.cellHeight
            opacity: rise

            Component.onCompleted: if (root.t < 1) {
                rise = 0;
                tileIn.start();
            }

            SequentialAnimation {
                id: tileIn
                NumberAnimation { target: tile; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
            }

            Rectangle {
                id: frame
                width: parent.width - 28
                height: Math.round(width * 9 / 16)
                color: Theme.bgAlt

                ScreencopyView {
                    id: view
                    readonly property real ar: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 16 / 9
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 8, (parent.height - 8) * ar)
                    height: width / ar
                    captureSource: tile.modelData.source ?? null
                    live: false
                    paintCursor: false
                    visible: hasContent
                }
            }

            Rectangle {
                id: name
                anchors.top: frame.bottom
                width: frame.width
                height: nameText.implicitHeight + 12
                color: tile.picked ? Theme.accent : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                }

                Text {
                    id: nameText
                    x: 8
                    width: parent.width - 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: tile.modelData.label
                    elide: Text.ElideRight
                    color: tile.picked ? Theme.bg : Theme.fgDim
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize
                    renderType: Text.NativeRendering
                }
            }

            Text {
                anchors.top: name.bottom
                anchors.topMargin: 4
                x: 8
                width: frame.width - 16
                text: tile.modelData.right
                elide: Text.ElideRight
                color: Theme.fgMuted
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize - 2
                renderType: Text.NativeRendering
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: grid.currentIndex = tile.index
                onClicked: Screencast.pick(tile.modelData.sel)
            }
        }
    }

    footer: [
        TextButton {
            label: "share"
            primary: true
            onClicked: root.accept()
        },
        TextButton {
            label: "share a region"
            onClicked: Screencast.pickRegion()
        },
        TextButton {
            label: "deny"
            onClicked: Screencast.cancel()
        }
    ]
}
