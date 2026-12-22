import QtQuick
import QtQuick.Window
import QtWebEngine
import Vela.Core

Window {
    id: tools

    required property var inspected

    width: 1100
    height: 760
    color: Theme.bg
    title: "DevTools"

    WebEngineView {
        anchors.fill: parent
        profile: tools.inspected.profile
        onWindowCloseRequested: tools.close()
        Component.onCompleted: inspectedView = tools.inspected
    }

    onClosing: Qt.callLater(() => tools.destroy())
}
