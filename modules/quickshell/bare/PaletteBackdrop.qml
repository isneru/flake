import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    readonly property bool shown: PaletteState.open && PaletteState.backdrop !== ""
    property string path: ""
    property real t: shown ? 1 : 0

    visible: shown || t > 0
    screen: Quickshell.screens.find(s => s.name === PaletteState.screen) ?? Quickshell.screens[0]
    color: "transparent"
    mask: Region {}

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-bare-palette-backdrop"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Connections {
        target: PaletteState
        function onBackdropChanged() {
            if (PaletteState.backdrop !== "")
                root.path = PaletteState.backdrop;
        }
    }

    Behavior on t {
        NumberAnimation {
            duration: root.shown ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    Recolored {
        wall: root.path
        anchors.fill: parent
        opacity: root.t
        source: root.path ? "file://" + root.path : ""
        sourceSize: Qt.size(root.width, root.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
        cache: true
    }
}
