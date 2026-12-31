import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "root:/singletons"
import "root:/components"

PanelWindow {
    id: root

    readonly property int pad: 12
    readonly property int tile: Math.floor((card.width - Mode.inset * 2 - root.pad * 2 - 12 * (cols - 1)) / cols)
    readonly property int cols: 4
    readonly property int maxTiles: 8
    readonly property int maxRows: 6

    TransferState {
        id: st
        live: demo ? demo.mode : LocalSend.stripMode
        onModeChanged: if (mode !== "") keys.forceActiveFocus()
        onCrossing: root.cross()
    }

    property int edge: 0

    function pickOrigin() {
        edge = (edge + 1 + Math.floor(Math.random() * 3)) % 4;
        const along = 0.15 + Math.random() * 0.7;
        return edge === 0 ? Qt.vector2d(along, 1.12)
            : edge === 1 ? Qt.vector2d(1.08, along)
            : edge === 2 ? Qt.vector2d(along, -0.12)
            : Qt.vector2d(-0.08, along);
    }

    function cross() {
        sweep.stop();
        stage.wave = 1;
        stage.grabToImage(r => {
            shot.grab = r;
            shot.source = r.url;
            shot.was = Qt.vector2d(stage.width, stage.height);
            stage.origin = root.pickOrigin();
            sweep.restart();
            st.commit();
        });
    }

    NumberAnimation {
        id: sweep
        target: stage
        property: "wave"
        from: 0
        to: 1
        duration: 700
        easing.type: Easing.Linear
    }

    Image {
        id: shot
        property var grab: null
        property vector2d was
        visible: false
    }

    property var demoSteps: []

    function demo() {
        const files = [
            { id: "a", name: "lisbon.jpg", type: "text/plain", size: 18e6 },
            { id: "b", name: "boarding.pdf", type: "application/pdf", size: 2e6 },
            { id: "c", name: "flight.mp4", type: "video/mp4", size: 28e6 }
        ];
        const total = 48e6;
        const steps = [{ mode: "ask", t: { id: "demo", alias: "Pixel 8", files: files, total: total }, ms: 2200 }];
        for (let i = 0; i <= 20; i++) {
            const sent = total * i / 20;
            const got = files.filter((f, j) => sent >= total * (j + 1) / 3).map(f => Object.assign({}, f, { path: "/tmp/" + f.name }));
            steps.push({ mode: "receiving", from: "Pixel 8", offered: files, t: { id: "demo", dir: "in", sent: sent, total: total, name: files[Math.min(2, got.length)].name, files: got }, ms: i === 0 ? 900 : 110 });
        }
        steps.push({ mode: "outcome", t: { id: "demo", dir: "in", state: "done", peer: "Pixel 8", total: total, files: files.map(f => Object.assign({}, f, { path: "/tmp/" + f.name })) }, ms: 3000 });
        steps.push({ mode: "waiting", t: { id: "demo2", dir: "out", peer: "Pixel 8", name: "notes.md", count: 1, sent: 0, total: 4200 }, ms: 2000 });
        for (let i = 0; i <= 10; i++)
            steps.push({ mode: "sending", t: { id: "demo2", dir: "out", peer: "Pixel 8", name: "notes.md", count: 1, sent: 4200 * i / 10, total: 4200 }, ms: i === 0 ? 900 : 120 });
        steps.push({ mode: "outcome", t: { id: "demo2", dir: "out", state: "done", peer: "Pixel 8", name: "notes.md", count: 1, total: 4200 }, ms: 3000 });
        demoSteps = steps;
        demoNext();
    }

    function demoNext() {
        if (demoSteps.length === 0) {
            st.demo = null;
            return;
        }
        const s = demoSteps[0];
        demoSteps = demoSteps.slice(1);
        st.demo = s;
        demoTimer.interval = s.ms;
        demoTimer.restart();
    }

    Timer {
        id: demoTimer
        onTriggered: root.demoNext()
    }

    IpcHandler {
        target: "portalfx"
        function demo(): void { root.demo(); }
    }

    visible: st.d > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    anchors.bottom: true
    anchors.right: true
    margins.right: 4
    margins.bottom: 4
    implicitWidth: card.width
    implicitHeight: Math.max(1, Math.ceil(Math.max(room, card.height)))
    mask: Region {
        item: card
    }

    property real room: card.target

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-transfer"
    WlrLayershell.keyboardFocus: st.d > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property Region glass: Region {
        item: card
        radius: Mode.round
        Component.onCompleted: if (Wm.canvas)
            root.BackgroundEffect.blurRegion = this
    }

    function press(key) {
        if (st.demo) {
            if (key === "Esc") {
                demoTimer.stop();
                demoSteps = [];
                st.demo = null;
            }
            return true;
        }
        const a = st.acts.find(x => x.key === key);
        if (!a)
            return false;
        st.act(a.k);
        if (a.done)
            st.flash(a.k);
        return true;
    }

    Frame {
        id: card

        readonly property real target: col.implicitHeight + 12
        property real h: target

        onTargetChanged: if (target > root.room) root.room = target

        anchors.bottom: parent.bottom
        width: 520
        height: h
        border.color: st.ok ? Theme.edge : Theme.warning
        layer.enabled: st.d < 1
        layer.effect: Dither {
            progress: st.d
            origin: Qt.vector2d(0.85, 1)
            cell: 3
            soft: 2
        }

        Behavior on h {
            NumberAnimation {
                duration: Motion.morph
                easing.type: Motion.curve
                onRunningChanged: if (!running) root.room = card.target
            }
        }

        HoverHandler {
            onHoveredChanged: LocalSend.stripHovered = hovered
        }

        Item {
            id: keys
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                const k = event.key === Qt.Key_Return || event.key === Qt.Key_Enter ? "Enter"
                    : event.key === Qt.Key_Escape ? "Esc"
                    : event.text.toUpperCase();
                if (root.press(k))
                    event.accepted = true;
            }
        }

        Item {
            id: stage

            property real wave: 1
            property vector2d origin: Qt.vector2d(0.5, 1.12)

            anchors.fill: parent
            layer.enabled: wave < 1
            layer.effect: Wave {
                progress: stage.wave
                old: shot
                was: shot.was
                origin: stage.origin
            }

            Column {
                id: col

                x: Mode.inset
                width: card.width - Mode.inset * 2
                topPadding: 12
                spacing: 10

                Item {
                    x: root.pad
                    width: parent.width - root.pad * 2
                    height: heading.height

                    Text {
                        id: total
                        readonly property bool shown: !st.isText && (st.mode === "ask" || (st.mode === "outcome" && st.ok))
                        anchors.right: parent.right
                        anchors.baseline: heading.baseline
                        text: shown ? LocalSend.fmtSize(st.t?.total ?? 0) : ""
                        color: Theme.number
                        font.family: Theme.themeMono
                        font.pixelSize: Theme.themeSize
                        renderType: Text.NativeRendering
                    }

                    Text {
                        id: heading
                        width: parent.width - (total.text ? total.implicitWidth + 16 : 0)
                        text: st.title
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: st.ok ? Theme.fg : Theme.warning
                        font.family: Theme.themeMono
                        font.pixelSize: Theme.themeSize
                        renderType: Text.NativeRendering
                    }

                }

                Inset {
                    width: parent.width
                    height: inside.implicitHeight > 0 ? inside.implicitHeight + root.pad * 2 : 0
                    opacity: height > 0 ? 1 : 0

                    Column {
                        id: inside
                        x: root.pad
                        y: root.pad
                        width: parent.width - root.pad * 2
                        spacing: 10

                        Row {
                            id: hero

                            readonly property bool moving: st.mode === "receiving" || st.mode === "sending"
                            readonly property string num: moving ? st.pct : ""
                            readonly property string unit: `${LocalSend.fmtSize(st.t?.sent ?? 0)} of ${LocalSend.fmtSize(st.t?.total ?? 0)}`

                            visible: num !== ""
                            spacing: 10

                            Text {
                                id: big
                                text: hero.num
                                color: st.ok ? Theme.number : Theme.warning
                                font.family: Theme.themeMono
                                font.pixelSize: Math.round(Theme.themeSize * 1.8)
                                renderType: Text.NativeRendering
                            }

                            Text {
                                anchors.baseline: big.baseline
                                text: hero.unit
                                color: Theme.fgMuted
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize - 1
                                renderType: Text.NativeRendering
                            }
                        }

                        Item {
                            width: parent.width
                            height: 10
                            visible: st.mode !== "outcome"

                            Led {
                                id: fill

                                readonly property bool idle: st.mode === "ask" || st.mode === "waiting"
                                property real pulse: 1

                                width: parent.width
                                rows: 2
                                outline: false
                                interactive: false
                                front: idle ? -1 : st.progress
                                heat: idle ? 0 : 0.8
                                segments: [{ start: 0, end: idle ? 1 : Math.max(0, Math.min(1, st.progress)), color: Theme.accent, density: 0.6, gain: idle ? 0.35 * pulse : 1 }]

                                SequentialAnimation on pulse {
                                    running: fill.idle && fill.visible
                                    loops: Animation.Infinite
                                    onRunningChanged: if (!running) fill.pulse = 1
                                    NumberAnimation { to: 0.43; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: st.isText
                            text: st.files[0]?.preview ?? ""
                            wrapMode: Text.Wrap
                            maximumLineCount: 6
                            elide: Text.ElideRight
                            color: Theme.fg
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSize
                            renderType: Text.NativeRendering
                        }

                        Flow {
                            id: tiles

                            readonly property int shown: st.files.length > root.maxTiles ? root.maxTiles - 1 : st.files.length

                            width: parent.width
                            visible: st.photos
                            spacing: 12

                            Repeater {
                                model: tiles.visible ? st.files.slice(0, tiles.shown) : []

                                Rectangle {
                                    id: cellBox

                                    required property var modelData
                                    required property int index
                                    readonly property bool image: (modelData.type ?? "").startsWith("image/")
                                    property real arrive: modelData.saved ? 1 : 0
                                    property real glow: 1
                                    property real rise: 0

                                    width: root.tile
                                    height: root.tile
                                    radius: Mode.roundRow
                                    color: cellArea.containsMouse ? Theme.alpha(Theme.accent, 0.22) : Theme.bgAlt
                                    opacity: rise

                                    Component.onCompleted: riseIn.start()

                                    SequentialAnimation {
                                        id: riseIn
                                        PauseAnimation { duration: 80 }
                                        NumberAnimation { target: cellBox; property: "rise"; to: 1; duration: Motion.enter; easing.type: Motion.curve }
                                    }

                                    Behavior on arrive {
                                        NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                                    }

                                    SequentialAnimation on glow {
                                        running: cellBox.modelData.current ?? false
                                        loops: Animation.Infinite
                                        onRunningChanged: if (!running) cellBox.glow = 1
                                        NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !cellBox.image || !cellBox.modelData.saved
                                        text: (cellBox.modelData.name.split(".").length > 1 ? cellBox.modelData.name.split(".").pop().toLowerCase() : "file").slice(0, 5)
                                        color: !cellBox.modelData.saved ? Theme.border : /^(image|video|audio)\//.test(cellBox.modelData.type ?? "") ? Theme.named : Theme.kind
                                        font.family: Theme.themeMono
                                        font.pixelSize: Math.round(Theme.themeSize * 1.3)
                                        renderType: Text.NativeRendering
                                    }

                                    Rounded {
                                        anchors.fill: parent

                                        Image {
                                            anchors.fill: parent
                                            visible: cellBox.image && !!cellBox.modelData.saved
                                            source: visible ? Shelf.uri(cellBox.modelData.path) : ""
                                            sourceSize.width: 192
                                            sourceSize.height: 192
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            layer.enabled: cellBox.arrive < 1
                                            layer.effect: Dither {
                                                progress: cellBox.arrive
                                                origin: Qt.vector2d(0.5, 0.5)
                                                cell: 3
                                                soft: 1
                                            }
                                        }

                                        Rectangle {
                                            visible: cellBox.modelData.current ?? false
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 2
                                            color: Theme.alpha(Theme.accent, cellBox.glow)
                                        }
                                    }

                                    MouseArea {
                                        id: cellArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: cellBox.modelData.saved && st.mode === "outcome" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (cellBox.modelData.saved && st.mode === "outcome") LocalSend.openFile(cellBox.modelData.path)
                                    }
                                }
                            }

                            Rectangle {
                                visible: tiles.shown < st.files.length
                                width: root.tile
                                height: root.tile
                                radius: Mode.roundRow
                                color: Theme.bgAlt

                                Text {
                                    anchors.centerIn: parent
                                    text: `+${st.files.length - tiles.shown}`
                                    color: Theme.fgMuted
                                    font.family: Theme.themeMono
                                    font.pixelSize: Math.round(Theme.themeSize * 1.3)
                                    renderType: Text.NativeRendering
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            visible: !st.isText && !st.photos && st.files.length > 0

                            Repeater {
                                model: tiles.visible ? [] : st.files.slice(0, root.maxRows)

                                Rectangle {
                                    id: file

                                    required property var modelData
                                    readonly property bool image: (modelData.type ?? "").startsWith("image/")
                                    readonly property bool ready: !!modelData.saved && st.mode === "outcome"

                                    x: -6
                                    width: parent.width + 12
                                    height: Math.round(Theme.themeSize * 2)
                                    radius: Mode.roundRow
                                    color: fileArea.containsMouse && file.ready ? Theme.bgAlt : "transparent"

                                    Text {
                                        id: ext
                                        x: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.round(Theme.themeSize * 2.8)
                                        text: st.extOf(file.modelData.name)
                                        color: file.modelData.saved || st.mode === "ask" ? Theme.kind : Theme.border
                                        font.family: Theme.themeMono
                                        font.pixelSize: Theme.themeSizeSmall
                                        renderType: Text.NativeRendering
                                    }

                                    Text {
                                        anchors.left: ext.right
                                        anchors.right: weight.left
                                        anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: file.modelData.name.replace(/(.)\.[^.]{1,5}$/, "$1")
                                        elide: Text.ElideMiddle
                                        color: file.modelData.current ? Theme.accent : file.modelData.saved || st.mode === "ask" ? Theme.fg : Theme.fgMuted
                                        font.family: Theme.themeMono
                                        font.pixelSize: Theme.themeSize
                                        renderType: Text.NativeRendering
                                    }

                                    Text {
                                        id: weight
                                        anchors.right: parent.right
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: LocalSend.fmtSize(file.modelData.size ?? 0)
                                        color: file.modelData.saved || st.mode === "ask" ? Theme.number : Theme.fgMuted
                                        font.family: Theme.themeMono
                                        font.pixelSize: Theme.themeSizeSmall
                                        renderType: Text.NativeRendering
                                    }

                                    MouseArea {
                                        id: fileArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: file.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (file.ready) LocalSend.openFile(file.modelData.path)
                                    }
                                }
                            }

                            Text {
                                visible: st.files.length > root.maxRows
                                height: Math.round(Theme.themeSize * 2)
                                verticalAlignment: Text.AlignVCenter
                                text: `${st.files.length - root.maxRows} more`
                                color: Theme.fgMuted
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSizeSmall
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }

                Grid {
                    id: actions

                    readonly property bool many: st.acts.length > 3

                    width: parent.width
                    columns: many ? 3 : st.acts.length
                    columnSpacing: 6
                    rowSpacing: 4

                    Repeater {
                        model: st.acts

                        TextButton {
                            required property var modelData
                            label: st.flashed === modelData.k ? modelData.done : modelData.label
                            primary: modelData.primary ?? false
                            spread: actions.many
                            width: actions.many ? Math.floor((actions.width - 12) / 3) : implicitWidth
                            key: modelData.key
                            onClicked: root.press(modelData.key)
                        }
                    }
                }
            }
        }
    }
}
