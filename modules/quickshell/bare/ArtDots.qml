import QtQuick
import "root:/singletons"

Row {
    id: root

    property var player: BareState.mediaToggle
    readonly property bool playing: !!root.player?.isPlaying
    readonly property string art: root.player?.trackArtUrl ?? ""
    readonly property int grid: 32
    readonly property int step: 7
    property bool ready: false

    readonly property color ink: Theme.fg
    readonly property color mid: Theme.fgMuted
    readonly property color track: Theme.alpha(Theme.fg, 0.07)
    readonly property var inks: [Theme.ansiRed, Theme.ansiYellow, Theme.ansiGreen, Theme.ansiCyan, Theme.ansiBlue, Theme.ansiMagenta, Theme.accent]

    visible: opacity > 0
    opacity: root.playing && root.ready ? 1 : 0
    spacing: 24
    layoutDirection: Qt.RightToLeft

    Behavior on opacity {
        NumberAnimation { duration: Motion.enter; easing.type: Motion.curve }
    }

    onArtChanged: {
        if (root.art)
            dots.loadImage(root.art);
    }
    onInkChanged: dots.requestPaint()
    onMidChanged: dots.requestPaint()
    onInksChanged: dots.requestPaint()

    function tone(r, g, b, t) {
        const hi = Math.max(r, g, b), lo = Math.min(r, g, b);
        if (hi <= 0 || (hi - lo) / hi < 0.25)
            return Qt.rgba(root.mid.r + (root.ink.r - root.mid.r) * t, root.mid.g + (root.ink.g - root.mid.g) * t, root.mid.b + (root.ink.b - root.mid.b) * t, 1);
        const c = Qt.rgba(r / 255, g / 255, b / 255, 1);
        let best = root.inks[0], d = 2;
        for (const k of root.inks) {
            const e = Math.abs(k.hsvHue - c.hsvHue);
            const w = Math.min(e, 1 - e);
            if (k.hsvHue >= 0 && w < d) {
                d = w;
                best = k;
            }
        }
        return best;
    }

    Image {
        id: probe
        visible: false
        source: root.art
        asynchronous: true
        onStatusChanged: if (status === Image.Ready) dots.requestPaint()
    }

    function crop(ctx) {
        const W = probe.implicitWidth, H = probe.implicitHeight;
        const sw = 144, sh = Math.round(144 * H / W);
        ctx.drawImage(root.art, 0, 0, sw, sh);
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

    Canvas {
        id: dots
        anchors.bottom: parent.bottom
        width: root.grid * root.step
        height: root.grid * root.step
        renderStrategy: Canvas.Cooperative

        onImageLoaded: requestPaint()
        Component.onCompleted: if (root.art) loadImage(root.art)

        onPaint: {
            const ctx = getContext("2d");
            const n = root.grid;
            if (!root.art) {
                ctx.clearRect(0, 0, width, height);
                return;
            }
            if (!isImageLoaded(root.art) || probe.status !== Image.Ready || probe.implicitWidth <= 0)
                return;
            let px;
            try {
                const c = root.crop(ctx);
                ctx.clearRect(0, 0, width, height);
                ctx.drawImage(root.art, c.x, c.y, c.side, c.side, 0, 0, n, n);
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
                const x = (i % n) * root.step, y = Math.floor(i / n) * root.step;
                if (level === 0) {
                    ctx.fillStyle = root.track;
                    ctx.fillRect(x + 2, y + 2, 2, 2);
                    continue;
                }
                const s = [0, 2, 4, 5][level];
                ctx.fillStyle = root.tone(px[i * 4], px[i * 4 + 1], px[i * 4 + 2], (l - 0.25) / 0.75);
                ctx.fillRect(x + (6 - s) / 2, y + (6 - s) / 2, s, s);
            }
            root.ready = true;
        }
    }

    Column {
        anchors.bottom: parent.bottom
        spacing: 4

        FadeText {
            anchors.right: parent.right
            width: Math.min(implicitWidth, 520)
            height: implicitHeight
            text: BareState.bareTitle(root.player?.trackTitle ?? "", root.player?.trackArtist ?? "")
            color: Theme.fg
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSize
        }

        FadeText {
            anchors.right: parent.right
            width: Math.min(implicitWidth, 520)
            height: implicitHeight
            text: root.player?.trackArtist ?? ""
            color: Theme.fgDim
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSizeSmall
        }
    }
}
