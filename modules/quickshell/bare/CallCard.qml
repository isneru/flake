import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"
import "root:/components"

PanelWindow {
    id: root

    readonly property bool shown: Calls.busy && !Calls.hidden
    readonly property int pad: 12
    property var last: ({ who: "", number: "", state: "" })
    property real d: shown ? 1 : 0

    readonly property var acts: Calls.ringing ? [{ k: "answer", key: "Enter", label: "answer", primary: true }, { k: "hangup", key: "Esc", label: "decline" }]
        : [{ k: "hangup", key: "X", label: "hang up", primary: true }].concat(Calls.active ? [{ k: "mute", key: "M", label: Calls.muted ? "unmute" : "mute" }] : []).concat([{ k: "hide", key: "Esc", label: "hide" }])

    function snap() {
        if (Calls.busy)
            root.last = { who: Calls.who, number: Calls.call.name ? Calls.call.number : "", state: Calls.call.state };
    }

    function press(key) {
        const a = root.acts.find(x => x.key === key);
        if (!a)
            return false;
        if (a.k === "answer")
            Calls.answer();
        else if (a.k === "hangup")
            Calls.hangup();
        else if (a.k === "mute")
            Calls.muted = !Calls.muted;
        else
            Calls.hidden = true;
        return true;
    }

    Component.onCompleted: root.snap()
    Connections {
        target: Calls
        function onCallChanged() {
            root.snap();
        }
    }

    Behavior on d {
        NumberAnimation { duration: root.shown ? Motion.enter : Motion.exit; easing.type: Motion.curve }
    }

    visible: root.d > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    anchors.bottom: true
    anchors.right: true
    margins.right: 4
    margins.bottom: 4
    implicitWidth: 380
    implicitHeight: card.height

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-call"
    WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property Region glass: Region {
        item: card
        radius: Mode.round
        Component.onCompleted: if (Wm.canvas)
            root.BackgroundEffect.blurRegion = this
    }

    Frame {
        id: card
        width: parent.width
        height: col.implicitHeight + Mode.inset * 2
        layer.enabled: root.d < 1
        layer.effect: Dither {
            progress: root.d
            origin: Qt.vector2d(0.85, 1)
            cell: 3
            soft: 2
        }

        HoverHandler {
            onHoveredChanged: Calls.hovered = hovered
        }

        Item {
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                const k = event.key === Qt.Key_Return || event.key === Qt.Key_Enter ? "Enter" : event.key === Qt.Key_Escape ? "Esc" : event.text.toUpperCase();
                if (/^[0-9*#]$/.test(k)) {
                    Calls.tone(k);
                    event.accepted = true;
                } else if (root.press(k)) {
                    event.accepted = true;
                }
            }
        }

        Column {
            id: col
            x: Mode.inset
            y: Mode.inset
            width: parent.width - Mode.inset * 2
            spacing: Mode.inset

            Inset {
                width: parent.width
                height: inside.implicitHeight + root.pad * 2

                Column {
                    id: inside
                    x: root.pad
                    y: root.pad
                    width: parent.width - root.pad * 2
                    spacing: 10

                    Column {
                        width: parent.width
                        spacing: 3

                        Text {
                            width: parent.width
                            text: root.last.state === "incoming" || root.last.state === "waiting" ? "incoming call"
                                : root.last.state === "dialing" || root.last.state === "alerting" ? "calling"
                                : root.last.state === "held" ? "on hold"
                                : (Calls.elapsed || "0:00") + (Calls.muted ? ", muted" : "")
                            elide: Text.ElideRight
                            color: Calls.muted ? Theme.warning : root.last.state === "active" ? Theme.time : root.last.state === "held" ? Theme.warning : Theme.success
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSizeSmall
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: parent.width
                            text: root.last.who
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: Theme.fg
                            font.family: Theme.themeMono
                            font.pixelSize: Math.round(Theme.themeSize * 1.8)
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: Calls.tones || root.last.number
                            textFormat: Text.PlainText
                            elide: Text.ElideLeft
                            color: Calls.tones ? Theme.accent : Theme.named
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSizeSmall
                            renderType: Text.NativeRendering
                        }
                    }

                    Item {
                        width: parent.width
                        height: 10
                        visible: root.last.state !== "active" && root.last.state !== "held"

                        Led {
                            id: band
                            property real pulse: 1
                            width: parent.width
                            rows: 2
                            outline: false
                            interactive: false
                            front: -1
                            heat: 0
                            segments: [{ start: 0, end: 1, color: Theme.accent, density: 0.6, gain: 0.35 + 0.65 * band.pulse }]

                            SequentialAnimation on pulse {
                                running: root.shown && band.visible
                                loops: Animation.Infinite
                                NumberAnimation { to: 0; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.acts

                    TextButton {
                        required property var modelData
                        label: modelData.label
                        primary: modelData.primary ?? false
                        key: modelData.key
                        onClicked: root.press(modelData.key)
                    }
                }
            }
        }
    }
}
