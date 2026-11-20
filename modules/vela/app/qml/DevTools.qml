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
    title: "devtools"

    WebEngineView {
        anchors.fill: parent
        inspectedView: tools.inspected
        profile: tools.inspected.profile
        onWindowCloseRequested: tools.close()
    }

    onClosing: Qt.callLater(() => tools.destroy())
}
