import QtQuick
import "root:/singletons"

Row {
    id: root

    property var items: []
    property real budget: 0
    readonly property int weeks: 6
    readonly property int dot: 5
    readonly property int step: 8

    spacing: 24

    readonly property var fit: {
        for (let n = Math.min(6, root.items.length); n > 0; n--) {
            const w = Math.max(...root.items.slice(0, n).map(d => root.widthOf(d)));
            if (n * w + (n - 1) * root.spacing <= root.budget)
                return { n: n, w: w };
        }
        return { n: 0, w: 0 };
    }
    readonly property var shown: root.items.slice(0, root.fit.n)

    FontMetrics {
        id: metrics
        font.family: Theme.themeMono
        font.pixelSize: Theme.themeSizeSmall
    }

    function widthOf(d) {
        const labels = [d.code, d.title.toLowerCase(), Desktop.untilText(d.due)];
        return Math.ceil(Math.max(7 * root.step, ...labels.map(t => metrics.advanceWidth(t))));
    }

    function tintOf(d) {
        const h = (d.due - Desktop.now) / 3600000;
        return h < 24 ? Theme.error : h < 72 ? Theme.warning : Theme.accent;
    }

    Repeater {
        model: root.shown

        Column {
            id: col
            required property var modelData
            readonly property int days: Math.max(0, Math.ceil((modelData.due - Desktop.now) / 86400000))
            readonly property color tint: root.tintOf(modelData)
            width: root.fit.w
            spacing: 4

            Item {
                width: 7 * root.step
                height: root.weeks * root.step

                Repeater {
                    model: 7 * root.weeks

                    Rectangle {
                        required property int index
                        x: (index % 7) * root.step
                        y: (root.weeks - 1 - Math.floor(index / 7)) * root.step
                        width: root.dot
                        height: root.dot
                        color: index < col.days ? col.tint : Theme.alpha(Theme.fg, 0.1)
                    }
                }
            }

            Text {
                text: col.modelData.code
                color: Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSizeSmall
                renderType: Text.NativeRendering
            }

            FadeText {
                width: Math.min(implicitWidth, col.width)
                height: implicitHeight
                text: col.modelData.title.toLowerCase()
                color: Theme.fgDim
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSizeSmall
            }

            FadeText {
                width: Math.min(implicitWidth, col.width)
                height: implicitHeight
                text: Desktop.untilText(col.modelData.due)
                color: col.tint
                font.family: Theme.themeMono
                font.pixelSize: Theme.themeSizeSmall
            }
        }
    }
}
