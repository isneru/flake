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
    readonly property int cols: Math.min(2, wells.length)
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

    onDraggingChanged: if (!dragging) grace.restart()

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

    Rectangle {
        id: card

        width: 460
        height: col.implicitHeight + root.pad * 2
        color: Mode.alpha(Theme.bgDim, 0.94)
        border.width: 1
        border.color: Theme.border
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

            Text {
                width: parent.width
                text: root.what || "drop here"
                elide: Text.ElideMiddle
                color: Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize
                renderType: Text.NativeRendering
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
                        height: root.cols === 1 ? 120 : root.wells.length > 2 ? 100 : Math.round(width * 0.75)
                        color: Theme.bgAlt
                        border.width: hot ? 2 : 1
                        border.color: hot ? (dead ? Theme.warning : Theme.accent) : Theme.border

                        onOverChanged: root.overs += over ? 1 : -1
                        Component.onDestruction: if (over) root.overs -= 1

                        Behavior on border.color {
                            ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }

                        Portal {
                            anchors.fill: parent
                            anchors.margins: 2
                            horizon: 0.64
                            cell: 3
                            ink: Theme.alpha(row.dead ? Theme.fgMuted : Theme.accent, row.hot ? 0.9 : 0.25)
                            paper: Theme.bgAlt

                            Behavior on ink {
                                ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                            }

                            NumberAnimation on surge {
                                id: rush
                                running: false
                                from: 0
                                to: 2
                                duration: 420
                                easing.type: Easing.InQuad
                            }
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(label.implicitWidth, row.width - 24) + 12
                            height: label.implicitHeight + 10
                            color: row.hot ? (row.dead ? Theme.warning : Theme.accent) : Theme.bgAlt

                            Text {
                                id: label
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, row.width - 24)
                                text: row.modelData.label
                                elide: Text.ElideRight
                                color: row.hot ? Theme.bg : row.dead ? Theme.fgMuted : Theme.fg
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize
                                renderType: Text.NativeRendering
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
                                rush.restart();
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: chip
            width: Math.min(chipLabel.implicitWidth + 16, 220)
            height: chipLabel.implicitHeight + 8
            color: Theme.bg
            border.width: 1
            border.color: Theme.accent
            opacity: 0

            Text {
                id: chipLabel
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 204)
                text: root.what
                elide: Text.ElideMiddle
                color: Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize - 1
                renderType: Text.NativeRendering
            }
        }
    }

    SequentialAnimation {
        id: pull
        PropertyAction { target: chip; property: "opacity"; value: 1 }
        PropertyAction { target: chip; property: "scale"; value: 1 }
        ParallelAnimation {
            NumberAnimation { target: chip; property: "x"; to: root.chipTo.x - chip.width / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "y"; to: root.chipTo.y - chip.height / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "scale"; to: 0.15; duration: 380; easing.type: Easing.InQuad }
            NumberAnimation { target: chip; property: "opacity"; to: 0; duration: 380; easing.type: Easing.InQuad }
        }
        PauseAnimation { duration: 60 }
        ScriptAction { script: root.holding = false }
    }
}
