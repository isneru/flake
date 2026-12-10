//@ pragma AppId deadlines
import QtQuick
import Quickshell
import "root:/singletons"
import "root:/data"
import "root:/board"

ShellRoot {
    FloatingWindow {
        title: "Deadlines"
        implicitWidth: 1280
        implicitHeight: 820
        minimumSize: Qt.size(760, 520)
        color: "transparent"

        App {
            anchors.fill: parent
            focus: true
        }
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed(): void {
            Qt.quit();
        }
    }
}
