import QtQuick
import "root:/singletons"

Item {
    id: root

    property double dayStart: 0
    property int slots: 96
    property int gap: 18
    property int rainRows: 4
    property int now: -1

    readonly property var temps: {
        const out = [];
        for (const h of Weather.today) {
            const k = Math.round((new Date(h.time).getTime() - root.dayStart) / 900000);
            if (k >= 0 && k < root.slots)
                out.push({ k: k, temp: h.temp, rain: h.rain });
        }
        return out;
    }
    readonly property real lo: root.temps.length ? Math.min(...root.temps.map(t => t.temp)) - 1 : 0
    readonly property real hi: root.temps.length ? Math.max(...root.temps.map(t => t.temp)) + 1 : 1
    readonly property int curveH: root.height - root.rainRows * 6 - 18

    readonly property var curve: {
        const out = [];
        const t = root.temps;
        for (let i = 0; i < t.length; i++) {
            const next = t[i + 1];
            const span = next ? next.k - t[i].k : 1;
            for (let j = 0; j < span; j++)
                out.push({ k: t[i].k + j, temp: next ? t[i].temp + (next.temp - t[i].temp) * j / span : t[i].temp });
        }
        return out;
    }

    function yOf(temp) {
        return 14 + root.curveH * (1 - (temp - root.lo) / Math.max(1, root.hi - root.lo));
    }

    readonly property var peak: root.temps.reduce((a, b) => !a || b.temp > a.temp ? b : a, null)
    readonly property var low: root.temps.reduce((a, b) => !a || b.temp < a.temp ? b : a, null)

    Repeater {
        model: root.curve

        Rectangle {
            required property var modelData
            x: modelData.k * root.gap + (root.gap - 3) / 2
            y: root.yOf(modelData.temp) - 1.5
            width: 3
            height: 3
            color: Theme.alpha(Theme.fg, modelData.k < root.now ? 0.2 : 0.5)
        }
    }

    Repeater {
        model: root.temps.filter(t => t.rain >= 15)

        Item {
            id: hour
            required property var modelData
            readonly property int lit: Math.max(1, Math.round(modelData.rain / 100 * root.rainRows))

            Repeater {
                model: root.rainRows

                Rectangle {
                    required property int index
                    x: hour.modelData.k * root.gap + (root.gap - 4) / 2
                    y: root.height - (index + 1) * 6
                    width: 4
                    height: 4
                    color: index < hour.lit ? Theme.alpha(Theme.info, hour.modelData.k + 4 <= root.now ? 0.35 : 0.8) : Theme.alpha(Theme.fg, 0.08)
                }
            }
        }
    }

    Repeater {
        model: [root.peak, root.low].filter((t, i, a) => t && a.indexOf(t) === i)

        Text {
            required property var modelData
            required property int index
            x: Math.max(0, Math.min(root.width - implicitWidth, modelData.k * root.gap + root.gap / 2 - implicitWidth / 2))
            y: index === 0 ? root.yOf(modelData.temp) - implicitHeight - 2 : root.yOf(modelData.temp) + 4
            text: Math.round(modelData.temp) + "°"
            color: Theme.fgDim
            font.family: Theme.themeMono
            font.pixelSize: Theme.themeSizeSmall
            renderType: Text.NativeRendering
        }
    }
}
