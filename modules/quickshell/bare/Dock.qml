import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    required property var modelData
    property bool barDrag: false
    property bool holding: false
    property real t: 0
    property string what: ""
    property string holdKey: ""
    property point chipTo: Qt.point(0, 0)
    property int overs: 0
    readonly property bool dragging: barDrag || overs > 0
    readonly property bool open: dragging || grace.running || holding
    readonly property string wellsKey: JSON.stringify([{ key: "shelf", label: "shelf", visible: true }]
        .concat(LocalSend.targets.map(d => ({ key: d.fingerprint, label: d.alias, visible: d.visible }))))
    readonly property var wells: JSON.parse(wellsKey)
    readonly property int cols: Math.min(3, wells.length)
    readonly property int pad: 12

    function describe(drag) {
        const paths = LocalSend.decodeAll(drag.hasUrls ? drag.urls : []);
        what = paths.length > 1 ? paths.length + " files" : paths.length ? LocalSend.name(paths[0]) : (drag.hasText ? "\"" + drag.text.trim().slice(0, 40) + "\"" : "");
    }

    function swallow(well, key, x, y) {
        holdKey = key;
        const c = well.mapToItem(card, well.width / 2, well.height / 2);
        chipTo = Qt.point(c.x, c.y);
        holding = true;
        chip.x = x - chip.width / 2;
        chip.y = y - chip.height / 2;
        pull.restart();
    }

    screen: root.modelData
    visible: open || t > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    anchors.bottom: true
    anchors.right: true
    margins.right: 4
    margins.bottom: 4
    implicitWidth: card.width
    implicitHeight: card.height

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property Region glass: Region {
        item: card
        radius: Mode.round
        Component.onCompleted: if (Wm.canvas)
            root.BackgroundEffect.blurRegion = this
    }

    onDraggingChanged: dragging ? LocalSend.wake() : grace.restart()

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Timer {
        id: grace
        interval: 350
    }


    Component.onCompleted: t = Qt.binding(() => root.open ? 1 : 0)

    Behavior on t {
        NumberAnimation {
            duration: root.open ? 260 : 200
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }

    Frame {
        id: card

        width: root.cols > 2 ? 560 : 460
        height: col.implicitHeight + root.pad * 2
        layer.enabled: root.t < 1
        layer.effect: Dither {
            progress: root.t
            origin: Qt.vector2d(0.85, 1)
            cell: 3
            soft: 2
        }

        Column {
            id: col

            x: root.pad
            y: root.pad
            width: card.width - root.pad * 2
            spacing: 10

            Row {
                width: parent.width
                spacing: Math.round(Mode.barFont * 0.6)

                Label {
                    text: "drop"
                    color: Theme.fgMuted
                }

                Label {
                    visible: root.what !== ""
                    width: Math.min(implicitWidth, parent.width - x - onWord.implicitWidth - parent.spacing)
                    elide: Text.ElideMiddle
                    text: root.what
                }

                Label {
                    id: onWord
                    text: root.what ? "on" : "here"
                    color: Theme.fgMuted
                }
            }

            Flow {
                width: parent.width
                spacing: 10

                Repeater {
                    model: root.wells

                    Rectangle {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property bool shelf: modelData.key === "shelf"
                        readonly property bool over: drop.containsDrag
                        readonly property bool dead: !modelData.visible
                        readonly property bool hot: over || (root.holding && root.holdKey === modelData.key)

                        width: Math.floor((col.width - (root.cols - 1) * 10) / root.cols)
                        height: Math.round(Mode.barFont * 3.2)
                        radius: Mode.roundCard
                        color: Theme.bg
                        border.width: 1
                        border.color: Theme.border

                        onOverChanged: root.overs += over ? 1 : -1
                        Component.onDestruction: if (over) root.overs -= 1

                        Portal {
                            id: portal
                            anchors.fill: parent
                            ink: Theme.alpha(row.dead ? Theme.fgMuted : Theme.accent, row.hot ? 0.9 : 0.45)
                            heat: row.hot ? 1 : 0.4
                            anchors.margins: 1
                            paper: Theme.bg
                            corner: Mode.roundCard
                            hole: Qt.vector4d(width / 2, height / 2, wellText.width / 2 + 8, wellText.height / 2 + 2)

                            Behavior on ink {
                                ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                            }
                        }

                        Column {
                            id: wellText
                            anchors.centerIn: parent

                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, row.width - 24)
                                text: row.modelData.label
                                color: row.dead ? Theme.fgMuted : Theme.fg
                            }

                            Label {
                                visible: row.dead
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "not visible"
                                color: Theme.fgMuted
                                font.pixelSize: Math.round(Mode.barFont * 0.85)
                            }
                        }

                        DropArea {
                            id: drop
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accepted = row.shelf ? drag.hasUrls : (drag.hasUrls || drag.hasText);
                                root.describe(drag);
                            }
                            onDropped: drop => {
                                const urls = drop.hasUrls ? drop.urls : [];
                                const text = drop.hasText ? drop.text : "";
                                const ok = row.shelf ? urls.length > 0 : LocalSend.beam(urls, text, row.modelData.key);
                                if (!ok) {
                                    drop.accepted = false;
                                    return;
                                }
                                if (row.shelf)
                                    Shelf.add(urls);
                                drop.accept(Qt.CopyAction);
                                const p = row.mapToItem(card, drop.x, drop.y);
                                root.swallow(row, row.modelData.key, p.x, p.y);
                                portal.pop();
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: chip
            property real shrink: 0
            scale: Math.pow(0.15, shrink)
            width: Math.min(chipLabel.implicitWidth + 16, 220)
            height: chipLabel.implicitHeight + 8
            radius: Mode.roundRow
            color: Theme.bg
            border.width: 1
            border.color: Theme.edge
            opacity: 0

            Label {
                id: chipLabel
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 204)
                text: root.what
                elide: Text.ElideMiddle
                font.pixelSize: Mode.barFont - 1
            }
        }
    }

    SequentialAnimation {
        id: pull
        PropertyAction { target: chip; property: "opacity"; value: 1 }
        PropertyAction { target: chip; property: "shrink"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: chip; property: "x"; to: root.chipTo.x - chip.width / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "y"; to: root.chipTo.y - chip.height / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "shrink"; to: 1; duration: 380; easing.type: Easing.Linear }
            NumberAnimation { target: chip; property: "opacity"; to: 0; duration: 380; easing.type: Easing.InQuad }
        }
        PauseAnimation { duration: 60 }
        ScriptAction { script: root.holding = false }
    }
}
