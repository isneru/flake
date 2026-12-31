import QtQuick

ShaderEffect {
    id: root

    property bool running: visible && Window.visibility !== Window.Hidden
    property real time: 0
    property real cell: 4
    property real heat: 0
    property real burst: 0
    property color ink: "white"
    property color paper: "transparent"
    property vector4d hole: Qt.vector4d(0, 0, 0, 0)
    property real corner: 0
    property real lead: 0
    property real soft: 80
    property int length: 0
    property bool busy: false
    property real fill: 0
    property real glow: 0
    property real check: busy ? 1 : 0
    property real bad: 0
    property bool held: false
    property color full: "white"
    property color hot: "white"
    property color wrong: "red"
    property int morph: 220
    property int curve: Easing.OutQuint
    readonly property vector2d dims: Qt.vector2d(width, height)
    property vector2d shift: Qt.vector2d(0, 0)

    function pop() {
        drop.restart();
    }

    function reach() {
        if (length === 0 && (busy || held))
            return;
        if (length === 0) {
            flare.stop();
            fade.restart();
        }
        fill = length === 0 ? 0 : lead + 0.65 * soft + (width - lead - 1.3 * soft) * (1 - Math.exp(-length / 13));
    }

    function reject() {
        held = true;
        redden.restart();
    }

    onLengthChanged: {
        Qt.callLater(reach);
        if (length > 0) {
            redden.stop();
            held = false;
            bad = 0;
            flare.restart();
        }
    }
    onBusyChanged: Qt.callLater(reach)

    Behavior on fill {
        SmoothedAnimation { velocity: -1; duration: 450 }
    }

    Behavior on check {
        NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
    }

    SequentialAnimation {
        id: flare
        NumberAnimation { target: root; property: "glow"; to: 1; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "glow"; to: 0.35; duration: 800; easing.type: Easing.InOutQuad }
    }

    NumberAnimation { id: fade; target: root; property: "glow"; to: 0; duration: 300 }

    SequentialAnimation {
        id: redden
        NumberAnimation { target: root; property: "bad"; to: 1; duration: 90 }
        PauseAnimation { duration: 550 }
        ScriptAction { script: { root.held = false; root.reach(); } }
        PauseAnimation { duration: 450 }
        NumberAnimation { target: root; property: "bad"; to: 0; duration: 400 }
    }

    Behavior on heat {
        NumberAnimation { duration: root.morph; easing.type: root.curve }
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
