import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/components"
import "root:/singletons"

PanelWindow {
    id: root

    readonly property int rowH: Mode.barFont + 10
    readonly property int secH: Mode.barFont + 8
    readonly property int maxRows: 14
    readonly property int cols: 4
    property bool fresh: false
    property real sink: 0

    visible: reveal.mapped
    screen: Quickshell.screens.find(s => s.name === PaletteState.screen) ?? Quickshell.screens[0]
    color: "transparent"

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-palette"
    WlrLayershell.keyboardFocus: PaletteState.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: PaletteState
        function onOpenChanged() {
            if (PaletteState.open)
                input.forceActiveFocus();
        }
        function onMovedAtChanged() {
            root.fresh = true;
            freshEnd.restart();
            if (PaletteState.moveDir !== 0) {
                sinkAnim.from = PaletteState.moveDir;
                sinkAnim.restart();
            }
        }
    }

    Timer {
        id: freshEnd
        interval: Motion.enter
        onTriggered: root.fresh = false
    }

    NumberAnimation {
        id: sinkAnim
        target: root
        property: "sink"
        to: 0
        duration: Motion.morph
        easing.type: Motion.curve
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        anchors.fill: parent
        enabled: PaletteState.open
        onClicked: PaletteState.close()
    }

    Repeater {
        model: Math.max(0, Math.min(PaletteState.stack.length - 1, 3))

        Rectangle {
            required property int index
            readonly property real depth: index + 1 - root.sink
            x: Math.round(reveal.x + depth * 14)
            y: Math.round(reveal.y - depth * 5)
            width: Math.round(card.width - depth * 28)
            height: 5
            opacity: reveal.t
            color: Mode.alpha(Theme.bgDim, 0.80 - depth * 0.18)
            border.width: 1
            border.color: Theme.alpha(Theme.border, 1 - depth * 0.25)
        }
    }

    Reveal {
        id: reveal
        shown: PaletteState.open
        x: Math.round((parent.width - width) / 2)
        y: Math.round(parent.height * 0.16)
        width: card.width
        height: card.height

        Rectangle {
            id: card
            width: Math.min(PaletteState.cardWidth, root.width - 48)
            height: body.implicitHeight
            clip: true

            Behavior on height {
                enabled: reveal.settled
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
            Behavior on width {
                enabled: reveal.settled
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
            color: Mode.alpha(Theme.bgDim, 0.80)
            border.width: 1
            border.color: Theme.border

            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: body
                width: parent.width

                Item {
                    width: parent.width
                    height: root.rowH + 8

                    Row {
                        id: prompt
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        FadeText {
                            width: Math.min(implicitWidth, Math.round(card.width * 0.6))
                            height: implicitHeight
                            keepEnd: true
                            text: PaletteState.styled(PaletteState.stack.map(l => l.title).join(" > ") + ":", [], Theme.accent, Theme.fg, "")
                            textFormat: Text.StyledText
                            color: Theme.accent
                        }

                        Rectangle {
                            visible: !!PaletteState.scopeInfo
                            anchors.verticalCenter: parent.verticalCenter
                            width: chipText.implicitWidth + 12
                            height: root.rowH - 4
                            color: Theme.accent

                            Label {
                                id: chipText
                                anchors.centerIn: parent
                                text: PaletteState.scopeInfo?.title ?? ""
                                color: Theme.bg
                            }
                        }
                    }

                    TextInput {
                        id: input
                        anchors.left: prompt.right
                        anchors.leftMargin: 8
                        anchors.right: count.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: PaletteState.query
                        color: Theme.fg
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        font.family: Theme.themeMono
                        font.pixelSize: Mode.barFont
                        renderType: Text.NativeRendering
                        echoMode: PaletteState.password ? TextInput.Password : TextInput.Normal
                        passwordCharacter: "*"
                        clip: true
                        focus: true
                        onTextEdited: PaletteState.query = text

                        Label {
                            visible: input.text === ""
                            text: PaletteState.password ? "" : PaletteState.stack.length > 1 ? "filter " + PaletteState.level.title : PaletteState.scopeInfo?.hint ?? "search"
                            color: Theme.fgMuted
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Keys.onPressed: event => {
                            const k = event.key, ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
                            const step = PaletteState.drawn ? PaletteState.cols : PaletteState.grid ? root.cols : 1;
                            if (k === Qt.Key_Escape)
                                PaletteState.armed ? PaletteState.close() : PaletteState.back();
                            else if (k === Qt.Key_Down || (ctrl && k === Qt.Key_J))
                                PaletteState.move(step);
                            else if (k === Qt.Key_Up || (ctrl && k === Qt.Key_K))
                                PaletteState.move(-step);
                            else if (k === Qt.Key_Tab)
                                PaletteState.move(1);
                            else if (k === Qt.Key_Backtab)
                                PaletteState.move(-1);
                            else if (k === Qt.Key_Left || k === Qt.Key_Right) {
                                const d = k === Qt.Key_Left ? -1 : 1;
                                if (!PaletteState.side(d)) {
                                    if (PaletteState.grid || PaletteState.drawn)
                                        PaletteState.move(d);
                                    else if (d > 0 && input.cursorPosition === input.text.length && PaletteState.current?.menu)
                                        PaletteState.activate(false);
                                    else if (d > 0 && input.cursorPosition === input.text.length && PaletteState.current?.complete)
                                        PaletteState.query = PaletteState.current.complete;
                                    else
                                        return;
                                }
                            } else if (k === Qt.Key_Return || k === Qt.Key_Enter)
                                PaletteState.activate(!!ctrl, !!shift);
                            else if (k === Qt.Key_Backspace && input.text === "" && (PaletteState.scope || PaletteState.stack.length > 1))
                                PaletteState.back();
                            else
                                return;
                            event.accepted = true;
                        }
                    }

                    Label {
                        id: count
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !PaletteState.password
                        text: PaletteState.items.length ? (Math.min(PaletteState.sel + 1, PaletteState.items.length) + "/" + PaletteState.items.length) : "0"
                        color: Theme.fgMuted
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.border
                }

                Item {
                    visible: PaletteState.header.length > 0
                    width: parent.width
                    height: visible ? headCol.implicitHeight + 8 : 0

                    Column {
                        id: headCol
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: [PaletteState.header.filter(c => c.type !== "seg" && c.type !== "btn"), PaletteState.header.filter(c => c.type === "btn"), PaletteState.header.filter(c => c.type === "seg")].filter(l => l.length > 0)

                            Flow {
                                id: ctlRow
                                required property var modelData
                                width: card.width - 24
                                spacing: modelData[0].type === "btn" ? 0 : 20

                                Repeater {
                                    model: parent.modelData

                                    Rectangle {
                                        id: ctl
                                        required property var modelData
                                        readonly property bool focused: modelData.ci !== undefined && modelData.ci === PaletteState.head
                                        readonly property bool btn: modelData.type === "btn"
                                        width: btn ? Math.floor(ctlRow.width / ctlRow.modelData.length) : inner.implicitWidth + 12
                                        height: btn ? root.rowH - 4 : root.rowH
                                        color: btn && modelData.on ? Theme.accent : focused ? Theme.bgAlt : "transparent"
                                        border.width: btn || focused ? 1 : 0
                                        border.color: btn && focused ? Theme.fg : Theme.border

                                        Icon {
                                            visible: ctl.btn
                                            anchors.centerIn: parent
                                            size: Mode.barFont * 1.3
                                            font.family: "Material Symbols Sharp"
                                            text: ctl.modelData.glyph ?? ""
                                            color: ctl.modelData.on ? Theme.bg : ctl.focused ? Theme.fg : Theme.fgDim
                                        }

                                        Row {
                                            id: inner
                                            visible: !ctl.btn
                                            x: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8

                                            Check {
                                                visible: ctl.modelData.type === "check"
                                                anchors.verticalCenter: parent.verticalCenter
                                                checked: !!ctl.modelData.on
                                            }

                                            Label {
                                                width: Math.min(implicitWidth, card.width - 80)
                                                elide: Text.ElideRight
                                                text: PaletteState.styled(ctl.modelData.label ?? "", [], Theme.fgMuted, Theme.fg, "")
                                                textFormat: Text.StyledText
                                                color: ctl.modelData.type === "check" ? Theme.fg : Theme.fgMuted
                                            }

                                            Row {
                                                visible: ctl.modelData.type === "seg"
                                                anchors.verticalCenter: parent.verticalCenter

                                                Repeater {
                                                    model: ctl.modelData.options ?? []

                                                    Rectangle {
                                                        id: opt
                                                        required property var modelData
                                                        required property int index
                                                        readonly property bool picked: index === ctl.modelData.value
                                                        width: optText.implicitWidth + 16
                                                        height: root.rowH - 4
                                                        color: picked ? Theme.accent : "transparent"
                                                        border.width: 1
                                                        border.color: Theme.border

                                                        Label {
                                                            id: optText
                                                            anchors.centerIn: parent
                                                            text: opt.modelData
                                                            color: opt.picked ? Theme.bg : Theme.fgDim
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: PaletteSources.of("power").setProfile(opt.index)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            visible: ctl.modelData.type === "check" || ctl.btn
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                PaletteState.headAct(ctl.modelData.ci);
                                                input.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: PaletteState.header.length > 0
                    width: parent.width
                    height: 1
                    color: Theme.border
                }

                ListView {
                    id: list
                    readonly property int rowH: root.rowH
                    readonly property int secH: root.secH
                    readonly property int iconSize: Math.round(Mode.barFont * 1.3)
                    visible: !PaletteState.grid && !PaletteState.drawn && PaletteState.items.length > 0
                    width: parent.width
                    height: visible ? Math.min(PaletteState.items.length, root.maxRows) * root.rowH + PaletteState.items.slice(0, root.maxRows).filter(i => i.section).length * root.secH + 8 : 0
                    topMargin: 4
                    bottomMargin: 4
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: PaletteState.grid ? null : PaletteState.rows
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                    onModelChanged: {
                        currentIndex = PaletteState.sel;
                        positionViewAtIndex(currentIndex, ListView.Contain);
                    }

                    Connections {
                        target: PaletteState
                        function onSelChanged() {
                            list.currentIndex = PaletteState.sel;
                        }
                        function onItemsChanged() {
                            list.currentIndex = PaletteState.sel;
                            Qt.callLater(() => list.positionViewAtIndex(list.currentIndex, ListView.Contain));
                        }
                    }

                    Rectangle {
                        readonly property Item cur: list.currentItem
                        parent: list.contentItem
                        z: -1
                        visible: !!cur && PaletteState.head < 0 && !!PaletteState.current && !PaletteState.current.info
                        width: list.width
                        height: list.rowH
                        y: cur ? cur.y + (cur.modelData.section ? list.secH : 0) : 0
                        opacity: cur ? cur.rise : 1
                        color: PaletteState.armed && PaletteState.armed === PaletteState.current?.key ? Theme.error : Theme.accent

                        Behavior on y {
                            enabled: !root.fresh
                            NumberAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }
                    }

                    delegate: Item {
                        id: row
                        required property string json
                        required property int index
                        readonly property var modelData: JSON.parse(row.json)
                        readonly property bool picked: index === PaletteState.sel && PaletteState.head < 0 && !modelData.info
                        readonly property bool armed: picked && PaletteState.armed !== "" && PaletteState.armed === modelData.key
                        readonly property int rowH: ListView.view.rowH
                        readonly property int secH: ListView.view.secH
                        readonly property int iconSize: ListView.view.iconSize
                        property color ink: picked ? Theme.bg : Theme.fg
                        property color dim: picked ? Theme.alpha(Theme.bg, 0.75) : Theme.fgMuted
                        property real rise: 1

                        Behavior on ink {
                            ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }
                        Behavior on dim {
                            ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
                        }

                        width: ListView.view.width
                        height: (modelData.section ? row.secH : 0) + row.rowH
                        opacity: rise
                        transform: Translate { x: (1 - row.rise) * Motion.shift * (PaletteState.moveDir > 0 ? 1 : -1) }

                        Component.onCompleted: if (Date.now() - PaletteState.movedAt < Motion.enter) {
                            rise = 0;
                            rowIn.start();
                        }

                        SequentialAnimation {
                            id: rowIn
                            PauseAnimation { duration: Motion.delay(row.index) }
                            NumberAnimation { target: row; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                        }

                        readonly property bool hit: picked && (modelData.idx ?? []).length > 0
                        readonly property color faint: Theme.alpha(Theme.bg, 0.62)
                        readonly property color named: Theme.alpha(Theme.bg, 0.8)

                        function marked(text, idx) {
                            return row.hit ? PaletteState.styled(text, idx, row.faint, row.named, `<font color="${row.ink}">%1</font>`)
                                : PaletteState.styled(text, idx, row.dim, row.ink, `<font color="${Theme.accent}"><b>%1</b></font>`);
                        }

                        Label {
                            visible: !!row.modelData.section
                            x: 12
                            width: row.width - 24
                            height: row.secH
                            elide: Text.ElideRight
                            text: (row.modelData.section ?? "").toUpperCase()
                            color: Theme.fgMuted
                            font.pixelSize: Math.round(Mode.barFont * 0.8)
                            font.letterSpacing: 1
                        }

                        Rectangle {
                            id: line
                            readonly property real room: row.width - lead.x - 12 - (tail.width > 0 ? tail.width + 16 : 0) - (box.visible ? box.width + 10 : 0) - (leadText.visible ? leadText.width + 10 : 0)
                            y: row.modelData.section ? row.secH : 0
                            width: parent.width
                            height: row.rowH
                            color: "transparent"

                            Row {
                                id: lead
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10

                                Item {
                                    id: box
                                    visible: PaletteState.anyBox || PaletteState.anyIcon || PaletteState.anyThumb
                                    width: PaletteState.anyThumb ? 34 : PaletteState.anyIcon ? row.iconSize : Math.round(Mode.barFont * 0.7)
                                    height: PaletteState.anyThumb ? 20 : width
                                    anchors.verticalCenter: parent.verticalCenter

                                    Check {
                                        visible: !!row.modelData.box
                                        anchors.centerIn: parent
                                        checked: !!row.modelData.on
                                        inverted: row.picked
                                    }

                                    Image {
                                        visible: !!row.modelData.icon && !row.modelData.thumb
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: row.iconSize
                                        height: row.iconSize
                                        source: row.modelData.icon ?? ""
                                        sourceSize: Qt.size(width * 2, height * 2)
                                        asynchronous: true
                                        smooth: true
                                    }

                                    Recolored {
                                        visible: !!row.modelData.thumb
                                        wall: row.modelData.thumb ? row.modelData.path ?? "" : ""
                                        anchors.fill: parent
                                        source: row.modelData.thumb ? "file://" + row.modelData.thumb : ""
                                        sourceSize: Qt.size(68, 40)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        onStatusChanged: if (status === Image.Error && row.modelData.path)
                                            source = "file://" + row.modelData.path
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        enabled: !!row.modelData.flip
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: PaletteState.click(row.index, true)
                                    }
                                }

                                Label {
                                    id: leadText
                                    visible: !!row.modelData.lead
                                    width: Math.min(implicitWidth, Math.round(row.width * 0.4))
                                    elide: Text.ElideRight
                                    text: row.modelData.lead ?? ""
                                    color: row.modelData.late && !row.picked ? Theme.error : row.dim
                                }

                                FadeText {
                                    id: main
                                    text: row.marked(row.modelData.text ?? row.modelData.label, row.modelData.idx)
                                    textFormat: Text.StyledText
                                    color: row.hit ? row.faint : row.ink
                                    scroll: row.picked
                                    height: implicitHeight
                                    width: Math.max(0, Math.min(implicitWidth, line.room - (detail.visible ? Math.min(detail.implicitWidth, Math.round(line.room * 0.4)) + 10 : 0)))
                                }

                                FadeText {
                                    id: detail
                                    visible: !!row.modelData.detail || row.armed
                                    width: Math.max(0, Math.min(implicitWidth, line.room - main.width - 10))
                                    height: implicitHeight
                                    text: PaletteState.styled(row.armed ? "Enter again to " + (row.modelData.askLabel ?? "confirm") + ", Esc cancels" : row.modelData.detail ?? "", [], row.dim, row.ink, "")
                                    textFormat: Text.StyledText
                                    color: row.dim
                                }
                            }

                            Row {
                                id: tail
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10

                                Label {
                                    visible: !!row.modelData.via
                                    width: Math.min(implicitWidth, Math.round(row.width * 0.2))
                                    elide: Text.ElideRight
                                    text: "via " + (row.modelData.via ?? "")
                                    color: row.dim
                                    font.pixelSize: Math.round(Mode.barFont * 0.85)
                                }

                                Row {
                                    visible: row.modelData.kind === "theme"
                                    anchors.verticalCenter: parent.verticalCenter

                                    Repeater {
                                        model: row.modelData.kind === "theme" ? ["bg", "accent", "red", "green", "yellow", "blue", "magenta", "fg"] : []

                                        Rectangle {
                                            required property var modelData
                                            width: Math.round(Mode.barFont * 0.55)
                                            height: Math.round(Mode.barFont * 0.75)
                                            color: PaletteSources.of("theme").palettes[row.modelData.name]?.[modelData] ?? "transparent"
                                        }
                                    }
                                }

                                Label {
                                    visible: row.modelData.kind === "font" && !!row.modelData.name
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "0Oo il1 {}"
                                    font.family: row.modelData.kind === "font" ? row.modelData.name : Theme.themeMono
                                    color: row.dim
                                }

                                Rectangle {
                                    visible: row.modelData.meter !== undefined
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.round(Mode.barFont * 14)
                                    height: 6
                                    color: row.picked ? Mode.alpha(Theme.bg, 0.3) : Theme.bgAlt
                                    border.width: row.picked ? 0 : 1
                                    border.color: Theme.border

                                    Rectangle {
                                        width: Math.max(0, Math.min(1, row.modelData.meter ?? 0)) * parent.width
                                        height: parent.height
                                        color: row.picked ? Theme.bg : row.modelData.muted ? Theme.fgMuted : Theme.accent
                                    }
                                }

                                Label {
                                    visible: !!row.modelData.right
                                    width: row.modelData.meter !== undefined ? Math.max(implicitWidth, Math.round(Mode.barFont * 4)) : Math.min(implicitWidth, Math.round(row.width * 0.3))
                                    horizontalAlignment: Text.AlignRight
                                    elide: Text.ElideRight
                                    text: row.modelData.right ?? ""
                                    color: row.dim
                                }

                                Label {
                                    text: row.modelData.menu ? ">" : (PaletteState.stack.length > 1 ? "" : row.modelData.cat ?? "")
                                    color: row.dim
                                    font.pixelSize: Math.round(Mode.barFont * 0.85)
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPositionChanged: mouse => PaletteState.hover(row.index, mapToItem(null, mouse.x, mouse.y))
                                onClicked: PaletteState.click(row.index, false)
                            }
                        }
                    }
                }

                GridView {
                    id: grid
                    readonly property int rowH: root.rowH
                    visible: PaletteState.grid && PaletteState.items.length > 0
                    x: 12
                    width: parent.width - 24
                    cellWidth: Math.floor(width / root.cols)
                    cellHeight: Math.round(cellWidth * 10 / 16) + root.rowH + 6
                    height: visible ? Math.min(Math.ceil(PaletteState.items.length / root.cols), 3) * cellHeight + 12 : 0
                    topMargin: 10
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: PaletteState.grid ? PaletteState.rows : null
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
                    onModelChanged: currentIndex = PaletteState.sel

                    Connections {
                        target: PaletteState
                        function onSelChanged() {
                            grid.currentIndex = PaletteState.sel;
                        }
                        function onItemsChanged() {
                            grid.currentIndex = PaletteState.sel;
                        }
                    }

                    delegate: Item {
                        id: tile
                        required property string json
                        required property int index
                        readonly property var modelData: JSON.parse(tile.json)
                        readonly property bool picked: index === PaletteState.sel && PaletteState.head < 0
                        readonly property bool armed: PaletteState.armed !== "" && PaletteState.armed === modelData.key
                        property real rise: 1
                        width: GridView.view.cellWidth
                        height: GridView.view.cellHeight
                        opacity: rise
                        transform: Translate { y: (1 - tile.rise) * Motion.shift }

                        Component.onCompleted: if (Date.now() - PaletteState.movedAt < Motion.enter) {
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
                            x: 4
                            y: 2
                            width: parent.width - 8
                            height: Math.round(width * 10 / 16)
                            color: tile.modelData.action ? "transparent" : Theme.bgAlt
                            border.width: tile.picked ? 2 : 1
                            border.color: tile.armed ? Theme.error : tile.picked ? Theme.accent : Theme.border

                            Text {
                                visible: !tile.modelData.thumb && tile.modelData.kind !== "wall"
                                anchors.fill: parent
                                anchors.margins: 10
                                text: tile.armed ? "Enter again to " + (tile.modelData.askLabel ?? tile.modelData.label) + ", Esc cancels" : (tile.modelData.label ?? "") + (tile.modelData.menu ? " >" : "")
                                horizontalAlignment: tile.modelData.action ? Text.AlignHCenter : Text.AlignLeft
                                verticalAlignment: tile.modelData.action ? Text.AlignVCenter : Text.AlignTop
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                elide: Text.ElideRight
                                maximumLineCount: Math.max(1, Math.floor(height / (font.pixelSize * 1.35)))
                                lineHeight: 1.1
                                color: tile.armed ? Theme.error : tile.picked || tile.modelData.action ? Theme.fg : Theme.fgDim
                                font.family: Theme.themeMono
                                font.pixelSize: Mode.barFont
                                renderType: Text.NativeRendering
                            }

                            Recolored {
                                visible: tile.modelData.kind === "wall" || !!tile.modelData.thumb
                                wall: tile.modelData.path ?? ""
                                anchors.fill: parent
                                anchors.margins: 1
                                source: tile.modelData.thumb ? "file://" + tile.modelData.thumb : ""
                                sourceSize: Qt.size(frame.width * 2, frame.height * 2)
                                fillMode: tile.modelData.kind === "wall" ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                asynchronous: true
                                onStatusChanged: if (status === Image.Error && tile.modelData.path)
                                    source = "file://" + tile.modelData.path
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.width: frame.border.width
                                border.color: frame.border.color
                            }
                        }

                        Label {
                            x: 4
                            anchors.top: frame.bottom
                            width: frame.width
                            height: tile.GridView.view.rowH
                            text: tile.modelData.kind === "wall" ? tile.modelData.name ?? "" : tile.modelData.thumb ? tile.modelData.label.replace(/^image /, "") + "  " + (tile.modelData.right ?? "").replace(" - ", ", ") : ""
                            color: tile.picked ? Theme.fg : Theme.fgMuted
                            elide: Text.ElideMiddle
                            font.pixelSize: Math.round(Mode.barFont * 0.85)
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => PaletteState.hover(tile.index, mapToItem(null, mouse.x, mouse.y))
                            onClicked: PaletteState.click(tile.index, false)
                        }
                    }
                }

                Rectangle {
                    visible: visual.status === Loader.Ready && !PaletteState.drawn
                    width: parent.width
                    height: 1
                    color: Theme.border
                }

                Item {
                    visible: visual.status === Loader.Ready
                    width: parent.width
                    height: visible ? visual.item.implicitHeight + 32 : 0

                    Loader {
                        id: visual
                        x: 16
                        y: 16
                        width: parent.width - 32
                        source: PaletteState.visual ? PaletteState.visual + ".qml" : ""
                    }
                }

                Item {
                    visible: PaletteState.items.length === 0 && PaletteState.emptyText !== ""
                    width: parent.width
                    height: visible ? root.rowH + 8 : 0

                    Label {
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: PaletteState.emptyText
                        color: Theme.fgMuted
                    }
                }

                Rectangle {
                    visible: PaletteState.hasHints
                    width: parent.width
                    height: 1
                    color: Theme.border
                }

                Item {
                    visible: PaletteState.hasHints
                    width: parent.width
                    height: Math.max(root.rowH + 4, hints.implicitHeight + 12)

                    Flow {
                        id: hints
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        spacing: 18

                        Repeater {
                            model: PaletteState.hintParts

                            Hint {
                                required property var modelData
                                key: modelData.key
                                label: modelData.label
                                size: Math.round(Mode.barFont * 0.85)
                            }
                        }
                    }
                }
            }
        }
    }
}
