import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    required property var modelData

    screen: root.modelData
    visible: Lock.dimmed
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    mask: Region {
        x: -1
        y: -1
        width: 1
        height: 1
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-dim"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    IdleMonitor {
        id: input
        enabled: root.visible
        timeout: 0.25
        respectInhibitors: false
        onIsIdleChanged: if (!isIdle) Lock.undim()
    }

    Timer {
        interval: 500
        running: root.visible
        repeat: true
        onTriggered: if (!input.isIdle) Lock.undim()
    }

    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: Mode.barHeight
        color: Theme.bg
        opacity: 0

        NumberAnimation on opacity {
            running: root.visible
            from: 0
            to: 0.6
            duration: Lock.grace * 1000
        }
    }
}
