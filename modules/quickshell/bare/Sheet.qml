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
    readonly property int margin: Math.round(Math.min(width, height) * 0.08)
    readonly property real t: reveal.t
    readonly property alias stage: stageItem
    readonly property Item area: body
    default property alias content: body.data
    property alias footer: foot.data
    signal dismissed

    visible: reveal.mapped
    color: Theme.alpha(Theme.bgDim, (Mode.solid ? 1 : 0.84) * reveal.t)

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: sheet.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        enabled: sheet.dismissable && sheet.shown
        onClicked: sheet.dismissed()
    }

    Reveal {
        id: reveal
        anchors.fill: parent
        shown: sheet.shown

        Text {
            id: head
            x: sheet.margin
            y: Math.round(sheet.margin * 0.75)
            width: parent.width - sheet.margin * 2
            text: sheet.title
            elide: Text.ElideRight
            color: Theme.fg
            font.family: Theme.themeMono
            font.pixelSize: Math.round(Theme.themeSize * 2.2)
            renderType: Text.NativeRendering
        }

        Text {
            id: subText
            x: sheet.margin
            anchors.top: head.bottom
            anchors.topMargin: 6
            width: head.width
            visible: text !== ""
            text: sheet.sub
            elide: Text.ElideRight
            color: Theme.fgMuted
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSize
            renderType: Text.NativeRendering
        }

        Item {
            id: body
            x: sheet.margin
            anchors.top: subText.visible ? subText.bottom : head.bottom
            anchors.topMargin: Math.round(sheet.margin * 0.45)
            anchors.bottom: foot.top
            anchors.bottomMargin: Math.round(sheet.margin * 0.35)
            width: parent.width - sheet.margin * 2
        }

        Row {
            id: foot
            x: sheet.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(sheet.margin * 0.6)
            spacing: 28
        }
    }

    Item {
        id: stageItem
        anchors.fill: parent
        z: 10
    }
}
