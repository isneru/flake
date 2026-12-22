import QtQuick
import "root:/singletons"

Item {
    id: root

    property string source: ""
    property color tint: Theme.accent
    readonly property bool ready: root.path !== "" && mark.status === Image.Ready
    readonly property int grid: 48
    property string path: ""
    property string box: ""

    onSourceChanged: {
        root.path = "";
        root.load();
    }

    function load() {
        if (!root.source)
            return;
        reader.loadImage(root.source, Qt.size(root.grid, root.grid));
        reader.requestPaint();
    }

    function trace(px) {
        const n = root.grid, all = n * n;
        const solid = [], counts = {};
        let common = 0, most = 0, area = 0, x0 = n, y0 = n, x1 = -1, y1 = -1;
        for (let i = 0; i < all; i++) {
            solid.push(px[i * 4 + 3] > 127);
            if (!solid[i])
                continue;
            const key = (px[i * 4] & 240) << 16 | (px[i * 4 + 1] & 240) << 8 | px[i * 4 + 2] & 240;
            counts[key] = (counts[key] ?? 0) + 1;
            if (counts[key] > most) {
                most = counts[key];
                common = key;
            }
            const x = i % n, y = Math.floor(i / n);
            area++;
            x0 = Math.min(x0, x);
            x1 = Math.max(x1, x);
            y0 = Math.min(y0, y);
            y1 = Math.max(y1, y);
        }
        if (!area)
            return;
        let shape = solid;
        if (area / ((x1 - x0 + 1) * (y1 - y0 + 1)) > 0.72) {
            const cut = solid.map((s, i) => s && Math.abs(px[i * 4] - (common >> 16)) + Math.abs(px[i * 4 + 1] - (common >> 8 & 255)) + Math.abs(px[i * 4 + 2] - (common & 255)) > 96);
            const inner = root.unrim(cut, solid);
            if (inner.filter(v => v).length > all * 0.03)
                shape = inner;
        }
        let d = "";
        x0 = y0 = n;
        x1 = y1 = -1;
        for (let i = 0; i < all; i++) {
            if (!shape[i])
                continue;
            const x = i % n, y = Math.floor(i / n);
            d += `M${x} ${y}h1v1h-1z`;
            x0 = Math.min(x0, x);
            x1 = Math.max(x1, x);
            y0 = Math.min(y0, y);
            y1 = Math.max(y1, y);
        }
        const w = x1 - x0 + 1, h = y1 - y0 + 1, side = Math.max(w, h);
        root.box = `${x0 - (side - w) / 2} ${y0 - (side - h) / 2} ${side} ${side}`;
        root.path = d;
    }

    function unrim(cut, solid) {
        const n = root.grid, seen = [], out = cut.slice();
        const bare = (x, y) => x < 0 || y < 0 || x >= n || y >= n || !solid[y * n + x];
        const edge = i => {
            const x = i % n, y = Math.floor(i / n);
            return bare(x - 3, y) || bare(x + 3, y) || bare(x, y - 3) || bare(x, y + 3);
        };
        for (let i = 0; i < cut.length; i++) {
            if (!cut[i] || seen[i])
                continue;
            const part = [i];
            seen[i] = true;
            for (let k = 0; k < part.length; k++) {
                const x = part[k] % n, y = Math.floor(part[k] / n);
                for (let dy = -1; dy <= 1; dy++) {
                    for (let dx = -1; dx <= 1; dx++) {
                        const j = (y + dy) * n + x + dx;
                        if (bare(x + dx, y + dy) || !cut[j] || seen[j])
                            continue;
                        seen[j] = true;
                        part.push(j);
                    }
                }
            }
            if (part.every(edge))
                part.forEach(j => out[j] = false);
        }
        return out;
    }

    Canvas {
        id: reader
        width: root.grid
        height: root.grid
        opacity: 0
        renderStrategy: Canvas.Cooperative

        onImageLoaded: requestPaint()
        Component.onCompleted: root.load()

        onPaint: {
            if (!root.source || !isImageLoaded(root.source))
                return;
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.drawImage(root.source, 0, 0, width, height);
            root.trace(ctx.getImageData(0, 0, width, height).data);
        }
    }

    Image {
        id: mark
        anchors.fill: parent
        source: root.path ? `data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="${root.box}"><path fill="${root.tint}" d="${root.path}"/></svg>`)}` : ""
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        smooth: true
        mipmap: true
    }
}
