import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    required property var modelData
    property int left: Lock.grace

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

    Timer {
        interval: 250
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.left = Math.max(1, Math.ceil((Lock.dimmedAt + Lock.grace * 1000 - Date.now()) / 1000))
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: 0

        NumberAnimation on opacity {
            running: root.visible
            from: 0
            to: 0.6
            duration: Lock.grace * 1000
        }
    }

    Rectangle {
        x: 72
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 108
        width: 300
        height: 44
        radius: Mode.radius
        color: Mode.alpha(Theme.bgDim, 0.94)
        border.width: 1
        border.color: Theme.border

        Text {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: `locking in ${root.left}`
            color: Theme.fg
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSize
            renderType: Text.NativeRendering
        }
    }
}
