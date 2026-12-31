import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/components"
import "root:/singletons"

PanelWindow {
    id: root

    readonly property int rowH: Mode.barFont + 14
    readonly property int side: 16
    readonly property int secH: Mode.barFont + 8
    readonly property int maxRows: 14
    readonly property int cols: 4
    property bool fresh: false
    property bool yielded: false
    readonly property bool covered: Auth.pending || Screencast.pending || Shot.active || Mode.cheatsheet || Mode.overview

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
    WlrLayershell.keyboardFocus: PaletteState.open && !root.yielded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property Region glass: Region {
        item: card
        radius: Mode.round
    }
    readonly property bool frosted: PaletteState.open

    onFrostedChanged: if (Wm.canvas)
        root.BackgroundEffect.blurRegion = root.frosted ? root.glass : null

    onCoveredChanged: regrab()

    function regrab() {
        if (!PaletteState.open || root.covered || input.Window.active)
            return;
        root.yielded = true;
        retake.restart();
    }

    Timer {
        id: retake
        interval: 40
        onTriggered: root.yielded = false
    }

    Connections {
        target: Wm.api
        function onRawEvent(event) {
            if (event.name === "closelayer" && !/^quickshell-bare-(toasts|pop|hud)$/.test(event.data))
                root.regrab();
        }
    }

    Connections {
        target: PaletteState
        function onOpenChanged() {
            if (PaletteState.open)
                input.forceActiveFocus();
        }
        function onMovedAtChanged() {
            root.fresh = true;
            freshEnd.restart();
        }
    }

    Timer {
        id: freshEnd
        interval: Motion.enter
        onTriggered: root.fresh = false
    }

    TextMetrics {
        id: cell
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        text: "0"
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle {
        anchors.fill: parent
        visible: !Mode.solid
        color: Theme.alpha(Theme.bgDim, 0.4)
        opacity: PaletteState.backdrop ? 0 : reveal.t

        Behavior on opacity {
            enabled: reveal.settled
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: PaletteState.open
        onClicked: PaletteState.close()
    }

    Reveal {
        id: reveal
        shown: PaletteState.open
        x: Math.round((parent.width - width) / 2)
        y: Math.round(parent.height * 0.16)
        width: card.width
        height: card.height

        Frame {
            id: card
            dimmed: !PaletteState.backdrop
            width: Math.min(PaletteState.cardWidth, root.width - 48)
            height: body.implicitHeight + (inner.visible ? Mode.inset : 0)
            clip: true

            Behavior on height {
                enabled: reveal.settled
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
            Behavior on width {
                enabled: reveal.settled
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }

            MouseArea {
                anchors.fill: parent
            }

            Inset {
                id: inner
                visible: body.implicitHeight > bar.height
                x: Mode.inset
                y: bar.height
                width: parent.width - Mode.inset * 2
                height: parent.height - y - Mode.inset
            }

            Column {
                id: body
                x: Mode.inset
                width: parent.width - Mode.inset * 2

                Item {
                    id: bar
                    width: parent.width
                    height: root.rowH + 14

                    Row {
                        id: prompt
                        x: root.side - 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Icon {
                            readonly property bool deep: PaletteState.stack.length > 1
                            anchors.verticalCenter: parent.verticalCenter
                            size: Math.round(Mode.barFont * 1.2)
                            text: deep ? "chevron-left" : "search"
                            color: backArea.containsMouse ? Theme.fg : Theme.fgMuted

                            MouseArea {
                                id: backArea
                                anchors.fill: parent
                                anchors.margins: -6
                                enabled: parent.deep
                                hoverEnabled: enabled
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PaletteState.back()
                            }
                        }

                        FadeText {
                            visible: PaletteState.stack.length > 1
                            width: Math.min(implicitWidth, Math.round(card.width * 0.6))
                            height: implicitHeight
                            anchors.verticalCenter: parent.verticalCenter
                            keepEnd: true
                            text: PaletteState.styled(PaletteState.stack.slice(1).map(l => l.title).join(" / "), [], Theme.accent, Theme.fg, "")
                            textFormat: Text.StyledText
                            color: Theme.accent
                        }

                        Rectangle {
                            visible: !!PaletteState.scopeInfo
                            anchors.verticalCenter: parent.verticalCenter
                            width: chipText.implicitWidth + 12
                            height: root.rowH - 6
                            radius: Mode.roundRow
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
                        anchors.leftMargin: 12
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
                            text: PaletteState.placeholder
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
                                PaletteState.tab(1);
                            else if (k === Qt.Key_Backtab)
                                PaletteState.tab(-1);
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
                            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                                if (!event.isAutoRepeat)
                                    PaletteState.activate(!!ctrl, !!shift);
                            }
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
                        anchors.rightMargin: root.side
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !PaletteState.password && !PaletteState.drawn
                        text: PaletteState.items.length ? (Math.min(PaletteState.sel + 1, PaletteState.items.length) + "/" + PaletteState.items.length) : "0"
                        color: Theme.fgMuted
                    }
                }

                Item {
                    visible: PaletteState.visualTop && visualTop.status === Loader.Ready
                    width: parent.width
                    height: visible ? visualTop.item.implicitHeight + 24 : 0

                    Loader {
                        id: visualTop
                        x: 16
                        y: 16
                        width: parent.width - 32
                        source: PaletteState.visual && PaletteState.visualTop ? PaletteState.visual + ".qml" : ""
                    }
                }

                PaletteHeader {
                    visible: PaletteState.header.length > 0
                    width: parent.width
                    rowH: root.rowH
                    onActed: input.forceActiveFocus()
                }

                Item {
                    visible: !PaletteState.grid && !PaletteState.drawn && PaletteState.items.length > 0
                    width: parent.width
                    height: visible ? list.height + 12 : 0

                    ListView {
                        id: list
                        readonly property int rowH: root.rowH
                        readonly property int secH: root.secH
                        readonly property int iconSize: Math.round(Mode.barFont * 1.3)
                        y: 6
                        width: parent.width
                        height: Math.min(PaletteState.items.length, root.maxRows) * root.rowH + PaletteState.items.slice(0, root.maxRows).filter(i => i.section).length * root.secH
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: true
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
                            x: 6
                            width: list.width - 12
                            height: list.rowH
                            radius: Mode.roundRow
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

                            function arrive() {
                                rowIn.stop();
                                rise = 1;
                                if (Date.now() - PaletteState.movedAt >= Motion.enter)
                                    return;
                                rise = 0;
                                rowIn.start();
                            }

                            Component.onCompleted: arrive()
                            ListView.onReused: arrive()

                            SequentialAnimation {
                                id: rowIn
                                NumberAnimation { target: row; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                            }

                            readonly property bool hit: picked && (modelData.idx ?? []).length > 0
                            readonly property color faint: Theme.alpha(Theme.bg, 0.62)
                            readonly property color named: Theme.alpha(Theme.bg, 0.8)

                            function tone(slot) {
                                const role = row.modelData.tint?.[slot];
                                return role && !row.picked ? Theme[role] : row.dim;
                            }

                            function marked(text, idx) {
                                return row.hit ? PaletteState.styled(text, idx, row.faint, row.named, `<font color="${row.ink}">%1</font>`)
                                    : PaletteState.styled(text, idx, row.dim, row.ink, `<font color="${Theme.accent}"><b>%1</b></font>`);
                            }

                            Label {
                                visible: !!row.modelData.section
                                x: root.side
                                width: row.width - root.side * 2
                                height: row.secH
                                elide: Text.ElideRight
                                text: (row.modelData.section ?? "").toUpperCase()
                                color: Theme.kind
                                font.pixelSize: Math.round(Mode.barFont * 0.8)
                                font.letterSpacing: 1
                            }

                            Rectangle {
                                id: line
                                readonly property real room: row.width - lead.x - root.side - (tail.width > 0 ? tail.width + 16 : 0) - (box.visible ? box.width + 10 : 0) - (leadText.visible ? leadText.width + 10 : 0) - (mid.visible ? mid.width + 10 : 0)
                                y: row.modelData.section ? row.secH : 0
                                width: parent.width
                                height: row.rowH
                                color: "transparent"

                                Row {
                                    id: lead
                                    x: root.side
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10

                                    Item {
                                        id: box
                                        visible: PaletteState.anyBox || PaletteState.anyIcon || PaletteState.anyThumb
                                        width: PaletteState.anyThumb ? 34 : row.iconSize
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
                                            anchors.centerIn: parent
                                            width: row.iconSize
                                            height: row.iconSize
                                            source: row.modelData.icon ?? ""
                                            sourceSize: Qt.size(width * 2, height * 2)
                                            asynchronous: true
                                            smooth: true
                                        }

                                        Loader {
                                            active: !!row.modelData.thumb
                                            visible: active
                                            anchors.fill: parent

                                            sourceComponent: Rounded {
                                            radius: 4

                                            Recolored {
                                                wall: row.modelData.thumb ? row.modelData.path ?? "" : ""
                                                anchors.fill: parent
                                                source: PaletteSources.url(row.modelData.thumb ?? "")
                                                sourceSize: Qt.size(68, 40)
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                onStatusChanged: if (status === Image.Error && row.modelData.path)
                                                    source = PaletteSources.url(row.modelData.path)
                                            }
                                            }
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
                                        color: row.modelData.late && !row.picked ? Theme.error : row.tone("lead")
                                    }

                                    FadeText {
                                        id: main
                                        text: row.marked(row.modelData.text ?? row.modelData.label, row.modelData.idx)
                                        textFormat: Text.StyledText
                                        color: row.hit ? row.faint : row.ink
                                        scroll: row.picked
                                        height: implicitHeight
                                        width: Math.max(0, Math.min(row.modelData.column ? Math.ceil(row.modelData.column * cell.advanceWidth) : implicitWidth, line.room - (detail.visible ? Math.min(detail.implicitWidth, Math.round(line.room * 0.4)) + 10 : 0)))
                                    }

                                    Row {
                                        id: mid
                                        visible: (row.modelData.cells ?? []).length > 0
                                        leftPadding: 14
                                        rightPadding: 14
                                        spacing: 24

                                        Repeater {
                                            model: row.modelData.cells ?? []

                                            Label {
                                                required property var modelData
                                                width: Math.min(Math.ceil(modelData.chars * cell.advanceWidth), Math.round(row.width * 0.3))
                                                elide: Text.ElideRight
                                                horizontalAlignment: modelData.count ? Text.AlignRight : Text.AlignLeft
                                                text: modelData.text
                                                color: row.picked ? row.dim : Theme[modelData.tint]
                                            }
                                        }
                                    }

                                    FadeText {
                                        id: detail
                                        visible: !!row.modelData.detail || row.armed
                                        width: Math.max(0, Math.min(implicitWidth, line.room - main.width - 10))
                                        height: implicitHeight
                                        text: PaletteState.styled(row.armed ? "enter again to " + (row.modelData.askLabel ?? "confirm") : row.modelData.detail ?? "", [], row.tone("detail"), row.picked ? row.ink : Theme.named, "")
                                        textFormat: Text.StyledText
                                        color: row.tone("detail")
                                    }
                                }

                                Row {
                                    id: tail
                                    anchors.right: parent.right
                                    anchors.rightMargin: root.side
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

                                    Loader {
                                        active: row.modelData.meter !== undefined
                                        visible: active
                                        anchors.verticalCenter: parent.verticalCenter

                                        sourceComponent: Led {
                                            width: Math.round(Mode.barFont * 14)
                                            cell: 4
                                            rows: 2
                                            outline: false
                                            interactive: false
                                            track: row.picked ? Theme.alpha(Theme.bg, 0.3) : Theme.alpha(Theme.fg, 0.09)
                                            segments: [{ start: 0, end: Math.max(0, Math.min(1, row.modelData.meter ?? 0)), color: row.picked ? Theme.bg : row.modelData.muted ? Theme.fgMuted : Theme.accent, density: 0.6, gain: 1 }]
                                        }
                                    }

                                    Label {
                                        visible: !!row.modelData.right
                                        width: row.modelData.meter !== undefined ? Math.max(implicitWidth, Math.round(Mode.barFont * 4)) : Math.min(implicitWidth, Math.round(row.width * 0.3))
                                        horizontalAlignment: Text.AlignRight
                                        elide: Text.ElideRight
                                        text: row.modelData.right ?? ""
                                        color: row.tone("right")
                                    }

                                    Label {
                                        visible: text !== ""
                                        text: row.modelData.menu || PaletteState.stack.length > 1 ? "" : row.modelData.cat ?? ""
                                        color: row.picked ? row.dim : Theme.kind
                                        font.pixelSize: Math.round(Mode.barFont * 0.85)
                                    }

                                    Icon {
                                        visible: !!row.modelData.menu
                                        anchors.verticalCenter: parent.verticalCenter
                                        size: Math.round(Mode.barFont * 1.1)
                                        text: "chevron-right"
                                        color: row.dim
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

                        Component.onCompleted: if (Date.now() - PaletteState.movedAt < Motion.enter) {
                            rise = 0;
                            tileIn.start();
                        }

                        SequentialAnimation {
                            id: tileIn
                            NumberAnimation { target: tile; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                        }

                        Rounded {
                            id: shape
                            x: 4
                            y: 2
                            width: parent.width - 8
                            height: Math.round(width * 10 / 16)

                            Rectangle {
                                id: frame
                                readonly property bool picture: tile.modelData.kind === "wall" || !!tile.modelData.thumb
                                width: parent.width
                                height: parent.height
                                color: !picture && tile.armed ? Theme.error : !picture && tile.picked ? Theme.accent : tile.modelData.action ? "transparent" : Theme.bgAlt

                                Text {
                                    visible: !tile.modelData.thumb && tile.modelData.kind !== "wall"
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    text: tile.armed ? "enter again to " + (tile.modelData.askLabel ?? tile.modelData.label) : tile.modelData.label ?? ""
                                    horizontalAlignment: tile.modelData.action ? Text.AlignHCenter : Text.AlignLeft
                                    verticalAlignment: tile.modelData.action ? Text.AlignVCenter : Text.AlignTop
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    elide: Text.ElideRight
                                    maximumLineCount: Math.max(1, Math.floor(height / (font.pixelSize * 1.35)))
                                    lineHeight: 1.1
                                    color: tile.picked || tile.armed ? Theme.bg : tile.modelData.action ? Theme.fg : Theme.fgDim
                                    font.family: Theme.themeMono
                                    font.pixelSize: Mode.barFont
                                    renderType: Text.NativeRendering
                                }

                                Icon {
                                    visible: !!tile.modelData.menu && !tile.armed
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    size: Math.round(Mode.barFont * 1.1)
                                    text: "chevron-right"
                                    color: tile.picked ? Theme.bg : Theme.fgMuted
                                }

                                Recolored {
                                    visible: tile.modelData.kind === "wall" || !!tile.modelData.thumb
                                    wall: tile.modelData.path ?? ""
                                    anchors.fill: parent
                                    source: PaletteSources.url(tile.modelData.thumb ?? "")
                                    sourceSize: Qt.size(frame.width * 2, frame.height * 2)
                                    fillMode: tile.modelData.kind === "wall" ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    asynchronous: true
                                    onStatusChanged: if (status === Image.Error && tile.modelData.path)
                                        source = PaletteSources.url(tile.modelData.path)
                                }
                            }
                        }

                        Rectangle {
                            x: 4
                            anchors.top: shape.bottom
                            anchors.topMargin: 2
                            width: shape.width
                            height: tile.GridView.view.rowH - 4
                            radius: Mode.roundRow
                            color: frame.picture && tile.armed ? Theme.error : frame.picture && tile.picked ? Theme.accent : "transparent"

                            Label {
                                x: 6
                                width: parent.width - 12
                                height: parent.height
                                text: tile.modelData.kind === "wall" ? tile.modelData.name ?? "" : tile.modelData.thumb ? tile.modelData.label.replace(/^image /, "") + "  " + (tile.modelData.right ?? "").replace(" - ", ", ") : ""
                                color: tile.picked || tile.armed ? Theme.bg : Theme.fgMuted
                                elide: Text.ElideMiddle
                                font.pixelSize: Math.round(Mode.barFont * 0.85)
                            }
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

                Item {
                    visible: visual.status === Loader.Ready
                    width: parent.width
                    height: visible ? visual.item.implicitHeight + 32 : 0

                    Loader {
                        id: visual
                        x: 16
                        y: 16
                        width: parent.width - 32
                        source: PaletteState.visual && !PaletteState.visualTop ? PaletteState.visual + ".qml" : ""
                    }
                }

                Item {
                    visible: PaletteState.items.length === 0 && PaletteState.emptyText !== ""
                    width: parent.width
                    height: visible ? root.rowH + 8 : 0

                    Label {
                        x: root.side
                        width: parent.width - root.side * 2
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: PaletteState.emptyText
                        color: Theme.fgMuted
                    }
                }
            }
        }
    }
}
