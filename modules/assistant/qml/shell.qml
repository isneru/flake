//@ pragma AppId assistant
import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/assistant"
import "root:/singletons"

ShellRoot {
    PanelWindow {
        screen: Quickshell.screens.find(s => s.name === over.voice.monitor) ?? Quickshell.screens[0]
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        mask: Region {
            x: over.grip.x
            y: over.grip.y
            width: over.grip.width
            height: over.grip.height
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "assistant-overlay"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Overlay {
            id: over
            anchors.fill: parent
            card: Qt.size(card.width, card.height)
            Component.onCompleted: voice.open()
        }
    }

    PanelWindow {
        id: float

        screen: Quickshell.screens.find(s => s.name === over.voice.monitor) ?? Quickshell.screens[0]
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors.top: over.up
        anchors.bottom: !over.up
        margins.top: over.gap
        margins.bottom: over.gap
        implicitWidth: card.implicitWidth
        implicitHeight: card.implicitHeight
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "assistant-card"
        WlrLayershell.keyboardFocus: card.keyboard

        readonly property Region glass: Region {
            item: card
            radius: Mode.round
            Component.onCompleted: if (Quickshell.env("XDG_CURRENT_DESKTOP") === "driftwm")
                float.BackgroundEffect.blurRegion = this
        }

        Card {
            id: card
            anchors.fill: parent
            voice: over.voice
            onClosed: Qt.quit()
        }
    }
}
