import QtQuick
import QtQuick.Effects

Rectangle {
    id: root

    signal submitted(string password)
    signal powerRequested(string action)
    signal mediaRequested(string action)
    signal sessionRequested(int index)
    signal typed

    property string user: ""
    property string wallpaper: ""
    property int battery: -1
    property bool charging: false
    property string networkLabel: ""
    property bool busy: false
    property bool capsLock: false
    property string status: ""
    property string hint: ""
    property string since: ""
    property string batteryTime: ""
    property string eventLabel: "next"
    property string event: ""
    property string track: ""
    property string artist: ""
    property string artUrl: ""
    property bool playing: false
    property string weather: ""

    property string tag: "locked"
    property bool showPower: false
    property bool canSuspend: false
    property bool canReboot: false
    property bool canPowerOff: false
    property var sessions: []
    property int session: -1

    property color bg: "#11121a"
    property color bgDim: "#0d0e14"
    property color bgAlt: "#1c1d27"
    property color borderColor: "#2a2b3a"
    property color fg: "#c8ccd8"
    property color fgMuted: "#5a5f70"
    property color fgDim: "#9da2b3"
    property color accent: "#7fa8f5"
    property color red: "#ee7268"
    property color green: "#4ec79b"
    property color yellow: "#e0a45e"
    property color cyan: "#5fc9d8"
    property color blue: "#7fa8f5"
    property color magenta: "#e294d2"
    property string mono: "monospace"
    property int size: 18
    property int small: 16
    property bool solid: false
    property real drift: 0
    property bool backdrop: true
    property alias decor: decorSlot.data
    readonly property alias length: field.length

    function focusField(): void {
        field.forceActiveFocus();
    }

    function nextSession(): void {
        if (root.sessions.length < 2)
            return;
        const at = root.sessions.findIndex(s => s.index === root.session);
        root.sessionRequested(root.sessions[(at + 1) % root.sessions.length].index);
    }

    function clearField(): void {
        field.text = "";
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    component DotText: Item {
        id: dt

        property string text: "00:00"
        property int dot: 8
        property int step: 11
        property color ink: root.fg
        property color track: root.alpha(root.fg, 0.07)

        readonly property var glyphs: ({
            "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
            "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
            "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
            "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
            "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
            "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
            "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
            "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
            "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
            "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
            ":": ["0", "0", "1", "0", "1", "0", "0"]
        })
        readonly property var columns: {
            const out = [];
            const chars = dt.text.split("");
            chars.forEach((c, i) => {
                const g = dt.glyphs[c] ?? dt.glyphs["0"];
                for (let x = 0; x < g[0].length; x++)
                    out.push(g.map(r => r[x] === "1"));
                if (i < chars.length - 1)
                    out.push([false, false, false, false, false, false, false]);
            });
            return out;
        }

        implicitWidth: dt.columns.length * dt.step - (dt.step - dt.dot)
        implicitHeight: 7 * dt.step - (dt.step - dt.dot)

        Repeater {
            model: dt.columns.length * 7

            Rectangle {
                required property int index
                readonly property int col: Math.floor(index / 7)
                readonly property int row: index % 7
                x: col * dt.step
                y: row * dt.step
                width: dt.dot
                height: dt.dot
                color: dt.columns[col]?.[row] ? dt.ink : dt.track
            }
        }
    }

    property date now: new Date()
    property int dots: 1

    onBusyChanged: root.dots = 1
    onStatusChanged: if (root.status) {
        shake.restart();
    }

    Timer {
        interval: 300
        running: root.busy
        repeat: true
        onTriggered: root.dots = root.dots % 3 + 1
    }

    TextMetrics {
        id: cell
        font.family: root.mono
        font.pixelSize: root.small
        text: " "
    }

    readonly property color batteryFg: {
        if (root.battery < 0)
            return root.fgMuted;
        if (root.charging)
            return root.green;
        if (root.battery <= 15)
            return root.red;
        if (root.battery <= 30)
            return root.yellow;
        return root.fg;
    }

    color: root.backdrop ? root.bg : "transparent"

    Image {
        anchors.fill: parent
        visible: root.backdrop
        source: root.wallpaper ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, root.solid ? 0.6 : 0.4)
    }

    Item {
        visible: !root.solid
        x: -root.fall
        y: 32
        width: root.fall + root.margin + 640
        height: parent.height - 64

        RectangularShadow {
            anchors.fill: parent
            anchors.rightMargin: 120
            radius: 240
            blur: 320
            spread: 0
            color: root.alpha(root.bgDim, 0.85)
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    readonly property int margin: 72
    readonly property int fall: 340

    Item {
        anchors.fill: parent
        transform: Translate {
            y: root.drift
        }

        Item {
            id: decorSlot
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 168 + root.size + 12
            height: 200
        }

        Row {
            x: root.margin
            y: 92
            spacing: cell.advanceWidth

            Text {
                text: root.tag
                color: root.accent
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Text {
                visible: root.since !== ""
                text: "since " + root.since
                color: root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }
        }

        Row {
            x: root.margin - (root.showPower ? Math.round(root.small * 0.6) : 0)
            y: 116
            spacing: root.showPower ? 4 : 16

            Text {
                visible: !root.showPower && root.battery >= 0
                text: `battery ${root.charging ? "+" : ""}${root.battery}%` + (root.batteryTime ? `, ${root.batteryTime}` : "")
                color: root.batteryFg
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Text {
                visible: !root.showPower
                text: root.networkLabel || "offline"
                color: root.networkLabel ? root.fg : root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Repeater {
                model: root.showPower ? [
                    { key: "suspend", on: root.canSuspend },
                    { key: "reboot", on: root.canReboot },
                    { key: "poweroff", on: root.canPowerOff }
                ].filter(a => a.on) : []

                Rectangle {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: label.implicitWidth + Math.round(root.small * 1.2)
                    implicitHeight: Math.round(root.small * 1.8)
                    color: power.containsMouse ? root.bgAlt : "transparent"

                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: parent.modelData.key
                        color: power.containsMouse ? root.fg : root.fgDim
                        font.family: root.mono
                        font.pixelSize: root.small
                        renderType: Text.NativeRendering
                    }

                    MouseArea {
                        id: power
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.powerRequested(parent.modelData.key)
                    }
                }
            }
        }

        Row {
            x: root.margin - Math.round(root.small * 0.6)
            y: 374
            visible: root.sessions.length > 1
            spacing: 4

            Repeater {
                model: root.sessions

                Rectangle {
                    required property var modelData
                    readonly property bool here: modelData.index === root.session
                    implicitWidth: sessionName.implicitWidth + Math.round(root.small * 1.2)
                    implicitHeight: Math.round(root.small * 1.8)
                    color: sessionArea.containsMouse ? root.bgAlt : "transparent"

                    Text {
                        id: sessionName
                        anchors.centerIn: parent
                        text: parent.modelData.name
                        color: parent.here ? root.accent : sessionArea.containsMouse ? root.fg : root.fgDim
                        font.family: root.mono
                        font.pixelSize: root.small
                        renderType: Text.NativeRendering
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: parent.here
                        width: sessionName.implicitWidth
                        height: 2
                        color: root.accent
                    }

                    MouseArea {
                        id: sessionArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sessionRequested(parent.modelData.index)
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: Math.round(root.small * 0.4)
                text: "[tab]"
                color: root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }
        }

        DotText {
            x: root.margin
            y: 184
            text: Qt.formatDateTime(root.now, "HH:mm")
            dot: 14
            step: 18
            ink: root.fg
            track: root.alpha(root.fg, 0.06)
        }

        Text {
            x: root.margin
            y: 334
            text: Qt.formatDateTime(root.now, "dddd d MMMM").toLowerCase()
            color: root.fgMuted
            font.family: root.mono
            font.pixelSize: root.small
            renderType: Text.NativeRendering
        }

        Column {
            x: root.margin
            y: 382
            width: parent.width - 2 * root.margin
            spacing: 6

            Row {
                visible: root.event !== ""

                Text {
                    text: root.eventLabel.padEnd(8)
                    color: root.fgMuted
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }

                Text {
                    width: Math.min(implicitWidth, parent.parent.width - x)
                    text: root.event
                    color: root.fg
                    elide: Text.ElideRight
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }
            }

            Row {
                visible: root.weather !== ""

                Text {
                    text: "weather".padEnd(8)
                    color: root.fgMuted
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }

                Text {
                    text: root.weather
                    color: root.fg
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }
            }

            Item {
                visible: root.track !== ""
                width: parent.width
                height: media.height + 28

                Row {
                    id: media
                    y: 28
                    spacing: 24

                    Canvas {
                        id: artDots
                        readonly property int grid: 32
                        readonly property int step: 7
                        property bool ready: false
                        visible: ready
                        anchors.bottom: parent.bottom
                        width: grid * step
                        height: grid * step
                        renderStrategy: Canvas.Cooperative

                        onImageLoaded: requestPaint()
                        Component.onCompleted: if (root.artUrl) loadImage(root.artUrl)

                        Connections {
                            target: root
                            function onArtUrlChanged() {
                                artDots.ready = false;
                                if (root.artUrl)
                                    artDots.loadImage(root.artUrl);
                            }
                        }

                        Image {
                            id: probe
                            visible: false
                            source: root.artUrl
                            asynchronous: true
                            onStatusChanged: if (status === Image.Ready) artDots.requestPaint()
                        }

                        function tone(r, g, b, t) {
                            const ink = root.fg, mid = root.fgMuted;
                            const hi = Math.max(r, g, b), lo = Math.min(r, g, b);
                            if (hi <= 0 || (hi - lo) / hi < 0.25)
                                return Qt.rgba(mid.r + (ink.r - mid.r) * t, mid.g + (ink.g - mid.g) * t, mid.b + (ink.b - mid.b) * t, 1);
                            const c = Qt.rgba(r / 255, g / 255, b / 255, 1);
                            const inks = [root.red, root.yellow, root.green, root.cyan, root.blue, root.magenta, root.accent];
                            let best = inks[0], d = 2;
                            for (const k of inks) {
                                const e = Math.abs(k.hsvHue - c.hsvHue);
                                const w = Math.min(e, 1 - e);
                                if (k.hsvHue >= 0 && w < d) {
                                    d = w;
                                    best = k;
                                }
                            }
                            return best;
                        }

                        function crop(ctx) {
                            const W = probe.implicitWidth, H = probe.implicitHeight;
                            const sw = 144, sh = Math.round(144 * H / W);
                            ctx.drawImage(root.artUrl, 0, 0, sw, sh);
                            const px = ctx.getImageData(0, 0, sw, sh).data;
                            const lit = (x, y) => {
                                const i = (y * sw + x) * 4;
                                return (px[i] + px[i + 1] + px[i + 2]) / 765 > 0.06 ? 1 : 0;
                            };
                            const rowOn = y => {
                                let n = 0;
                                for (let x = 0; x < sw; x++)
                                    n += lit(x, y);
                                return n > sw * 0.1;
                            };
                            const colOn = (x, y0, y1) => {
                                let n = 0;
                                for (let y = y0; y <= y1; y++)
                                    n += lit(x, y);
                                return n > (y1 - y0 + 1) * 0.1;
                            };
                            let top = 0, bottom = sh - 1;
                            while (top < bottom && !rowOn(top))
                                top++;
                            while (bottom > top && !rowOn(bottom))
                                bottom--;
                            let left = 0, right = sw - 1;
                            while (left < right && !colOn(left, top, bottom))
                                left++;
                            while (right > left && !colOn(right, top, bottom))
                                right--;
                            const k = W / sw;
                            const side = Math.floor(Math.min(W, H, Math.min(right - left + 1, bottom - top + 1) * k));
                            const cx = (left + right + 1) / 2 * k, cy = (top + bottom + 1) / 2 * k;
                            return { x: Math.floor(Math.max(0, Math.min(W - side, cx - side / 2))), y: Math.floor(Math.max(0, Math.min(H - side, cy - side / 2))), side: side };
                        }

                        onPaint: {
                            const ctx = getContext("2d");
                            const n = grid;
                            if (!root.artUrl) {
                                ctx.clearRect(0, 0, width, height);
                                return;
                            }
                            if (!isImageLoaded(root.artUrl) || probe.status !== Image.Ready || probe.implicitWidth <= 0)
                                return;
                            let px;
                            try {
                                const c = crop(ctx);
                                ctx.clearRect(0, 0, width, height);
                                ctx.drawImage(root.artUrl, c.x, c.y, c.side, c.side, 0, 0, n, n);
                                px = ctx.getImageData(0, 0, n, n).data;
                            } catch (e) {
                                ctx.clearRect(0, 0, width, height);
                                return;
                            }
                            ctx.clearRect(0, 0, width, height);
                            const lum = [];
                            for (let i = 0; i < n * n; i++)
                                lum.push((0.2126 * px[i * 4] + 0.7152 * px[i * 4 + 1] + 0.0722 * px[i * 4 + 2]) / 255);
                            const sorted = lum.slice().sort((a, b) => a - b);
                            const lo = sorted[Math.floor(sorted.length * 0.02)], hi = sorted[Math.floor(sorted.length * 0.98)];
                            for (let i = 0; i < n * n; i++) {
                                const l = Math.max(0, Math.min(0.999, (lum[i] - lo) / Math.max(0.05, hi - lo)));
                                const level = Math.min(3, Math.floor(l * 4));
                                const x = (i % n) * step, y = Math.floor(i / n) * step;
                                if (level === 0) {
                                    ctx.fillStyle = root.alpha(root.fg, 0.07);
                                    ctx.fillRect(x + 2, y + 2, 2, 2);
                                    continue;
                                }
                                const sz = [0, 2, 4, 5][level];
                                ctx.fillStyle = tone(px[i * 4], px[i * 4 + 1], px[i * 4 + 2], (l - 0.25) / 0.75);
                                ctx.fillRect(x + (6 - sz) / 2, y + (6 - sz) / 2, sz, sz);
                            }
                            ready = true;
                        }
                    }

                    Column {
                        anchors.bottom: parent.bottom
                        width: Math.min(520, media.parent.width - x)
                        spacing: 4

                        Text {
                            width: Math.min(implicitWidth, parent.width)
                            text: root.track
                            color: root.fg
                            elide: Text.ElideRight
                            font.family: root.mono
                            font.pixelSize: root.size
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: Math.min(implicitWidth, parent.width)
                            visible: text !== ""
                            text: root.artist
                            color: root.fgMuted
                            elide: Text.ElideRight
                            font.family: root.mono
                            font.pixelSize: root.small
                            renderType: Text.NativeRendering
                        }

                        Row {
                            topPadding: 8
                            spacing: 16

                            Repeater {
                                model: [
                                    { key: "previous", glyph: "skip-back" },
                                    { key: "toggle", glyph: root.playing ? "pause" : "play" },
                                    { key: "next", glyph: "skip-forward" }
                                ]

                                Text {
                                    required property var modelData
                                    text: modelData.glyph
                                    color: control.containsMouse ? root.accent : root.fg
                                    font.family: "lucide"
                                    font.pixelSize: Math.round(root.small * 1.4)
                                    renderType: Text.NativeRendering

                                    MouseArea {
                                        id: control
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.mediaRequested(parent.modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 168
            text: root.user + ":"
            color: root.fgMuted
            font.family: root.mono
            font.pixelSize: root.size
            renderType: Text.NativeRendering
        }

        Item {
            id: line
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 108
            width: Math.min(440, parent.width - 2 * root.margin)
            height: 44
            transform: Translate {
                id: nudge
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -10; duration: 40 }
                NumberAnimation { target: nudge; property: "x"; to: 10; duration: 70 }
                NumberAnimation { target: nudge; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 4; duration: 50 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 40 }
            }

            TextInput {
                id: field
                anchors.fill: parent
                opacity: 0
                cursorVisible: false
                enabled: !root.busy
                echoMode: TextInput.Password
                passwordCharacter: "*"
                color: root.fg
                font.family: root.mono
                font.pixelSize: root.size
                renderType: Text.NativeRendering
                onAccepted: if (text !== "") root.submitted(text)
                Keys.onPressed: event => {
                    root.typed();
                    event.accepted = false;
                }
                Keys.onEscapePressed: text = ""
                Keys.onTabPressed: root.nextSession()
            }
        }

        Row {
            id: statusLine
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64
            spacing: 10

            Text {
                width: Math.min(300, root.width - 2 * root.margin)
                text: root.status || (root.busy ? "checking" + ".".repeat(root.dots) : root.capsLock ? "caps lock is on" : "")
                color: root.status ? root.red : root.capsLock && !root.busy ? root.yellow : root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }
        }

        Text {
            x: root.margin
            anchors.top: statusLine.bottom
            anchors.topMargin: 4
            width: parent.width - 2 * root.margin
            text: root.hint
            visible: text !== ""
            wrapMode: Text.Wrap
            color: root.yellow
            font.family: root.mono
            font.pixelSize: root.small
            renderType: Text.NativeRendering
        }
    }
}
