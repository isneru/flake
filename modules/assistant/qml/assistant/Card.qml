import QtQuick
import Quickshell.Wayland
import "root:/singletons"
import "root:/store"
import "root:/components"
import "root:/keys"
import "root:/ui"

Item {
    id: root

    required property Backend voice
    property bool folded: false
    property bool tall: false
    readonly property bool resting: voice.muted && voice.phase === "ouvir" && !voice.error && !voice.writes
    // A click on the resting pill may be the one that starts to write.
    readonly property int keyboard: resting ? over.hovered ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None : entry.keyboard
    readonly property bool talked: voice.error || voice.talk.count > 0
    readonly property bool choosing: !talked && voice.phase === "ouvir" && voice.past.length > 0
    readonly property int middle: talked ? (tall ? 380 : 116) : choosing ? voice.past.length * 36 + 6 : 0
    readonly property bool working: ["preparar", "pensar", "fazer"].includes(voice.phase) || voice.quiet && voice.phase === "falar"
    readonly property color tone: voice.muted ? Theme.warning : voice.phase === "ouvir" ? Theme.success : voice.phase === "fazer" ? Theme.warning : voice.phase === "falar" ? Theme.accent : Style.dim
    readonly property var labels: ({
            preparar: "Getting ready",
            ouvir: "Listening",
            pensar: "Thinking",
            fazer: "Acting",
            falar: voice.quiet ? "Answering" : "Speaking"
        })
    signal closed

    function write(): void {
        folded = false;
        entry.begin();
    }

    implicitWidth: resting ? pill.implicitWidth : 640
    implicitHeight: resting ? pill.implicitHeight : head.height + (folded ? 0 : middle + entry.height + foot.height) + Mode.inset * 2

    HoverHandler {
        id: over
    }

    Frame {
        id: pill
        visible: root.resting
        anchors.fill: parent
        implicitWidth: rest.implicitWidth + 32
        implicitHeight: over.hovered ? 54 : 34

        Row {
            id: rest
            anchors.centerIn: parent
            spacing: 10

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "mic-off"
                size: 14
                color: Theme.warning
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Paused"
                font.family: Style.family
                font.pixelSize: Style.body
                color: Theme.warning
            }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.voice.filming
                text: "video"
                size: 14
                color: Theme.error
            }
            TextButton {
                visible: over.hovered
                filled: true
                glyph: "mic"
                text: "Resume"
                onActivated: root.voice.mute()
            }
            TextButton {
                visible: over.hovered
                glyph: "pencil"
                text: "Write"
                onActivated: root.write()
            }
            TextButton {
                visible: over.hovered
                glyph: "x"
                text: "End"
                tint: Theme.error
                onActivated: root.closed()
            }
        }
    }

    Frame {
        visible: !root.resting
        anchors.fill: parent

        Inset {
            anchors.fill: parent
            anchors.margins: Mode.inset
            clip: true

            Item {
                id: head
                width: parent.width
                height: 48

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Led {
                        id: meter

                        property real sweep: 0

                        anchors.verticalCenter: parent.verticalCenter
                        width: 48
                        cell: 4
                        rows: 4
                        outline: false
                        interactive: false
                        glide: root.working ? 0 : 60
                        track: Theme.alpha(Style.muted, 0.25)
                        segments: root.working ? [{ start: sweep, end: sweep + 0.3, color: Style.dim, density: 0.7, gain: 1 }] : [{ start: 0, end: root.voice.phase === "falar" ? root.voice.loud : root.voice.level, color: root.tone, density: 0.7, gain: 1 }]

                        SequentialAnimation on sweep {
                            running: root.working && !root.resting
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: 0.7; duration: 800; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.7; to: 0; duration: 800; easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 130)
                        text: root.voice.muted ? "Microphone off" : root.labels[root.voice.phase] ?? ""
                        font.family: Style.family
                        font.pixelSize: Style.row
                        font.weight: Font.Medium
                        color: root.tone
                        elide: Text.ElideRight
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.voice.clock
                        font.family: Style.monoFamily
                        font.pixelSize: Style.small
                        color: Theme.time
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.voice.filming
                        text: "Recording"
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Theme.error
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: root.voice.quiet ? "volume-x" : "volume-2"
                        tint: root.voice.quiet ? Theme.warning : Style.dim
                        onActivated: root.voice.silence()
                    }
                    TextButton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.voice.pace > 0
                        implicitHeight: 30
                        text: root.voice.pace + "×"
                        onActivated: root.voice.faster()
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.talked && !root.folded
                        glyph: root.tall ? "minimize-2" : "maximize-2"
                        onActivated: root.tall = !root.tall
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: root.folded ? "chevron-up" : "chevron-down"
                        onActivated: {
                            if (root.voice.muted && root.voice.writes)
                                root.voice.writes = false;
                            else
                                root.folded = !root.folded;
                        }
                    }
                    TextButton {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: 30
                        glyph: "x"
                        text: "End"
                        tint: Theme.error
                        onActivated: root.closed()
                    }
                }
            }

            Column {
                visible: root.choosing && !root.folded
                anchors.top: head.bottom
                x: 6
                width: parent.width - 12

                Repeater {
                    model: root.voice.past

                    Rectangle {
                        id: row
                        required property var modelData

                        width: parent.width
                        height: 36
                        radius: Mode.roundRow
                        color: on.hovered ? Style.hover : Style.clear

                        HoverHandler {
                            id: on
                            cursorShape: Qt.PointingHandCursor
                        }
                        TapHandler {
                            onTapped: root.voice.resume(row.modelData.id)
                        }

                        Icon {
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "history"
                            size: 15
                            color: on.hovered ? Theme.accent : Style.dim
                        }
                        Text {
                            x: 34
                            width: 104
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.quando
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Theme.time
                            elide: Text.ElideRight
                        }
                        Text {
                            x: 144
                            width: parent.width - 154
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.titulo
                            textFormat: Text.PlainText
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: Style.text
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            Item {
                id: foot
                visible: !root.folded
                anchors.bottom: parent.bottom
                width: parent.width
                height: 34

                Row {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -3
                    spacing: 20

                    Share {
                        label: "Context"
                        value: root.voice.context
                    }
                    Share {
                        visible: root.voice.use.sessao !== undefined
                        label: "Session"
                        value: root.voice.use.sessao ?? 0
                        until: root.voice.use.sessaoAte ?? ""
                    }
                    Share {
                        visible: root.voice.use.semana !== undefined
                        label: "Week"
                        value: root.voice.use.semana ?? 0
                        until: root.voice.use.semanaAte ?? ""
                    }
                }

                TextButton {
                    visible: root.voice.context >= 0.5
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -3
                    implicitHeight: 26
                    text: "Compact"
                    onActivated: root.voice.shorten()
                }
            }

            Entry {
                id: entry
                visible: !root.folded
                voice: root.voice
                anchors.bottom: foot.top
                x: 10
                width: parent.width - 20
                height: implicitHeight
            }

            Text {
                id: trouble
                visible: text && !root.folded
                anchors.bottom: entry.top
                anchors.bottomMargin: 8
                x: 14
                width: parent.width - 28
                text: root.voice.error
                font.family: Style.family
                font.pixelSize: Style.row
                color: Theme.error
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            Talk {
                visible: root.talked && !root.folded
                voice: root.voice
                x: 14
                width: parent.width - 28
                y: head.height
                height: Math.min(contentHeight, entry.y - 8 - y - (trouble.visible ? trouble.height + 8 : 0))
            }
        }
    }
}
