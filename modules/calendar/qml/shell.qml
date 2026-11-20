//@ pragma AppId calendar
import QtQuick
import Quickshell
import "root:/singletons"
import "root:/store"
import "root:/ui"

ShellRoot {
    FloatingWindow {
        title: "Calendar"
        implicitWidth: 1280
        implicitHeight: 840
        minimumSize: Qt.size(940, 620)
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
