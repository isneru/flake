import QtQuick
import Vela.Core

Item {
    id: site

    property string url: ""
    property int size: 16
    property string icon: ""
    property color tone: Theme.fgMuted

    readonly property string root: (/^https?:\/\/[^\/?#]+/i.exec(url) || [""])[0]
    property bool atRoot: false

    onUrlChanged: atRoot = false

    width: size
    height: size

    Image {
        id: image
        anchors.fill: parent
        source: site.icon ? site.icon : site.root === "" ? "" : "image://favicondb/" + (site.atRoot ? site.root + "/" : site.url)
        sourceSize: Qt.size(site.size * 2, site.size * 2)
        asynchronous: true
        cache: false
        smooth: true
        visible: found
        readonly property bool found: status === Image.Ready && implicitWidth > 1

        onStatusChanged: {
            if (!site.atRoot && (status === Image.Error || status === Image.Ready && !found))
                Qt.callLater(() => site.atRoot = true);
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !image.found
        text: site.url === "" ? "" : (site.url.replace(/^[a-z]+:\/\/(www\.)?/i, "")[0] || "/").toUpperCase()
        color: site.tone
        font.family: Theme.sans
        font.pixelSize: Math.round(site.size * 0.8)
        font.weight: Font.DemiBold
    }
}
