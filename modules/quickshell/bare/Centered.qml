import QtQuick
import "root:/singletons"

Text {
    id: root

    readonly property rect cap: metrics.tightBoundingRect("H")

    y: parent ? Math.round(parent.height / 2 - (metrics.ascent + cap.y + cap.height / 2)) : 0
    font.family: Theme.themeMono
    font.pixelSize: Mode.barFont
    renderType: Text.NativeRendering

    FontMetrics {
        id: metrics
        font: root.font
    }
}
