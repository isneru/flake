import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

Sheet {
    id: root

    readonly property bool open: Screencast.pending && !Screencast.picking
    readonly property int cols: 4

    shown: open
    title: "Share your screen"
    sub: "pick a screen or a window"
    WlrLayershell.namespace: "quickshell-bare-share"

    readonly property var rows: {
        const out = [];
        for (const s of Quickshell.screens)
            out.push({ sel: "screen:" + s.name, label: s.name, right: `screen, ${s.width}×${s.height}`, source: s });
        for (const w of Screencast.windows) {
            const app = Menu.short(w.appId) || "unknown app";
            const title = app === "qutebrowser" ? w.title.replace(/ - qutebrowser$/, "") : w.title;
            out.push({ sel: "window:" + w.handle, label: Menu.line(title) || "untitled", right: app, source: Screencast.toplevelFor(w) });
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
        anchors.fill: parent
        cellWidth: Math.floor(width / root.cols)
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
            transform: Translate { y: (1 - tile.rise) * Motion.shift }

            Component.onCompleted: if (root.t < 1) {
                rise = 0;
                tileIn.start();
            }

            SequentialAnimation {
                id: tileIn
                PauseAnimation { duration: Motion.delay(tile.index) }
                NumberAnimation { target: tile; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
            }

            Rectangle {
                id: frame
                width: parent.width - 28
                height: Math.round(width * 9 / 16)
                color: Theme.bgAlt
                border.width: tile.picked ? 2 : 1
                border.color: tile.picked ? Theme.accent : Theme.border

                Behavior on border.color {
                    ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                }

                Text {
                    anchors.centerIn: parent
                    visible: !view.hasContent
                    text: "no preview"
                    color: Theme.fgMuted
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize - 2
                    renderType: Text.NativeRendering
                }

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

            Text {
                id: name
                anchors.top: frame.bottom
                anchors.topMargin: 10
                width: frame.width
                text: tile.modelData.label
                elide: Text.ElideRight
                color: tile.picked ? Theme.fg : Theme.fgDim
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
            }

            Text {
                anchors.top: name.bottom
                anchors.topMargin: 2
                width: frame.width
                text: tile.modelData.right
                elide: Text.ElideRight
                color: tile.picked ? Theme.accent : Theme.fgMuted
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
        Hint {
            key: "Enter"
            label: "share"
            primary: true
            interactive: true
            onClicked: root.accept()
        },
        Hint {
            key: "R"
            label: "share a region instead"
            interactive: true
            onClicked: Screencast.pickRegion()
        },
        Hint {
            key: "Esc"
            label: "deny"
            interactive: true
            onClicked: Screencast.cancel()
        }
    ]
}
