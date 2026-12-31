import QtQuick
import QtQuick.Shapes
import "root:/singletons"
import "root:/store"

Item {
    id: root

    required property var op
    property real p: 0
    property size area: Qt.size(1200, 640)
    property bool halo: false
    property bool still: false

    readonly property color tint: ({
            fg: Theme.fg,
            cinza: Theme.fgMuted,
            carga: Theme.ansiCyan,
            campo: Theme.ansiBlue,
            dist: Theme.ansiGreen,
            soma: Theme.ansiYellow,
            aviso: Theme.ansiMagenta
        })[op.c] ?? (halo ? Theme.warning : Theme.fg)
    readonly property real thick: op.w ?? 3
    readonly property real size: op.s ?? 28
    readonly property bool arrow: op.t === "seta" || op.t === "liga"

    property var boxes: ({})
    readonly property var route: sketch(outline())
    readonly property bool closed: ["ret", "circ", "caixa"].includes(op.t)

    function outline(): var {
        if (op.t === "liga")
            return link();
        if (op.t === "circ") {
            const [x, y, r = 8] = op.p;
            return ring(x, y, r, r);
        }
        if (op.t === "ret")
            return frame(op.p[0], op.p[1], op.p[2], op.p[3], 8);
        if (op.t === "caixa") {
            const { x, y, width, height } = boxes[op.id] ?? Qt.rect(op.p[0], op.p[1], 0, 0);
            return op.oval ? ring(x + width / 2, y + height / 2, width / 2, height / 2) : frame(x, y, width, height, 16);
        }
        const out = [];
        for (let i = 0; i + 1 < (op.p?.length ?? 0); i += 2)
            out.push(Qt.point(op.p[i], op.p[i + 1]));
        return out;
    }

    function ring(x: real, y: real, a: real, b: real): var {
        const out = [];
        for (let i = 0; i <= 38; i++)
            out.push(Qt.point(x + a * Math.cos(i / 36 * 2 * Math.PI - 2), y + b * Math.sin(i / 36 * 2 * Math.PI - 2)));
        return out;
    }

    function frame(x: real, y: real, w: real, h: real, round: real): var {
        const r = Math.min(round, w / 2, h / 2);
        const out = [Qt.point(x + r, y)];
        [[x + w - r, y + r, -90], [x + w - r, y + h - r, 0], [x + r, y + h - r, 90], [x + r, y + r, 180]].forEach(([cx, cy, from]) => {
            for (let k = 0; k <= 4; k++) {
                const a = (from + k * 22.5) * Math.PI / 180;
                out.push(Qt.point(cx + r * Math.cos(a), cy + r * Math.sin(a)));
            }
        });
        return out.concat([out[0]]);
    }

    // From the edge of one box to the edge of the other, kept to its right so that a
    // pair going both ways stays apart.
    function link(): var {
        const a = boxes[op.de], b = boxes[op.para];
        if (!a || !b)
            return [];
        const mid = r => Qt.point(r.x + r.width / 2, r.y + r.height / 2);
        const from = mid(a), to = mid(b);
        const far = Math.hypot(to.x - from.x, to.y - from.y) || 1;
        const ux = (to.x - from.x) / far, uy = (to.y - from.y) / far;
        const ox = -uy * 11, oy = ux * 11;
        const edge = (r, way) => {
            const x = ux * way, y = uy * way, w = r.width / 2, h = r.height / 2;
            if (r.oval) {
                const qa = (x / w) ** 2 + (y / h) ** 2, qb = x * ox / w ** 2 + y * oy / h ** 2, qc = (ox / w) ** 2 + (oy / h) ** 2 - 1;
                return (Math.sqrt(Math.max(0, qb * qb - qa * qc)) - qb) / qa + 8;
            }
            return Math.min(x ? (Math.sign(x) * w - ox) / x : 1e9, y ? (Math.sign(y) * h - oy) / y : 1e9) + 8;
        };
        const at = d => Qt.point(from.x + ux * d + ox, from.y + uy * d + oy);
        const start = edge(a, 1), stop = far - edge(b, -1);
        return stop > start ? [at(start), at(stop)] : [];
    }

    // The slight wobble of a line drawn by hand. Marks over the screen stay exact.
    function sketch(all: var): var {
        if (halo || op.t === "curva" || all.length < 2)
            return all;
        let seed = [...JSON.stringify(op)].reduce((n, c) => (n * 31 + c.charCodeAt(0)) % 2147483647, 7) || 1;
        const noise = () => {
            seed = (seed * 16807) % 2147483647;
            return seed / 2147483647 * 2 - 1;
        };
        const out = [all[0]];
        for (let i = 1; i < all.length; i++) {
            const a = all[i - 1], b = all[i];
            const far = Math.hypot(b.x - a.x, b.y - a.y) || 1;
            const bow = noise() * Math.min(5, far * 0.012);
            const steps = Math.max(1, Math.round(far / 26));
            for (let k = 1; k <= steps; k++) {
                const f = k / steps;
                const off = k === steps ? noise() * (closed ? Math.min(0.8, far * 0.05) : 0) : bow * Math.sin(f * Math.PI) + noise() * Math.min(0.7, far * 0.03);
                out.push(Qt.point(a.x + (b.x - a.x) * f - (b.y - a.y) / far * off, a.y + (b.y - a.y) * f + (b.x - a.x) / far * off));
            }
        }
        return out;
    }

    function drawn(part: real): var {
        const all = route;
        if (all.length < 2)
            return [Qt.point(0, 0)];
        const len = [];
        let total = 0;
        for (let i = 1; i < all.length; i++) {
            len.push(Math.hypot(all[i].x - all[i - 1].x, all[i].y - all[i - 1].y));
            total += len[i - 1];
        }
        let left = total * part - (arrow ? (7 + thick * 2.4) * 0.7 * part : 0);
        const out = [all[0]];
        for (let i = 0; i < len.length && left > 0; i++) {
            const f = Math.min(1, left / len[i]);
            out.push(Qt.point(all[i].x + (all[i + 1].x - all[i].x) * f, all[i].y + (all[i + 1].y - all[i].y) * f));
            left -= len[i];
        }
        return out;
    }

    signal placed(var where)

    function erase(): void {
        gone.start();
    }

    NumberAnimation on p {
        from: 0
        to: 1
        duration: root.still ? 0 : 480
        easing.type: Easing.OutCubic
    }

    NumberAnimation on opacity {
        id: gone
        running: false
        to: 0
        duration: 220
        onFinished: root.destroy()
    }

    Loader {
        sourceComponent: ({
                linha: path,
                seta: path,
                curva: path,
                ret: root.halo ? box : path,
                circ: (root.op.p?.[2] ?? 8) > 14 ? path : disc,
                caixa: node,
                liga: wire,
                txt: label,
                frac: fraction,
                imagem: picture
            })[root.op.t] ?? null
    }

    Component {
        id: path

        Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.halo ? Theme.alpha(Theme.bg, 0.75) : "transparent"
                strokeWidth: root.thick + 5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathPolyline {
                    path: root.drawn(root.p)
                }
            }

            ShapePath {
                strokeColor: root.tint
                strokeWidth: root.thick
                fillColor: "transparent"
                capStyle: root.op.tracejado ? ShapePath.FlatCap : ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                strokeStyle: root.op.tracejado ? ShapePath.DashLine : ShapePath.SolidLine
                dashPattern: [3, 3]

                PathPolyline {
                    path: root.drawn(root.p)
                }
            }

            ShapePath {
                id: tip
                readonly property var head: {
                    if (!root.arrow || root.p < 0.9)
                        return [Qt.point(0, 0)];
                    const [a0, a1] = root.outline().slice(-2);
                    if (!a1)
                        return [Qt.point(0, 0)];
                    const [x, y, X, Y] = [a0.x, a0.y, a1.x, a1.y];
                    const a = Math.atan2(Y - y, X - x);
                    const h = 7 + root.thick * 2.4;
                    const q = d => Qt.point(X - h * Math.cos(a + d), Y - h * Math.sin(a + d));
                    return [Qt.point(X, Y), q(0.42), q(-0.42), Qt.point(X, Y)];
                }
                strokeWidth: -1
                fillColor: root.tint

                PathPolyline {
                    path: tip.head
                }
            }

            ShapePath {
                strokeWidth: -1
                fillColor: root.closed && (root.op.cheio || root.op.t === "caixa") ? Theme.alpha(root.tint, 0.16 * root.p) : "transparent"

                PathPolyline {
                    path: root.closed ? root.route : [Qt.point(0, 0)]
                }
            }
        }
    }

    Component {
        id: box

        Rectangle {
            x: root.op.p[0]
            y: root.op.p[1]
            width: root.op.p[2]
            height: root.op.p[3]
            opacity: root.p
            radius: 3
            color: root.op.cheio ? Theme.alpha(root.tint, width * height > 4000 ? 0.18 : 1) : "transparent"
            border.width: root.op.cheio && width * height <= 4000 ? 0 : root.thick
            border.color: root.tint

            Rectangle {
                visible: root.halo
                z: -1
                anchors.fill: parent
                anchors.margins: -2
                radius: 5
                color: "transparent"
                border.width: root.thick + 4
                border.color: Theme.alpha(Theme.bg, 0.6)
            }
        }
    }

    Component {
        id: disc

        Rectangle {
            readonly property real r: root.op.p[2] ?? 8
            x: root.op.p[0] - r
            y: root.op.p[1] - r
            width: r * 2
            height: r * 2
            radius: r
            opacity: root.p
            scale: 0.6 + 0.4 * root.p
            color: root.op.cheio ? Theme.alpha(root.tint, r > 40 ? 0.18 : 1) : "transparent"
            border.width: root.op.cheio && r <= 40 ? 0 : root.thick
            border.color: root.tint
        }
    }

    component Ink: Text {
        font.family: Style.family
        font.pixelSize: root.size
        color: root.tint
        opacity: root.p
        renderType: Text.CurveRendering
        textFormat: Text.PlainText
    }

    Component {
        id: node

        Item {
            Loader {
                sourceComponent: path
            }
            Ink {
                id: name
                text: root.op.x ?? ""
                width: Math.min(implicitWidth, 250)
                x: root.op.p[0] - width / 2
                y: root.op.p[1] - height / 2
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 4
                elide: Text.ElideRight
                color: Theme.fg
            }
            Component.onCompleted: {
                const wide = Math.max(110, name.width + (root.op.oval ? 76 : 44)), tall = name.height + (root.op.oval ? 44 : 30);
                root.placed({ x: root.op.p[0] - wide / 2, y: root.op.p[1] - tall / 2, width: wide, height: tall, oval: root.op.oval === true });
            }
        }
    }

    Component {
        id: wire

        Item {
            readonly property var ends: root.outline()

            Loader {
                sourceComponent: path
            }
            Ink {
                readonly property real run: parent.ends.length ? Math.hypot(parent.ends[1].x - parent.ends[0].x, parent.ends[1].y - parent.ends[0].y) || 1 : 1
                readonly property real nx: parent.ends.length ? (parent.ends[0].y - parent.ends[1].y) / run : 0
                readonly property real ny: parent.ends.length ? (parent.ends[1].x - parent.ends[0].x) / run : 0
                readonly property real clear: Math.abs(nx) * width / 2 + Math.abs(ny) * height / 2 + 12

                visible: parent.ends.length > 0
                text: root.op.x ?? ""
                font.pixelSize: root.op.s ?? 22
                width: Math.min(implicitWidth, 230)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 2
                elide: Text.ElideRight
                x: visible ? Math.max(8, Math.min(root.area.width - 8 - width, (parent.ends[0].x + parent.ends[1].x) / 2 + nx * clear - width / 2)) : 0
                y: visible ? Math.max(0, Math.min(root.area.height - height, (parent.ends[0].y + parent.ends[1].y) / 2 + ny * clear - height / 2)) : 0
            }
        }
    }

    Component {
        id: label

        Ink {
            text: root.op.x ?? ""
            width: Math.min(implicitWidth, root.area.width - 20)
            elide: Text.ElideRight
            x: Math.max(8, Math.min(root.area.width - 8 - width, root.op.p[0] - (root.op.a === "meio" ? width / 2 : root.op.a === "dir" ? width : 0)))
            y: Math.max(0, Math.min(root.area.height - height, root.op.p[1] - baselineOffset))
        }
    }

    Component {
        id: picture

        Item {
            x: root.op.p[0]
            y: root.op.p[1]
            width: root.op.p[2] ?? 600
            height: root.op.p[3] ?? 400
            opacity: root.p

            Rectangle {
                visible: photo.status === Image.Ready
                anchors.centerIn: parent
                width: photo.paintedWidth
                height: photo.paintedHeight
                radius: 4
                color: "white"
            }
            Image {
                id: photo
                anchors.fill: parent
                source: "file://" + encodeURI(root.op.ficheiro).replace(/[#?]/g, encodeURIComponent)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                mipmap: true
                sourceSize.width: 1800
            }
        }
    }

    Component {
        id: fraction

        Item {
            readonly property real span: Math.max(num.implicitWidth, den.implicitWidth) + 16
            x: Math.max(pre.implicitWidth + 20, Math.min(root.area.width - 8 - span, root.op.p[0]))
            y: root.op.p[1]

            Ink {
                id: pre
                text: root.op.pre ?? ""
                x: -implicitWidth - 12
                y: -height / 2
            }
            Ink {
                id: num
                text: root.op.num ?? ""
                x: (parent.span - implicitWidth) / 2
                y: -height - 2
            }
            Rectangle {
                y: -1
                width: parent.span * root.p
                height: 2.5
                color: root.tint
            }
            Ink {
                id: den
                text: root.op.den ?? ""
                x: (parent.span - implicitWidth) / 2
                y: 4
            }
        }
    }
}
