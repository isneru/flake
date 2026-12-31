import QtQuick
import QtQuick.Shapes
import Quickshell
import "root:/singletons"
import "root:/store"

Item {
    id: root

    property bool shown: false
    readonly property color ink: Theme.warning
    readonly property real size: Number(Quickshell.env("XCURSOR_SIZE")) || 20
    readonly property bool flip: parent && x > parent.width - 90

    function press(): void {
        ring.restart();
    }

    onXChanged: name.linger()
    onYChanged: name.linger()
    onShownChanged: name.linger()
    opacity: shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation { duration: 180 }
    }
    Behavior on x {
        NumberAnimation { duration: 380; easing.type: Easing.InOutCubic }
    }
    Behavior on y {
        NumberAnimation { duration: 380; easing.type: Easing.InOutCubic }
    }

    Rectangle {
        id: halo
        anchors.centerIn: parent
        width: 0
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 3
        border.color: root.ink
        opacity: 0
    }

    SequentialAnimation {
        id: ring
        PauseAnimation { duration: 400 }
        ParallelAnimation {
            NumberAnimation { target: halo; property: "width"; from: 6; to: 56; duration: 420; easing.type: Easing.OutCubic }
            NumberAnimation { target: halo; property: "opacity"; from: 1; to: 0; duration: 420 }
        }
    }

    // His own cursor: left_ptr of Bibata Modern, on its 256 px canvas with the tip at 55, 17.
    Shape {
        preferredRendererType: Shape.CurveRenderer
        transform: [
            Translate { x: -55; y: -17 },
            Scale { xScale: root.size / 256; yScale: root.size / 256 }
        ]

        ShapePath {
            fillColor: root.ink
            strokeColor: Theme.bg
            strokeWidth: 17
            PathSvg {
                path: "M201.163 133.54L201.149 133.528L201.134 133.515L91.6855 36.4935C86.5144 31.7659 81.4269 27.9549 76.5421 25.525C71.7671 23.1497 66.0861 21.5569 60.4133 23.1213C54.3118 24.8039 50.4875 29.4674 48.3639 34.759C46.3122 39.8715 45.4999 46.2787 45.4999 53.5383L45.4999 200.431V200.493L45.5008 200.555C45.6218 208.862 50.4279 217.843 55.9963 223.894C58.8934 227.043 62.5163 229.986 66.6704 231.742C70.9172 233.537 76.217 234.254 81.4691 231.884C85.7536 229.951 89.6754 226.055 92.8565 222.651C94.6841 220.695 96.8336 218.252 99.0355 215.749C100.71 213.847 102.414 211.91 104.03 210.126C112.189 201.122 121.346 192.286 132.161 187.407C143.013 182.511 155.809 181.375 167.963 181.146C170.959 181.089 173.85 181.087 176.65 181.085H176.686C179.447 181.083 182.164 181.081 184.662 181.019C189.231 180.906 194.643 180.609 198.777 178.88C208.711 174.723 210.972 163.838 210.753 156.445C210.521 148.596 207.57 139.272 201.163 133.54Z"
            }
        }
    }

    Rectangle {
        x: root.flip ? -6 - width : root.size * 0.75
        y: root.size * 0.95
        width: name.implicitWidth + 14
        height: name.implicitHeight + 6
        radius: 7
        color: root.ink
        opacity: rest.running ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 180 }
        }

        Timer {
            id: rest
            interval: 600
        }

        Text {
            id: name

            function linger(): void {
                rest.restart();
            }

            anchors.centerIn: parent
            text: "Claude"
            font.family: Style.family
            font.pixelSize: Style.small
            font.weight: Font.Medium
            color: Theme.bg
        }
    }
}
