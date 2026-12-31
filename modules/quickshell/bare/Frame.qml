import QtQuick
import "root:/singletons"

Rectangle {
    property bool dimmed: false
    property real glass: 0.8

    radius: Mode.round
    color: Mode.alpha(Theme.bgDim, dimmed ? 1 - (1 - glass) / 0.6 : glass)
    border.width: 1
    border.color: Theme.edge
}
