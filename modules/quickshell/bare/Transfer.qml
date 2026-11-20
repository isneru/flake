import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    readonly property int pad: 12
    readonly property int tile: 96
    readonly property int cols: 4
    readonly property int maxTiles: 8
    property string hoverName: ""

    TransferState {
        id: st
        live: LocalSend.stripMode
        onModeChanged: if (mode !== "") keys.forceActiveFocus()
    }

    visible: st.d > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    anchors.bottom: true
    anchors.right: true
    margins.right: 4
    margins.bottom: 4
    implicitWidth: card.width
    implicitHeight: Math.max(1, Math.ceil(card.height))

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-transfer"
    WlrLayershell.keyboardFocus: st.d > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    function press(key) {
        const a = st.acts.find(x => x.key === key);
        if (!a)
            return false;
        st.act(a.k);
        if (a.done)
            st.flash(a.k);
        return true;
    }

    Rectangle {
        id: card

        property real h: col.implicitHeight + root.pad * 2

        width: 460
        height: h
        color: Mode.alpha(Theme.bgDim, 0.94)
        border.width: 1
        border.color: st.ok ? Theme.border : Theme.warning
        layer.enabled: st.d < 1
        layer.effect: Dither {
            progress: st.d
            origin: Qt.vector2d(0.85, 1)
            cell: 3
            soft: 2
        }

        Behavior on h {
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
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

        Column {
            id: col

            x: root.pad
            y: root.pad
            width: card.width - root.pad * 2
            spacing: 10
            opacity: st.fade
            transform: Translate { y: (1 - st.fade) * Motion.shift }

            Column {
                width: parent.width
                spacing: 3

                Text {
                    width: parent.width
                    text: st.title
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: st.ok ? Theme.fg : Theme.warning
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize
                    renderType: Text.NativeRendering
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: st.mode === "receiving" || st.mode === "sending" ? `${LocalSend.fmtSize(st.t?.sent ?? 0)} of ${LocalSend.fmtSize(st.t?.total ?? 0)}`
                        : ""
                    elide: Text.ElideRight
                    color: Theme.fgMuted
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize - 2
                    renderType: Text.NativeRendering
                }
            }

            Item {
                width: parent.width
                height: 10
                visible: st.mode !== "outcome"

                Rectangle {
                    anchors.fill: parent
                    color: Theme.bgAlt
                }

                Rectangle {
                    id: fill

                    readonly property bool idle: st.mode === "ask" || st.mode === "waiting"

                    width: idle ? parent.width : Math.round(parent.width * st.progress)
                    height: parent.height
                    visible: width > 0
                    color: Theme.accent
                    opacity: idle ? 0.35 : 1

                    Behavior on width {
                        NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                    }

                    SequentialAnimation on opacity {
                        running: fill.idle && fill.visible
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) fill.opacity = Qt.binding(() => fill.idle ? 0.35 : 1)
                        NumberAnimation { to: 0.15; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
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
                visible: !st.isText && st.files.length > 0
                spacing: Math.floor((width - root.cols * root.tile) / (root.cols - 1))

                Repeater {
                    model: st.files.slice(0, tiles.shown)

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
                        color: Theme.bgAlt
                        border.width: modelData.current || cellArea.containsMouse ? 2 : 1
                        border.color: modelData.current ? Theme.alpha(Theme.accent, glow) : cellArea.containsMouse ? Theme.accent : Theme.border
                        opacity: rise
                        transform: Translate { y: (1 - cellBox.rise) * Motion.shift }

                        Component.onCompleted: riseIn.start()

                        SequentialAnimation {
                            id: riseIn
                            PauseAnimation { duration: 80 + Motion.delay(cellBox.index) }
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
                            color: cellBox.modelData.saved ? Theme.fgMuted : Theme.border
                            font.family: Theme.themeMono
                            font.pixelSize: Math.round(Theme.themeSize * 1.3)
                            renderType: Text.NativeRendering
                        }

                        Image {
                            anchors.fill: parent
                            anchors.margins: 2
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

                        MouseArea {
                            id: cellArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: cellBox.modelData.saved && st.mode === "outcome" ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onContainsMouseChanged: root.hoverName = containsMouse ? cellBox.modelData.name : ""
                            onClicked: if (cellBox.modelData.saved && st.mode === "outcome") LocalSend.openFile(cellBox.modelData.path)
                        }
                    }
                }

                Rectangle {
                    visible: tiles.shown < st.files.length
                    width: root.tile
                    height: root.tile
                    color: Theme.bgAlt
                    border.width: 1
                    border.color: Theme.border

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

            Text {
                width: parent.width
                visible: tiles.visible
                text: root.hoverName || (st.files.length === 1 ? st.files[0].name : `${st.files.length} files`)
                elide: Text.ElideMiddle
                color: Theme.fgDim
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSize - 2
                renderType: Text.NativeRendering
            }

            Flow {
                width: parent.width
                spacing: 18

                Repeater {
                    model: st.acts

                    Hint {
                        required property var modelData
                        key: modelData.key
                        label: st.flashed === modelData.k ? modelData.done : modelData.label
                        primary: modelData.primary ?? false
                        interactive: true
                        onClicked: root.press(modelData.key)
                    }
                }
            }
        }
    }
}
