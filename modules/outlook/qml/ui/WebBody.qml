import QtQuick
import QtWebEngine

WebEngineView {
    id: root

    property string page: ""

    url: root.page ? "file://" + root.page : "about:blank"
    backgroundColor: "white"
    activeFocusOnPress: false
    settings.javascriptEnabled: false
    settings.localContentCanAccessRemoteUrls: true
    settings.localContentCanAccessFileUrls: true
    settings.focusOnNavigationEnabled: false

    onNavigationRequested: request => {
        if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation) {
            request.reject();
            Qt.openUrlExternally(request.url);
        }
    }
    onNewWindowRequested: request => Qt.openUrlExternally(request.requestedUrl)
    onContextMenuRequested: request => request.accepted = true
}
