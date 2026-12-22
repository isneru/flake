import QtQuick
import "root:/singletons"

ShaderEffect {
    id: root

    property bool running: visible && Window.visibility !== Window.Hidden
    property real time: 0
    property real cell: 4
    property real heat: 0
    property real burst: 0
    property color ink: Theme.accent
    property color paper: Theme.bgDim
    property vector4d hole: Qt.vector4d(0, 0, 0, 0)
    property real corner: 0
    readonly property vector2d dims: Qt.vector2d(width, height)
    property vector2d shift: Qt.vector2d(0, 0)

    fragmentShader: Motion.portalShader

    function pop() {
        drop.restart();
    }

    Behavior on heat {
        NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
    }

    FrameAnimation {
        running: root.running
        onTriggered: {
            root.time += frameTime / 6;
            const g = root.mapToItem(null, 0, 0);
            root.shift = Qt.vector2d(g.x - Math.floor(g.x), g.y - Math.floor(g.y));
        }
    }

    NumberAnimation {
        id: drop
        target: root
        property: "burst"
        from: 0
        to: 1
        duration: 700
        easing.type: Easing.OutQuad
    }
}
