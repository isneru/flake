import QtQuick
import "root:/singletons"

Item {
    id: root

    readonly property var group: PaletteSources.of("share")
    readonly property int gap: 10
    readonly property int rowH: Mode.barFont + 14
    readonly property int maxRows: 8
    readonly property var all: PaletteState.items.map((m, i) => Object.assign({ i: i }, m))
    readonly property var files: all.filter(m => !m.action && !m.device)
    readonly property var acts: all.filter(m => m.action)
    readonly property var devs: all.filter(m => m.device)
    readonly property int perRow: Math.max(1, Math.min(3, devs.length))
    readonly property bool marking: group.marked.length > 0
    readonly property var what: {
        PaletteState.current;
        root.group.aim;
        root.group.marked;
        return root.group.chosen();
    }
    property bool dragging: false
    property bool dropped: false
    property var held: null
    property var heldKeys: []
    property string holdKey: ""
    property point chipTo: Qt.point(0, 0)

    implicitHeight: col.implicitHeight

    function aimAt() {
        if (PaletteState.current?.args?.what)
            root.group.aim = PaletteState.current;
    }

    Component.onCompleted: aimAt()

    Connections {
        target: PaletteState
        function onCurrentChanged() {
            root.aimAt();
            const n = root.files.findIndex(m => m.i === PaletteState.sel);
            if (n >= 0)
                list.positionViewAtIndex(n, ListView.Contain);
        }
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
        chip.shrink = 0;
    }

    function release() {
        if (!root.dragging)
            return;
        chip.Drag.drop();
        root.dragging = false;
        if (!root.dropped)
            fade.restart();
    }

    function land(well) {
        root.dropped = true;
        const w = root.held;
        if (well.m.other) {
            fade.restart();
            return root.group.pickPeer(w);
        }
        if (!root.group.deliver(well.m.fp, w)) {
            fade.restart();
            return;
        }
        root.holdKey = well.m.key;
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

    TextMetrics {
        id: leadSize
        font.family: Theme.themeMono
        font.pixelSize: Math.round(Mode.barFont * 0.85)
        text: "text"
    }

    Column {
        id: col
        width: parent.width
        spacing: 12

        ListView {
            id: list
            visible: root.files.length > 0
            width: parent.width
            height: Math.min(root.files.length, root.maxRows) * root.rowH
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.files

            delegate: Rectangle {
                id: cell

                required property var modelData
                readonly property var m: modelData
                readonly property bool picked: m.i === PaletteState.sel && PaletteState.head < 0
                readonly property bool lifted: root.dragging && root.heldKeys.includes(m.key)
                readonly property color ink: picked ? Theme.bg : Theme.fg
                readonly property color dim: picked ? Theme.alpha(Theme.bg, 0.75) : Theme.fgMuted

                width: ListView.view.width
                height: root.rowH
                radius: Mode.roundRow
                opacity: lifted ? 0.35 : 1
                color: picked ? Theme.accent : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                }

                Row {
                    id: lead
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Check {
                        visible: root.marking
                        anchors.verticalCenter: parent.verticalCenter
                        checked: !!cell.m.on
                        inverted: cell.picked
                    }

                    Item {
                        width: Math.max(34, Math.ceil(leadSize.width))
                        height: 20
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            id: thumb
                            anchors.fill: parent
                            visible: !!cell.m.image && status === Image.Ready
                            source: cell.m.image ? Shelf.uri(cell.m.path) : ""
                            sourceSize: Qt.size(68, 40)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Label {
                            visible: !thumb.visible
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            text: cell.m.ext ?? ""
                            color: cell.picked ? cell.dim : cell.m.kind === "missing" ? Theme.warning : Theme.kind
                            font.pixelSize: leadSize.font.pixelSize
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, Math.min(implicitWidth, cell.width - lead.x - x - 12 - (right.implicitWidth > 0 ? Math.min(right.implicitWidth, cell.width * 0.4) + 16 : 0)))
                        text: cell.m.label ?? ""
                        elide: Text.ElideMiddle
                        color: cell.ink
                    }
                }

                Label {
                    id: right
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, cell.width * 0.4)
                    elide: Text.ElideLeft
                    text: cell.m.right ?? ""
                    color: cell.picked ? cell.dim : cell.m.kind === "missing" ? Theme.warning : Theme.number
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
                            PaletteState.hover(cell.m.i, mapToItem(null, mouse.x, mouse.y));
                    }
                    onReleased: root.release()
                    onClicked: mouse => {
                        if (mouse.modifiers & Qt.ControlModifier) {
                            PaletteState.select(cell.m.i);
                            root.group.mark(PaletteState.level, cell.m);
                        } else {
                            PaletteState.click(cell.m.i, false);
                        }
                    }
                }
            }
        }

        Flow {
            id: actions
            visible: root.acts.length > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: root.acts

                TextButton {
                    required property var modelData
                    readonly property bool picked: modelData.i === PaletteState.sel && PaletteState.head < 0
                    readonly property bool armed: PaletteState.armed !== "" && PaletteState.armed === modelData.key
                    label: armed ? "enter again to clear" : modelData.label
                    primary: picked || armed
                    color: armed ? Theme.error : picked ? Theme.accent : hovered ? Theme.bgAlt : "transparent"
                    width: Math.min(implicitWidth, actions.width)
                    onClicked: PaletteState.click(modelData.i, false)
                }
            }
        }

        Column {
            visible: root.devs.length > 0 || !LocalSend.alive
            width: parent.width
            spacing: 8

            Label {
                visible: !LocalSend.alive
                width: parent.width
                text: "LocalSend is not running"
                color: Theme.warning
            }

            Row {
                visible: root.devs.length > 0
                width: parent.width
                spacing: Math.round(Mode.barFont * 0.6)

                Label {
                    text: "send"
                    color: Theme.fgMuted
                }

                Label {
                    width: Math.min(implicitWidth, parent.width - x - toWord.implicitWidth - parent.spacing)
                    elide: Text.ElideMiddle
                    text: root.what?.label ?? "the selected file"
                    color: root.what ? Theme.fg : Theme.fgMuted
                }

                Label {
                    id: toWord
                    text: "to"
                    color: Theme.fgMuted
                }
            }

            Flow {
                visible: root.devs.length > 0
                width: parent.width
                spacing: root.gap

                Repeater {
                    model: root.devs

                    Rectangle {
                        id: well

                        required property var modelData
                        readonly property var m: modelData
                        readonly property bool picked: m.i === PaletteState.sel && PaletteState.head < 0
                        readonly property bool dead: !m.visible
                        readonly property bool over: drop.containsDrag
                        readonly property bool hot: over || (pull.running && root.holdKey === m.key)

                        function rush() {
                            pool.pop();
                        }

                        width: Math.floor((parent.width - (root.perRow - 1) * root.gap) / root.perRow)
                        height: Math.round(Mode.barFont * 3.2)
                        radius: Mode.roundCard
                        color: well.picked ? Theme.accent : Theme.bgAlt

                        Behavior on color {
                            ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }

                        Portal {
                            id: pool
                            visible: !well.m.other && !well.picked && (root.dragging || well.hot || pull.running)
                            anchors.fill: parent
                            ink: Theme.alpha(well.dead ? Theme.fgMuted : Theme.accent, well.hot ? 0.9 : 0.45)
                            heat: well.hot ? 1 : 0.4
                            paper: Theme.bgAlt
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
                                width: Math.min(implicitWidth, well.width - 24)
                                text: well.m.label
                                color: well.picked ? Theme.bg : well.dead ? Theme.fgMuted : Theme.fg
                            }

                            Label {
                                visible: well.dead
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "not visible"
                                color: well.picked ? Theme.alpha(Theme.bg, 0.75) : Theme.fgMuted
                                font.pixelSize: Math.round(Mode.barFont * 0.85)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => PaletteState.hover(well.m.i, mapToItem(null, mouse.x, mouse.y))
                            onClicked: PaletteState.click(well.m.i, false)
                        }

                        DropArea {
                            id: drop
                            anchors.fill: parent
                            keys: ["share"]
                            onDropped: d => {
                                d.accept();
                                root.land(well);
                            }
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
        visible: root.dragging || pull.running || fade.running
        width: Math.min(chipLabel.implicitWidth + 16, 220)
        height: chipLabel.implicitHeight + 8
        radius: Mode.roundRow
        color: Theme.bg
        border.width: 1
        border.color: Theme.edge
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
            NumberAnimation { target: chip; property: "shrink"; to: 1; duration: 380; easing.type: Easing.Linear }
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
