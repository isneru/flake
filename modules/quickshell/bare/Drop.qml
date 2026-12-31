import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: sheet

    property bool shown: false
    property bool dismissable: false
    property bool yielded: false
    property string title: ""
    property string sub: ""
    property int bodyWidth: 760
    property int bodyHeight: 0
    readonly property int pad: 40
    readonly property int inside: 20
    readonly property real t: reveal.t
    readonly property Item area: body
    readonly property alias stage: overlay
    default property alias content: body.data
    property alias footer: foot.data
    signal dismissed

    visible: reveal.mapped
    color: "transparent"

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: sheet.shown && !sheet.yielded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property Region glass: Region {
        item: stage
        radius: Mode.round
        Component.onCompleted: if (Wm.canvas)
            sheet.BackgroundEffect.blurRegion = this
    }

    Connections {
        target: Auth
        function onPendingChanged() {
            if (Auth.pending || !sheet.shown || overlay.Window.active)
                return;
            sheet.yielded = true;
            retake.restart();
        }
    }

    Timer {
        id: retake
        interval: 40
        onTriggered: sheet.yielded = false
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bgDim, 0.4)
        opacity: reveal.t
    }

    MouseArea {
        anchors.fill: parent
        enabled: sheet.dismissable && sheet.shown
        onClicked: sheet.dismissed()
    }

    Reveal {
        id: reveal
        anchors.fill: parent
        shown: sheet.shown

        Item {
            id: stage
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2 - parent.height * 0.06) + Math.round((1 - reveal.t) * 12)
            width: Math.min(sheet.bodyWidth + (sheet.inside + Mode.inset) * 2, sheet.width - sheet.pad * 2)
            height: head.height + card.height + (foot.height > 0 ? foot.height + 24 : Mode.inset)

            Frame {
                dimmed: true
                anchors.fill: parent

                MouseArea {
                    anchors.fill: parent
                }
            }

            Column {
                id: head
                x: Mode.inset + sheet.inside
                width: parent.width - x * 2
                topPadding: 16
                bottomPadding: 14
                spacing: 4

                Text {
                    width: parent.width
                    text: sheet.title
                    elide: Text.ElideRight
                    color: Theme.fg
                    font.family: Theme.themeMono
                    font.pixelSize: Math.round(Theme.themeSize * 1.5)
                    renderType: Text.NativeRendering
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: sheet.sub
                    elide: Text.ElideRight
                    color: Theme.fgMuted
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSizeSmall
                    renderType: Text.NativeRendering
                }
            }

            Inset {
                id: card
                x: Mode.inset
                y: head.height
                width: parent.width - Mode.inset * 2
                height: sheet.bodyHeight + sheet.inside * 2

                Item {
                    id: body
                    x: sheet.inside
                    y: sheet.inside
                    width: parent.width - sheet.inside * 2
                    height: sheet.bodyHeight
                }
            }

            Row {
                id: foot
                anchors.right: parent.right
                anchors.rightMargin: Mode.inset
                y: card.y + card.height + 12
                spacing: 8
                layoutDirection: Qt.RightToLeft
            }
        }
    }

    Item {
        id: overlay
        anchors.fill: parent
        z: 10
    }
}
