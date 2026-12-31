import QtQuick
import Quickshell
import "root:/singletons"
import "root:/store"
import "root:/components"
import "root:/keys"
import "root:/ui"

// The whole conversation, newest at the bottom (index 0), with every drawing in its place.
ListView {
    id: root

    required property Backend voice

    clip: true
    spacing: 8
    verticalLayoutDirection: ListView.BottomToTop
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: 600
    model: voice.talk

    // Kept beside the screenshots, and in the clipboard like them.
    readonly property string store: `
        dir="\${XDG_PICTURES_DIR:-$HOME/media/images}/drawings"
        file="$dir/drawing-$(date +%Y%m%d-%H%M%S).png"
        mkdir -p "$dir" && mv -- "$1" "$file" || exit 1
        wl-copy -t image/png < "$file"
        quickshell ipc call bare shotSaved "$file"
    `

    Rectangle {
        parent: root
        visible: root.contentHeight > root.height + 1 && (still.hovered || root.moving)
        anchors.right: parent.right
        anchors.rightMargin: -10
        width: 3
        radius: 1.5
        y: root.visibleArea.yPosition * root.height
        height: Math.max(16, root.visibleArea.heightRatio * root.height)
        color: Theme.alpha(Style.muted, 0.6)
    }

    HoverHandler {
        id: still
    }

    delegate: Item {
        id: entry

        required property int index
        required property string who
        required property string before
        required property string now
        required property int figure
        required property string time

        width: root.width
        height: figure ? 116 : line.height

        Text {
            id: line

            readonly property var plain: s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>")

            visible: !entry.figure
            width: parent.width - 48
            textFormat: Text.StyledText
            text: entry.who === "Diogo" ? plain(entry.now) : `<font color="${Style.dim}">${plain(entry.before)}</font> ${plain(entry.now)}`
            font.family: Style.family
            font.pixelSize: entry.who === "Diogo" ? Style.body : Math.round(Style.base * 1.15)
            lineHeight: 1.15
            color: entry.who === "Diogo" ? Theme.ansiGreen : entry.index === 0 ? Style.text : Style.dim
            opacity: root.voice.paused && entry.index === 0 && entry.who !== "Diogo" ? 0.5 : 1
            wrapMode: Text.Wrap
        }

        Text {
            anchors.right: parent.right
            y: 3
            text: entry.time
            font.family: Style.monoFamily
            font.pixelSize: Style.small
            color: Theme.time
        }

        IconButton {
            id: save

            property bool done: false

            visible: entry.figure > 0
            x: 212
            y: 86
            glyph: done ? "check" : "download"
            tint: done ? Theme.success : Style.dim
            onActivated: {
                const file = `${Quickshell.env("XDG_RUNTIME_DIR")}/assistant-drawing-${entry.figure}.png`;
                paper.color = Theme.bg;
                paper.grabToImage(shot => {
                    paper.color = "transparent";
                    done = shot.saveToFile(file);
                    if (done)
                        Quickshell.execDetached(["sh", "-c", root.store, "sh", file]);
                    else
                        root.voice.error = "Could not save the drawing.";
                    fresh.restart();
                }, Qt.size(2400, Math.round(2400 * paper.height / paper.width)));
            }

            Timer {
                id: fresh
                interval: 1600
                onTriggered: save.done = false
            }
        }

        Rectangle {
            readonly property bool open: root.voice.peek === entry.figure

            visible: entry.figure > 0
            width: 206
            height: 116
            radius: Mode.roundRow
            color: on.hovered ? Style.surfaceActive : Style.surface

            HoverHandler {
                id: on
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: root.voice.peek = parent.open ? 0 : entry.figure
            }

            Rectangle {
                id: paper
                anchors.fill: parent
                anchors.margins: 6
                color: "transparent"

                Loader {
                    active: entry.figure > 0
                    anchors.fill: parent
                    sourceComponent: Board {
                        still: true
                        shown: root.voice.figures[entry.figure] ?? []
                    }
                }
            }
            Rectangle {
                visible: parent.open || on.hovered
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                width: 24
                height: 24
                radius: 12
                color: Theme.bg

                Icon {
                    anchors.centerIn: parent
                    text: entry.figure === root.voice.peek ? "x" : "maximize-2"
                    size: 13
                    color: Theme.accent
                }
            }
        }
    }
}
