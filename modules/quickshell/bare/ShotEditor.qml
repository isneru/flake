import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/components"
import "root:/singletons"

PanelWindow {
    id: root

    property real sx: 0
    property real sy: 0
    property real sw: 0
    property real sh: 0
    property bool chosen: false
    property string drag: ""
    property var start: null

    property string tool: ""
    property color colour: swatches[0]
    property int thick: 3
    property var marks: []
    property var draft: null
    property var editing: null
    property bool picking: false

    property string tip: ""
    property string tipKey: ""
    property point tipAt: Qt.point(0, 0)

    readonly property int cell: Math.max(30, Math.round(Mode.barFont * 2.3))
    readonly property int gap: 6
    readonly property int textSize: 10 + thick * 4
    readonly property real ratio: frame.implicitWidth > 0 && width > 0 ? frame.implicitWidth / width : 1
    readonly property bool bars: chosen && drag === ""

    readonly property var tools: [
        ["pen", "pencil", "Pen"],
        ["line", "slash", "Line"],
        ["arrow", "arrow-up-right", "Arrow"],
        ["rect", "square", "Rectangle"],
        ["marker", "highlighter", "Marker"],
        ["text", "type", "Text"]
    ]
    readonly property var swatches: ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#0a84ff", "#af52de", "#ffffff", "#000000"]

    visible: Shot.active
    screen: {
        const all = Quickshell.screens;
        for (let i = 0; i < all.length; i++)
            if (all[i].name === Shot.output)
                return all[i];
        return all[0];
    }
    color: "black"

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-shot"
    WlrLayershell.keyboardFocus: Shot.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: if (visible) {
        sx = sy = sw = sh = 0;
        chosen = false;
        drag = "";
        tool = "";
        marks = [];
        draft = null;
        editing = null;
        picking = false;
        tip = "";
        keys.forceActiveFocus();
    }
    onMarksChanged: sketch.requestPaint()

    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function setRect(a, b, c, d) {
        a = clamp(Math.round(a), 0, width);
        c = clamp(Math.round(c), 0, width);
        b = clamp(Math.round(b), 0, height);
        d = clamp(Math.round(d), 0, height);
        sx = Math.min(a, c);
        sy = Math.min(b, d);
        sw = Math.abs(c - a);
        sh = Math.abs(d - b);
    }

    function zone(px, py) {
        if (!chosen)
            return "out";
        const g = tool ? 5 : 9;
        if (px < sx - g || px > sx + sw + g || py < sy - g || py > sy + sh + g)
            return "out";
        let z = "";
        if (Math.abs(py - sy) <= g)
            z += "t";
        else if (Math.abs(py - sy - sh) <= g)
            z += "b";
        if (Math.abs(px - sx) <= g)
            z += "l";
        else if (Math.abs(px - sx - sw) <= g)
            z += "r";
        if (z)
            return z;
        return px > sx && px < sx + sw && py > sy && py < sy + sh ? "in" : "out";
    }

    function cursorFor(z) {
        switch (z) {
        case "t":
        case "b":
            return Qt.SizeVerCursor;
        case "l":
        case "r":
            return Qt.SizeHorCursor;
        case "tl":
        case "br":
            return Qt.SizeFDiagCursor;
        case "tr":
        case "bl":
            return Qt.SizeBDiagCursor;
        case "move":
            return Qt.ClosedHandCursor;
        case "in":
            return tool === "text" ? Qt.IBeamCursor : tool ? Qt.CrossCursor : Qt.SizeAllCursor;
        default:
            return Qt.CrossCursor;
        }
    }

    function press(px, py) {
        picking = false;
        if (editing) {
            commitText();
            return;
        }
        const z = zone(px, py);
        start = { px: px, py: py, x: sx, y: sy, w: sw, h: sh };
        if (z === "out") {
            drag = "new";
            setRect(px, py, px, py);
        } else if (z !== "in") {
            drag = z;
        } else if (tool === "text") {
            editing = { x: px, y: py };
            typing.text = "";
            typing.forceActiveFocus();
        } else if (tool) {
            drag = "draw";
            draft = { type: tool, color: String(colour), width: tool === "marker" ? thick * 4 + 8 : thick, points: [px, py, px, py] };
            sketch.requestPaint();
        } else {
            drag = "move";
        }
    }

    function move(px, py) {
        const dx = px - start.px;
        const dy = py - start.py;
        if (drag === "new") {
            setRect(start.px, start.py, px, py);
        } else if (drag === "move") {
            sx = clamp(Math.round(start.x + dx), 0, width - sw);
            sy = clamp(Math.round(start.y + dy), 0, height - sh);
        } else if (drag === "draw") {
            const p = draft.points;
            if (draft.type === "pen" || draft.type === "marker")
                p.push(px, py);
            else {
                p[2] = px;
                p[3] = py;
            }
            sketch.requestPaint();
        } else if (drag) {
            let l = start.x, t = start.y, r = start.x + start.w, b = start.y + start.h;
            if (drag.includes("l"))
                l += dx;
            if (drag.includes("r"))
                r += dx;
            if (drag.includes("t"))
                t += dy;
            if (drag.includes("b"))
                b += dy;
            setRect(l, t, r, b);
        }
    }

    function release() {
        if (drag === "new") {
            if (sw >= 3 && sh >= 3)
                chosen = true;
            else if (start.w > 0)
                setRect(start.x, start.y, start.x + start.w, start.y + start.h);
            else
                setRect(0, 0, 0, 0);
        } else if (drag === "draw") {
            const p = draft.points;
            if (p.length > 4 || p[0] !== p[2] || p[1] !== p[3])
                marks = marks.concat([draft]);
            draft = null;
            sketch.requestPaint();
        }
        drag = "";
    }

    function commitText() {
        if (!editing)
            return;
        if (typing.text.trim() !== "")
            marks = marks.concat([{ type: "text", x: editing.x, y: editing.y, text: typing.text, color: String(colour), size: textSize }]);
        editing = null;
        keys.forceActiveFocus();
    }

    function pickTool(key) {
        commitText();
        tool = tool === key ? "" : key;
    }

    function undo() {
        if (editing) {
            editing = null;
            keys.forceActiveFocus();
        } else if (marks.length) {
            marks = marks.slice(0, -1);
        }
    }

    function nudge(dx, dy, grow) {
        if (!chosen)
            return;
        if (grow) {
            setRect(sx, sy, sx + sw + dx, sy + sh + dy);
            if (sw < 1 || sh < 1)
                setRect(sx, sy, sx + Math.max(1, sw), sy + Math.max(1, sh));
        } else {
            sx = clamp(sx + dx, 0, width - sw);
            sy = clamp(sy + dy, 0, height - sh);
        }
    }

    function finish(action) {
        if (!chosen || drag !== "")
            return;
        commitText();
        picking = false;
        const file = Shot.path;
        crop.grabToImage(r => {
            if (!r.saveToFile(file)) {
                Shot.close();
                BareState.showOsd("msg", { label: "screenshot failed", sub: "could not write " + file });
            } else if (action === "save") {
                Shot.save(file);
            } else {
                Shot.copy(file);
            }
        }, Qt.size(Math.round(sw * ratio), Math.round(sh * ratio)));
    }

    function paintMark(g, m) {
        if (m.type === "text")
            return;
        const p = m.points;
        g.save();
        g.strokeStyle = m.color;
        g.fillStyle = m.color;
        g.lineWidth = m.width;
        g.lineCap = "round";
        g.lineJoin = "round";
        if (m.type === "rect") {
            g.lineJoin = "miter";
            g.strokeRect(Math.min(p[0], p[2]), Math.min(p[1], p[3]), Math.abs(p[2] - p[0]), Math.abs(p[3] - p[1]));
        } else if (m.type === "arrow") {
            const a = Math.atan2(p[3] - p[1], p[2] - p[0]);
            const len = Math.max(14, m.width * 4);
            const spread = 0.42;
            g.beginPath();
            g.moveTo(p[0], p[1]);
            g.lineTo(p[2] - Math.cos(a) * len * 0.7, p[3] - Math.sin(a) * len * 0.7);
            g.stroke();
            g.beginPath();
            g.moveTo(p[2], p[3]);
            g.lineTo(p[2] - len * Math.cos(a - spread), p[3] - len * Math.sin(a - spread));
            g.lineTo(p[2] - len * Math.cos(a + spread), p[3] - len * Math.sin(a + spread));
            g.closePath();
            g.fill();
        } else {
            if (m.type === "marker") {
                g.globalAlpha = 0.4;
                g.lineCap = "square";
            }
            g.beginPath();
            g.moveTo(p[0], p[1]);
            for (let i = 2; i < p.length; i += 2)
                g.lineTo(p[i], p[i + 1]);
            g.stroke();
        }
        g.restore();
    }

    component Btn: Rectangle {
        id: btn

        property string glyph: ""
        property string hint: ""
        property string key: ""
        property bool lit: false
        property bool enabledBtn: true
        signal hit

        width: root.cell
        height: root.cell
        radius: Mode.roundRow
        color: lit ? Theme.accent : area.containsMouse && enabledBtn ? Theme.bgAlt : "transparent"

        Icon {
            anchors.centerIn: parent
            size: Math.round(root.cell * 0.62)
            text: btn.glyph
            color: btn.lit ? Theme.bg : btn.enabledBtn ? Theme.fg : Theme.fgMuted
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: btn.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (btn.enabledBtn)
                btn.hit()
            onContainsMouseChanged: {
                if (containsMouse) {
                    root.tip = btn.hint;
                    root.tipKey = btn.key;
                    root.tipAt = btn.mapToItem(keys, 0, 0);
                } else if (root.tip === btn.hint) {
                    root.tip = "";
                }
            }
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            const shift = e.modifiers & Qt.ShiftModifier;
            const step = ctrl ? 10 : 1;
            if (e.key === Qt.Key_Escape) {
                if (root.picking)
                    root.picking = false;
                else
                    Shot.close();
            } else if (ctrl && e.key === Qt.Key_C) {
                root.finish("copy");
            } else if (ctrl && e.key === Qt.Key_S) {
                root.finish("save");
            } else if (ctrl && e.key === Qt.Key_Z) {
                root.undo();
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                root.finish("copy");
            } else if (e.key === Qt.Key_Left) {
                root.nudge(-step, 0, shift);
            } else if (e.key === Qt.Key_Right) {
                root.nudge(step, 0, shift);
            } else if (e.key === Qt.Key_Up) {
                root.nudge(0, -step, shift);
            } else if (e.key === Qt.Key_Down) {
                root.nudge(0, step, shift);
            } else {
                return;
            }
            e.accepted = true;
        }

        Image {
            id: frame
            anchors.fill: parent
            source: Shot.active ? "file://" + Shot.path : ""
            cache: false
            asynchronous: false
        }

        Item {
            anchors.fill: parent

            readonly property color shade: Qt.rgba(0, 0, 0, 0.45)

            Rectangle {
                width: parent.width
                height: root.sy
                color: parent.shade
            }
            Rectangle {
                y: root.sy + root.sh
                width: parent.width
                height: parent.height - y
                color: parent.shade
            }
            Rectangle {
                y: root.sy
                width: root.sx
                height: root.sh
                color: parent.shade
            }
            Rectangle {
                x: root.sx + root.sw
                y: root.sy
                width: parent.width - x
                height: root.sh
                color: parent.shade
            }
        }

        Item {
            id: crop
            x: root.sx
            y: root.sy
            width: root.sw
            height: root.sh
            clip: true

            Image {
                x: -crop.x
                y: -crop.y
                width: root.width
                height: root.height
                source: frame.source
                cache: false
                asynchronous: false
            }

            Item {
                id: paper
                x: -crop.x
                y: -crop.y
                width: root.width
                height: root.height

                Canvas {
                    id: sketch
                    anchors.fill: parent
                    onPaint: {
                        const g = getContext("2d");
                        g.reset();
                        for (const m of root.marks)
                            root.paintMark(g, m);
                        if (root.draft)
                            root.paintMark(g, root.draft);
                    }
                }

                Repeater {
                    model: root.marks

                    Text {
                        required property var modelData
                        visible: modelData.type === "text"
                        x: modelData.x ?? 0
                        y: modelData.y ?? 0
                        text: modelData.text ?? ""
                        color: modelData.color ?? "white"
                        font.family: Theme.themeMono
                        font.pixelSize: modelData.size ?? 16
                    }
                }

                TextInput {
                    id: typing
                    visible: root.editing !== null
                    x: root.editing?.x ?? 0
                    y: root.editing?.y ?? 0
                    color: root.colour
                    font.family: Theme.themeMono
                    font.pixelSize: root.textSize
                    selectByMouse: true

                    Keys.onPressed: e => {
                        const ctrl = e.modifiers & Qt.ControlModifier;
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                            root.commitText();
                        } else if (e.key === Qt.Key_Escape) {
                            root.editing = null;
                            keys.forceActiveFocus();
                        } else if (ctrl && e.key === Qt.Key_C && typing.selectedText === "") {
                            root.finish("copy");
                        } else if (ctrl && e.key === Qt.Key_S) {
                            root.finish("save");
                        } else {
                            return;
                        }
                        e.accepted = true;
                    }
                }
            }
        }

        Rectangle {
            visible: root.editing !== null
            x: crop.x + paper.x + typing.x - 4
            y: crop.y + paper.y + typing.y - 2
            width: Math.max(typing.contentWidth, root.textSize) + 8
            height: typing.contentHeight + 4
            color: "transparent"
            border.width: 1
            border.color: Theme.alpha(Theme.fg, 0.6)
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            z: -1
            cursorShape: root.cursorFor(root.drag || root.zone(mouseX, mouseY))
            onPressed: e => root.press(e.x, e.y)
            onPositionChanged: e => {
                if (pressed)
                    root.move(e.x, e.y);
            }
            onReleased: root.release()
            onWheel: e => root.thick = root.clamp(root.thick + (e.angleDelta.y > 0 ? 1 : -1), 1, 20)
        }

        Rectangle {
            visible: root.chosen || root.drag === "new"
            x: root.sx - 1
            y: root.sy - 1
            width: root.sw + 2
            height: root.sh + 2
            color: "transparent"
            border.width: 1
            border.color: Theme.accent
        }

        Repeater {
            model: root.chosen && root.drag !== "new" && root.drag !== "draw" ? [[0, 0], [0.5, 0], [1, 0], [1, 0.5], [1, 1], [0.5, 1], [0, 1], [0, 0.5]] : []

            Rectangle {
                required property var modelData
                width: 7
                height: 7
                x: Math.round(root.sx + root.sw * modelData[0] - 3.5)
                y: Math.round(root.sy + root.sh * modelData[1] - 3.5)
                color: Theme.accent
                border.width: 1
                border.color: Theme.bg
            }
        }

        Rectangle {
            id: sizeBox
            visible: root.chosen || root.drag === "new"
            x: root.clamp(root.sx, 0, parent.width - width)
            y: root.sy - height - root.gap >= 0 ? root.sy - height - root.gap : root.sy + root.gap
            width: sizeText.implicitWidth + 12
            height: sizeText.implicitHeight + 6
            radius: Mode.roundRow
            color: Theme.bg

            Text {
                id: sizeText
                anchors.centerIn: parent
                text: Math.round(root.sw * root.ratio) + " × " + Math.round(root.sh * root.ratio)
                color: Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Mode.barFont
                renderType: Text.NativeRendering
            }
        }

        Rectangle {
            id: strip

            readonly property bool below: root.sy + root.sh + root.gap + height <= parent.height
            readonly property bool above: root.sy - root.gap - height >= 0

            visible: opacity > 0
            opacity: root.bars ? 1 : 0
            x: root.clamp(root.sx + root.sw - width, 0, parent.width - width)
            y: below ? root.sy + root.sh + root.gap : above ? root.sy - root.gap - height : root.sy + root.sh - root.gap - height
            width: stripRow.width + 8
            height: stripRow.height + 8
            radius: Mode.roundCard
            color: Theme.bg
            border.width: 1
            border.color: Theme.edge

            Behavior on opacity {
                NumberAnimation {
                    duration: root.bars ? Motion.enter : Motion.exit
                    easing.type: Motion.curve
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: stripRow
                x: 4
                y: 4

                Repeater {
                    model: root.tools

                    Btn {
                        required property var modelData
                        glyph: modelData[1]
                        hint: modelData[2]
                        lit: root.tool === modelData[0]
                        onHit: root.pickTool(modelData[0])
                    }
                }

                Rectangle {
                    id: colourBtn
                    width: root.cell
                    height: root.cell
                    radius: Mode.roundRow
                    color: root.picking ? Theme.bgAlt : swatchArea.containsMouse ? Theme.bgAlt : "transparent"

                    Rectangle {
                        anchors.centerIn: parent
                        width: root.clamp(root.thick * 2 + 4, 6, root.cell - 10)
                        height: width
                        color: root.colour
                        border.width: 1
                        border.color: Theme.border
                    }

                    MouseArea {
                        id: swatchArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.picking = !root.picking
                        onContainsMouseChanged: {
                            if (containsMouse) {
                                root.tip = "Colour";
                                root.tipKey = "";
                                root.tipAt = parent.mapToItem(keys, 0, 0);
                            } else if (root.tip === "Colour") {
                                root.tip = "";
                            }
                        }
                    }
                }

                Btn {
                    glyph: "undo-2"
                    hint: "Undo"
                    key: "Ctrl+Z"
                    enabledBtn: root.marks.length > 0 || root.editing !== null
                    onHit: root.undo()
                }

                Item {
                    width: Math.round(root.cell / 2)
                    height: root.cell
                }

                Btn {
                    glyph: "copy"
                    hint: "Copy"
                    key: "Enter"
                    onHit: root.finish("copy")
                }
                Btn {
                    glyph: "save"
                    hint: "Save"
                    key: "Ctrl+S"
                    onHit: root.finish("save")
                }
                Btn {
                    glyph: "x"
                    hint: "Close"
                    key: "Esc"
                    onHit: Shot.close()
                }
            }
        }

        Rectangle {
            visible: root.picking && strip.visible
            x: root.clamp(strip.x + 4 + colourBtn.x + root.cell / 2 - width / 2, 0, parent.width - width)
            y: strip.below || !strip.above ? (strip.y + strip.height + root.gap + height <= parent.height ? strip.y + strip.height + root.gap : strip.y - root.gap - height) : strip.y - root.gap - height
            width: swatchRow.width + 8
            height: swatchRow.height + 8
            radius: Mode.roundCard
            color: Theme.bg
            border.width: 1
            border.color: Theme.edge

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: swatchRow
                x: 4
                y: 4

                Repeater {
                    model: root.swatches

                    Rectangle {
                        required property color modelData
                        width: root.cell
                        height: root.cell
                        radius: Mode.roundRow
                        color: pickArea.containsMouse ? Theme.bgAlt : "transparent"

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.cell - 12
                            height: width
                            color: parent.modelData
                            border.width: 1
                            border.color: Theme.border
                        }

                        Rectangle {
                            visible: Qt.colorEqual(root.colour, parent.modelData)
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 2
                            width: root.cell - 12
                            height: 2
                            color: Theme.accent
                        }

                        MouseArea {
                            id: pickArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.colour = parent.modelData;
                                root.picking = false;
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.tip !== "" && root.bars
            x: root.clamp(root.tipAt.x + root.cell / 2 - width / 2, 0, parent.width - width)
            y: root.tipAt.y - height - 4 >= 0 ? root.tipAt.y - height - 4 : root.tipAt.y + root.cell + 4
            width: tipRow.implicitWidth + 12
            height: tipRow.implicitHeight + 6
            radius: Mode.roundRow
            color: Theme.bg
            border.width: 1
            border.color: Theme.edge

            Row {
                id: tipRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tip
                    color: Theme.fg
                    font.family: Theme.themeMono
                    font.pixelSize: Mode.barFont
                    renderType: Text.NativeRendering
                }

                Kbd {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.tipKey !== ""
                    key: root.tipKey
                }
            }
        }
    }
}
