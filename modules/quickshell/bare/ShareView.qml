import QtQuick
import "root:/singletons"

Item {
    id: root

    readonly property var group: PaletteSources.of("share")
    readonly property int cols: group.cols.share
    readonly property int gap: 10
    readonly property int tile: Math.floor((width - (cols - 1) * gap) / cols)
    readonly property var cur: PaletteState.current
    readonly property string wellsKey: JSON.stringify(LocalSend.targets.map(d => ({ key: d.fingerprint, label: d.alias, visible: d.visible })))
    readonly property var wells: JSON.parse(wellsKey).concat([{ key: ":other", label: "another device", visible: true, other: true }])
    readonly property int perRow: Math.min(3, wells.length)
    property bool dragging: false
    property bool dropped: false
    property var held: null
    property var heldKeys: []
    property string holdKey: ""
    property point chipTo: Qt.point(0, 0)

    implicitHeight: col.implicitHeight

    function ext(name) {
        const i = name.lastIndexOf(".");
        return i > 0 ? name.slice(i + 1).toLowerCase().slice(0, 5) : "file";
    }

    function info(m) {
        if (!m || m.action)
            return Shelf.count ? "" : "drop files on the bar to keep them here";
        if (m.kind === "message")
            return "a message, " + m.body.length + " characters";
        const parts = [m.label, m.dir];
        if (m.kind === "missing")
            parts.push("missing");
        else if (m.size)
            parts.push(m.size);
        return parts.join("   ");
    }

    function lift(cell, x, y) {
        const w = cell.m.args.what;
        root.held = w;
        root.heldKeys = w.text ? [":msg"] : w.paths;
        root.dropped = false;
        chipLabel.text = w.label;
        const p = cell.mapToItem(root, x, y);
        chip.x = p.x - chip.width / 2;
        chip.y = p.y - chip.height / 2;
        chip.opacity = 1;
        chip.scale = 1;
    }

    function release() {
        if (!root.dragging)
            return;
        chip.Drag.drop();
        root.dragging = false;
        if (!root.dropped)
            fade.restart();
    }

    function land(well, x, y) {
        root.dropped = true;
        const w = root.held;
        if (well.modelData.other) {
            fade.restart();
            return root.group.pickPeer(w);
        }
        if (!root.group.deliver(well.modelData.key, w)) {
            fade.restart();
            return;
        }
        root.holdKey = well.modelData.key;
        const c = well.mapToItem(root, well.width / 2, well.height / 2);
        root.chipTo = Qt.point(c.x, c.y);
        well.rush();
        pull.restart();
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    component Heading: Label {
        color: Theme.fgMuted
        font.pixelSize: Math.round(Mode.barFont * 0.8)
        font.letterSpacing: 1
    }

    Column {
        id: col
        width: parent.width
        spacing: 10

        Heading {
            width: parent.width
            text: "SHELF" + (Shelf.count ? "  " + Shelf.count : "") + (root.group.marked.length ? "   " + root.group.marked.length + " MARKED" : "")
        }

        GridView {
            id: grid
            width: parent.width + root.gap
            cellWidth: root.tile + root.gap
            cellHeight: root.tile + root.gap
            height: Math.max(1, Math.min(Math.ceil(count / root.cols), 3)) * cellHeight - root.gap
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: PaletteState.rows
            currentIndex: PaletteState.sel
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)

            delegate: Item {
                id: cell

                required property string json
                required property int index
                readonly property var m: JSON.parse(cell.json)
                readonly property bool picked: index === PaletteState.sel && PaletteState.head < 0
                readonly property bool armed: PaletteState.armed !== "" && PaletteState.armed === m.key
                readonly property bool lifted: root.dragging && root.heldKeys.includes(m.key)
                property real rise: 1

                width: root.tile
                height: root.tile
                opacity: rise * (lifted ? 0.35 : 1)
                transform: Translate { y: (1 - cell.rise) * Motion.shift }

                Component.onCompleted: if (Date.now() - PaletteState.movedAt < Motion.enter) {
                    rise = 0;
                    cellIn.start();
                }

                SequentialAnimation {
                    id: cellIn
                    PauseAnimation { duration: Motion.delay(cell.index) }
                    NumberAnimation { target: cell; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                }

                Rectangle {
                    anchors.fill: parent
                    color: cell.m.action ? "transparent" : Theme.bgAlt
                    border.width: cell.picked || cell.armed ? 2 : 1
                    border.color: cell.armed ? Theme.error : cell.picked ? Theme.accent : cell.m.kind === "missing" ? Theme.warning : Theme.border

                    Behavior on border.color {
                        ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                    }

                    Image {
                        anchors.fill: parent
                        anchors.margins: 2
                        visible: !!cell.m.image
                        source: visible ? Shelf.uri(cell.m.path) : ""
                        sourceSize.width: root.tile * 2
                        sourceSize.height: root.tile * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Label {
                        visible: !cell.m.image && !cell.m.action && cell.m.kind !== "message"
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -Math.round(Mode.barFont * 0.5)
                        text: cell.m.kind === "dir" ? "folder" : cell.m.kind === "missing" ? "gone" : root.ext(cell.m.label ?? "")
                        color: cell.m.kind === "missing" ? Theme.warning : Theme.fgMuted
                        font.pixelSize: Math.round(Mode.barFont * 1.3)
                    }

                    Label {
                        visible: !cell.m.image && !cell.m.action && cell.m.kind !== "message"
                        x: 8
                        width: parent.width - 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: cell.m.label ?? ""
                        color: cell.picked ? Theme.fg : Theme.fgDim
                        font.pixelSize: Math.round(Mode.barFont * 0.8)
                    }

                    Label {
                        visible: !!cell.m.action || cell.m.kind === "message"
                        anchors.fill: parent
                        anchors.margins: 10
                        text: cell.armed ? "Enter again to clear" : cell.m.kind === "message" ? cell.m.body : cell.m.label
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: Math.max(1, Math.floor(height / (font.pixelSize * 1.35)))
                        horizontalAlignment: cell.m.action ? Text.AlignHCenter : Text.AlignLeft
                        verticalAlignment: cell.m.action ? Text.AlignVCenter : Text.AlignTop
                        color: cell.armed ? Theme.error : cell.picked ? Theme.fg : Theme.fgDim
                        font.pixelSize: cell.m.action ? Mode.barFont : Math.round(Mode.barFont * 0.85)
                    }

                    Check {
                        visible: !!cell.m.on
                        x: 6
                        y: 6
                        checked: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    drag.target: cell.m.args?.what && cell.m.kind !== "missing" ? chip : null
                    drag.threshold: 6
                    onPressed: mouse => {
                        if (drag.target)
                            root.lift(cell, mouse.x, mouse.y);
                    }
                    onPositionChanged: mouse => {
                        if (drag.active)
                            root.dragging = true;
                        else
                            PaletteState.hover(cell.index, mapToItem(null, mouse.x, mouse.y));
                    }
                    onReleased: root.release()
                    onClicked: mouse => {
                        if (mouse.modifiers & Qt.ControlModifier) {
                            PaletteState.select(cell.index);
                            root.group.mark(PaletteState.level, cell.m);
                        } else {
                            PaletteState.click(cell.index, false);
                        }
                    }
                }
            }
        }

        Label {
            width: parent.width
            visible: text !== ""
            text: root.info(root.cur)
            elide: Text.ElideMiddle
            color: Theme.fgDim
            font.pixelSize: Math.round(Mode.barFont * 0.9)
        }

        Item {
            width: 1
            height: 4
        }

        Heading {
            width: parent.width
            text: "SEND TO"
        }

        Label {
            visible: !LocalSend.alive
            width: parent.width
            text: "LocalSend is not running."
            color: Theme.warning
        }

        Flow {
            visible: LocalSend.alive
            width: parent.width
            spacing: root.gap

            Repeater {
                model: root.wells

                Rectangle {
                    id: well

                    required property var modelData
                    readonly property bool dead: !modelData.visible
                    readonly property bool over: drop.containsDrag
                    readonly property bool hot: over || area.containsMouse || (pull.running && root.holdKey === modelData.key)

                    function rush() {
                        pool.pop();
                    }

                    width: Math.floor((parent.width - (root.perRow - 1) * root.gap) / root.perRow)
                    height: 100
                    color: Theme.bgAlt
                    border.width: hot ? 2 : 1
                    border.color: hot ? (dead ? Theme.warning : Theme.accent) : Theme.border

                    Behavior on border.color {
                        ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                    }

                    Portal {
                        id: pool
                        visible: !well.modelData.other
                        anchors.fill: parent
                        anchors.margins: 2
                        ink: Theme.alpha(well.dead ? Theme.fgMuted : Theme.accent, well.hot ? 0.9 : root.dragging ? 0.45 : 0.25)
                        heat: well.hot ? 1 : root.dragging ? 0.4 : 0
                        paper: Theme.bgAlt
                        hole: Qt.vector4d(width / 2, height / 2, wellLabel.width / 2 + 4, wellLabel.height / 2)

                        Behavior on ink {
                            ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(wellLabel.implicitWidth, well.width - 24) + 12
                        height: wellLabel.implicitHeight + 10
                        color: "transparent"

                        Label {
                            id: wellLabel
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, well.width - 24)
                            text: well.modelData.label
                            color: well.dead ? Theme.fgMuted : Theme.fg
                        }
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (well.modelData.other)
                                return root.group.pickPeer(root.group.chosen());
                            if (root.group.sendChosen(well.modelData.key))
                                PaletteState.close();
                        }
                    }

                    DropArea {
                        id: drop
                        anchors.fill: parent
                        keys: ["share"]
                        onDropped: d => {
                            d.accept();
                            root.land(well, d.x, d.y);
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: chip

        visible: root.dragging || pull.running || fade.running
        width: Math.min(chipLabel.implicitWidth + 16, 220)
        height: chipLabel.implicitHeight + 8
        color: Theme.bg
        border.width: 1
        border.color: Theme.accent
        Drag.active: root.dragging
        Drag.keys: ["share"]
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2

        Label {
            id: chipLabel
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 204)
            elide: Text.ElideMiddle
            font.pixelSize: Mode.barFont - 1
        }
    }

    SequentialAnimation {
        id: pull
        ParallelAnimation {
            NumberAnimation { target: chip; property: "x"; to: root.chipTo.x - chip.width / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "y"; to: root.chipTo.y - chip.height / 2; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: chip; property: "scale"; to: 0.15; duration: 380; easing.type: Easing.InQuad }
            NumberAnimation { target: chip; property: "opacity"; to: 0; duration: 380; easing.type: Easing.InQuad }
        }
        PauseAnimation { duration: 60 }
        ScriptAction { script: PaletteState.close() }
    }

    NumberAnimation {
        id: fade
        target: chip
        property: "opacity"
        to: 0
        duration: Motion.glide
    }
}
