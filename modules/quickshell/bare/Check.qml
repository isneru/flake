import QtQuick
import QtQuick.Shapes
import "root:/singletons"

Rectangle {
    id: box

    property bool checked: false
    property bool inverted: false
    property int size: Mode.barFont
    readonly property color ink: inverted ? Theme.bg : Theme.accent
    readonly property color mark: inverted ? Theme.accent : Theme.bg

    width: size
    height: width
    radius: 2
    color: checked ? ink : "transparent"
    border.width: checked ? 0 : 1.5
    border.color: inverted ? Theme.alpha(Theme.bg, 0.7) : Theme.alpha(Theme.fgMuted, 0.7)

    Behavior on color {
        ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
    }

    Shape {
        anchors.fill: parent
        opacity: box.checked ? 1 : 0
        scale: box.checked ? 1 : 0.7
        preferredRendererType: Shape.CurveRenderer

        Behavior on opacity {
            NumberAnimation { duration: Motion.glide; easing.type: Motion.curve }
        }
        Behavior on scale {
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }

        ShapePath {
            strokeColor: box.mark
            strokeWidth: Math.max(1.5, box.width / 7.5)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: [Qt.point(box.width * 0.26, box.height * 0.52), Qt.point(box.width * 0.42, box.height * 0.68), Qt.point(box.width * 0.74, box.height * 0.34)]
            }
        }
    }
}
