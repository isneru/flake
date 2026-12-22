import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: sheet

    property bool shown: false
    property bool dismissable: false
    property string title: ""
    property string sub: ""
    property int bodyWidth: 760
    property int bodyHeight: 0
    readonly property int pad: 40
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
    WlrLayershell.keyboardFocus: sheet.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bgDim, Mode.solid ? 0.94 : 0.72)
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
            width: col.width
            height: col.height

            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: col
                width: Math.min(sheet.bodyWidth, sheet.width - sheet.pad * 4)
                spacing: 0

                Text {
                    width: parent.width
                    text: sheet.title
                    elide: Text.ElideRight
                    color: Theme.fg
                    font.family: Theme.themeMono
                    font.pixelSize: Math.round(Theme.themeSize * 2.4)
                    renderType: Text.NativeRendering
                }

                Text {
                    width: parent.width
                    topPadding: 8
                    visible: text !== ""
                    text: sheet.sub
                    elide: Text.ElideRight
                    color: Theme.fgMuted
                    font.family: Theme.themeMono
                    font.pixelSize: Theme.themeSize
                    renderType: Text.NativeRendering
                }

                Item {
                    width: 1
                    height: 30
                }

                Item {
                    id: body
                    width: parent.width
                    height: sheet.bodyHeight
                }

                Item {
                    width: 1
                    height: 32
                }

                Row {
                    id: foot
                    spacing: 8
                }
            }
        }
    }

    Item {
        id: overlay
        anchors.fill: parent
        z: 10
    }
}
