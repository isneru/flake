//@ pragma AppId outlook
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"
import "root:/store"
import "root:/ui"

ShellRoot {
    FloatingWindow {
        title: "Mail"
        implicitWidth: 1280
        implicitHeight: 820
        minimumSize: Qt.size(900, 560)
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

    IpcHandler {
        target: "outlook"
        function attach(path: string): void {
            Mail.attach(path);
        }
        function sync(): void {
            Mail.sync();
        }
        function compose(): void {
            Mail.compose("new");
        }
        function status(): string {
            return `${Mail.status || "no state"}, ${Mail.messages.length} messages in ${Mail.folderPath}`;
        }
    }
}
