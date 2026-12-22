import QtQuick
import "root:/singletons"

Text {
    property real size: 20

    property bool crisp: true

    font.family: Theme.icons
    font.pixelSize: size
    color: Theme.fg
    renderType: crisp ? Text.NativeRendering : Text.QtRendering
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
