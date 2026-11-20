import QtQuick
import QtQuick.Shapes
import "root:/singletons"

Rectangle {
    id: box

    property bool checked: false
    property bool inverted: false
    property int size: Mode.barFont
    readonly property color ink: inverted ? Theme.bg : Theme.accent

    width: Math.round(size * 0.7)
    height: width
    color: checked ? ink : "transparent"
    border.width: 1
    border.color: checked ? ink : (inverted ? Theme.bg : Theme.fgMuted)

    Shape {
        visible: box.checked
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: box.inverted ? Theme.accent : Theme.bg
            strokeWidth: Math.max(1.5, box.width / 7)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.MiterJoin

            PathPolyline {
                path: [Qt.point(box.width * 0.22, box.height * 0.52), Qt.point(box.width * 0.42, box.height * 0.72), Qt.point(box.width * 0.78, box.height * 0.3)]
            }
        }
    }
}
