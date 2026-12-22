import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"
import "root:/components"

PanelWindow {
    id: root

    property string kind: ""
    property var spec: BareState.specFor("")
    property var payload: ({})
    property bool showing: false

    readonly property var pictos: ({
        shot: ".##..#######.############",
        rec: ".###.###############.###.",
        recdone: "....#...###.##.###...#...",
        qrres: "##.####.#.....###.#.##.##",
        bt: ".###.#...##...###.####.##",
        mic: ".###..###.#.#.#.###...#..",
        dnd: ".###.##...#....##....###.",
        night: "#.#.#.###.#####.###.#.#.#",
        caps: ".....######.#.######.....",
        shelf: "#...##...###########.....",
        lsdone: "..#....#..#####.###...#..",
        busy: "#####.###...#...###.#####",
        track: "..###..#....#..###..###.."
    })
    readonly property string picto: root.pictos[root.kind] ?? ""
    readonly property var fixed: ["vol", "bri", "charge", "unplug", "low", "critical", "mic", "shot", "rec", "recdone", "caps", "dnd", "night", "shelf"]
    readonly property string rawHead: kind === "shot" && payload.saved ? "Saved" : spec.label || payload.title || ""
    readonly property string headline: root.fixed.indexOf(root.kind) >= 0 ? root.rawHead.toLowerCase() : root.rawHead
    readonly property string detail: spec.sub || payload.artist || ""
    readonly property bool meter: !!spec.bar
    readonly property int pct: Math.round(Math.max(0, Math.min(100, spec.pct ?? 0)))
    readonly property int padSide: 34
    readonly property int padTop: 18
    readonly property int padBottom: 20
    readonly property int fall: 210

    visible: reveal.mapped
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors.top: true
    implicitWidth: band.width
    implicitHeight: band.height
    mask: Region {
        item: content
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-hud"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Connections {
        target: BareState

        function onOsdChanged() {
            if (BareState.osdKind !== "")
                root.spec = BareState.osd;
        }
        function onOsdDataChanged() {
            if (BareState.osdKind !== "")
                root.payload = BareState.osdData;
        }
        function onOsdKindChanged() {
            if (BareState.osdKind !== "") {
                root.kind = BareState.osdKind;
                root.spec = BareState.specFor(BareState.osdKind);
                root.payload = BareState.osdData;
            }
            root.showing = BareState.osdKind !== "";
        }
    }

    Reveal {
        id: reveal
        shown: root.showing
        width: band.width
        height: band.height

        Item {
            id: band

            width: content.width + (root.padSide + root.fall) * 2
            height: content.height + root.padTop + root.padBottom + root.fall

            HoverHandler {
                onHoveredChanged: BareState.osdHovered = hovered
            }

            Scrim {
                x: root.fall
                y: -60
                width: content.width + root.padSide * 2
                height: 60 + root.padTop + content.height + root.padBottom
            }

            Row {
                id: content
                x: root.fall + root.padSide
                y: root.padTop
                spacing: 22

                DotClock {
                    id: number
                    visible: root.meter
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(root.pct).padStart(3, " ")
                    dot: 6
                    step: 8
                    ink: root.spec.color
                    track: Theme.alpha(Theme.fg, 0.07)
                }

                Item {
                    visible: !!root.spec.art
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    height: 64
                    clip: true

                    Image {
                        readonly property bool letterboxed: /ytimg\.com\/vi\/[^/]+\/hqdefault/.test(root.spec.art)

                        anchors.centerIn: parent
                        width: letterboxed ? parent.width * 16 / 9 : parent.width
                        height: letterboxed ? parent.height * 4 / 3 : parent.height
                        source: root.spec.art
                        sourceSize: Qt.size(Math.round(width * 2), Math.round(height * 2))
                        fillMode: letterboxed ? Image.Stretch : Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: status === Image.Ready ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation { duration: Motion.glide }
                        }
                    }
                }

                Grid {
                    visible: !root.meter && !root.spec.art
                    anchors.verticalCenter: parent.verticalCenter
                    columns: root.picto ? 5 : 3
                    spacing: root.picto ? 2 : 3

                    Repeater {
                        model: root.picto ? 25 : 9

                        Rectangle {
                            required property int index
                            readonly property bool on: root.picto ? root.picto[index] === "#" : index % 2 === 0
                            width: 6
                            height: 6
                            color: on ? root.spec.color : Theme.alpha(root.spec.color, root.picto ? 0.12 : 0.35)
                        }
                    }
                }

                Column {
                    id: words
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Math.max(headRow.implicitWidth, sub.implicitWidth, root.meter ? meterRow.width : 0), 420)
                    spacing: 5

                    Row {
                        id: headRow
                        spacing: 14
                        visible: root.headline !== ""

                        Text {
                            id: head
                            width: Math.min(implicitWidth, 420 - (root.spec.action ? act.width + 14 : 0))
                            text: root.headline
                            color: Theme.fg
                            elide: Text.ElideRight
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSize
                            renderType: Text.NativeRendering
                        }

                        Text {
                            id: act
                            visible: !!root.spec.action
                            text: root.spec.action
                            color: actArea.containsMouse ? Theme.fg : root.spec.color
                            font.family: Theme.themeMono
                            font.pixelSize: Theme.themeSize
                            font.underline: actArea.containsMouse
                            renderType: Text.NativeRendering

                            MouseArea {
                                id: actArea
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: BareState.osdAction()
                            }
                        }
                    }

                    Text {
                        id: sub
                        width: Math.min(implicitWidth, 420)
                        text: root.detail
                        visible: text !== ""
                        color: Theme.fgDim
                        elide: Text.ElideRight
                        font.family: Theme.themeMono
                        font.pixelSize: Theme.themeSizeSmall
                        renderType: Text.NativeRendering
                    }

                    Row {
                        id: meterRow
                        visible: root.meter
                        topPadding: 3
                        spacing: 3

                        Repeater {
                            model: 25

                            Rectangle {
                                required property int index
                                width: 6
                                height: 6
                                color: index < Math.round(root.pct / 4) ? root.spec.color : Theme.alpha(Theme.fg, 0.1)

                                Behavior on color {
                                    ColorAnimation { duration: 90 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
