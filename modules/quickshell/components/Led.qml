import QtQuick
import "root:/singletons"

Item {
    id: root

    property var segments: []
    property real front: -1
    property real heat: 0
    property real sparks: 0
    property real speed: 1
    property int cell: 5
    property real pip: 0.6
    property int rows: 14
    property int lift: 0
    property int glide: Motion.morph
    property bool outline: true
    property bool interactive: true
    property string hot: ""
    property bool running: visible && Window.visibility !== Window.Hidden
    property color track: Theme.alpha(Theme.fg, 0.09)

    readonly property int barTop: lift
    readonly property int barH: rows * cell
    readonly property var placed: {
        const out = segments.map(s => Object.assign({}, s, { lane: 0, lanes: 1 }));
        const order = out.map((s, i) => i).filter(i => out[i].event).sort((a, b) => out[a].start - out[b].start);
        let group = [];
        let ends = [];
        let reach = -Infinity;
        const close = () => {
            for (const x of group)
                x.lanes = ends.length;
            group = [];
            ends = [];
        };
        for (const i of order) {
            const x = out[i];
            if (x.start >= reach)
                close();
            const free = ends.findIndex(v => v <= x.start);
            x.lane = free < 0 ? ends.length : free;
            ends[x.lane] = x.end;
            group.push(x);
            reach = Math.max(reach, x.end);
        }
        close();
        return out;
    }
    readonly property int lanes: Math.max(1, ...placed.map(s => s.lane + 1))

    implicitHeight: lift + barH

    function bandLow(s) {
        return Math.round((s.lanes - 1 - s.lane) / s.lanes * rows);
    }

    function bandHigh(s) {
        return Math.round((s.lanes - s.lane) / s.lanes * rows);
    }

    function keyAt(x, y) {
        const f = x / width;
        const r = rows - 1 - Math.max(0, Math.min(rows - 1, Math.floor((y - barTop) / cell)));
        for (let i = placed.length - 1; i >= 0; i--)
            if (f >= placed[i].start && f < placed[i].end && r >= bandLow(placed[i]) && r < bandHigh(placed[i]))
                return placed[i].key ?? "";
        return "";
    }

    Behavior on front {
        NumberAnimation { duration: root.glide }
    }
    Behavior on heat {
        NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
    }
    Behavior on sparks {
        NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
    }

    Item {
        id: strip
        width: root.width
        height: 5 * root.lanes

        Repeater {
            model: root.placed.length

            Item {
                id: seg
                required property int index
                readonly property var s: root.placed[index] ?? ({})
                readonly property bool lit: root.hot === "" || root.hot === s.key
                property real a: s.start ?? 0
                property real e: s.end ?? 0
                x: Math.round(a * root.width)
                y: 5 * (s.lane ?? 0)
                width: Math.max(0, Math.round(e * root.width) - x)
                height: 5

                Behavior on a {
                    NumberAnimation { duration: root.glide }
                }
                Behavior on e {
                    NumberAnimation { duration: root.glide }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: seg.s.color ?? Theme.accent
                    Behavior on color {
                        ColorAnimation { duration: Motion.morph }
                    }
                }
                Rectangle {
                    y: 1
                    width: parent.width
                    height: 1
                    color: Qt.rgba(Math.min(1, (seg.s.density ?? 0.5) + (root.hot !== "" && seg.lit ? 0.15 : 0)), (seg.s.gain ?? 1) * (seg.lit ? 1 : 0.4), Math.max(0, Math.min(1, seg.s.fill ?? 1)), 1)
                    Behavior on color {
                        ColorAnimation { duration: Motion.morph }
                    }
                }
                Rectangle {
                    y: 2
                    width: parent.width
                    height: 1
                    color: seg.s.lineColor ?? Theme.fgDim
                }
                Rectangle {
                    id: ramp
                    property real lr: Math.max(0, Math.min(1, seg.s.line ?? 0))
                    readonly property real lg: seg.s.line === undefined ? 0 : 1
                    Behavior on lr {
                        NumberAnimation { duration: Motion.morph }
                    }
                    y: 3
                    width: parent.width
                    height: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(ramp.lr, ramp.lg, seg.s.event ? 0.1 : 0, 1) }
                        GradientStop { position: 1; color: Qt.rgba(ramp.lr, ramp.lg, seg.s.event ? 1 : 0, 1) }
                    }
                }
                Rectangle {
                    y: 4
                    width: parent.width
                    height: 1
                    color: Qt.rgba(root.bandLow(seg.s) / root.rows, root.bandHigh(seg.s) / root.rows, 0, 1)
                }
            }
        }
    }

    ShaderEffectSource {
        id: source
        sourceItem: strip
        hideSource: true
        smooth: false
        width: 0
        height: 0
    }

    ShaderEffect {
        id: fx
        anchors.fill: parent

        property real time: 0
        property real cell: root.cell
        property real pip: root.pip
        property real lift: root.lift
        property real front: root.front
        property real heat: root.heat
        property real sparks: root.sparks
        property real lanes: root.lanes
        readonly property vector2d dims: Qt.vector2d(width, height)
        property vector2d shift: Qt.vector2d(0, 0)
        property color track: root.track
        property color glow: Theme.fg
        property var strip: source

        fragmentShader: Motion.ledShader

        FrameAnimation {
            running: root.running
            onTriggered: {
                fx.time += frameTime * root.speed;
                const g = fx.mapToItem(null, 0, 0);
                fx.shift = Qt.vector2d(g.x - Math.floor(g.x), g.y - Math.floor(g.y));
            }
        }
    }

    Repeater {
        model: root.outline ? root.segments.length : 0

        Rectangle {
            required property int index
            readonly property var s: root.segments[index] ?? ({})
            readonly property bool lit: root.hot === "" || root.hot === s.key
            property real a: s.start ?? 0
            property real e: s.end ?? 0
            x: Math.round(a * root.width)
            y: root.barTop
            width: Math.max(0, Math.round(e * root.width) - x)
            height: root.barH
            visible: width > 1
            color: "transparent"
            border.width: 1
            border.color: Theme.alpha(s.color ?? Theme.accent, 0.45 * (s.gain ?? 1) * (lit ? 1 : 0.4))

            Behavior on a {
                NumberAnimation { duration: root.glide }
            }
            Behavior on e {
                NumberAnimation { duration: root.glide }
            }
        }
    }

    MouseArea {
        y: root.barTop
        width: parent.width
        height: root.barH
        visible: root.interactive
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onPositionChanged: mouse => root.hot = root.keyAt(mouse.x, mouse.y + root.barTop)
        onExited: root.hot = ""
    }
}
