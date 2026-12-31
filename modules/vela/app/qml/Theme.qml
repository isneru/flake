pragma Singleton
import QtQuick
import Vela.Core

QtObject {
    id: root

    readonly property var colors: Palette.colors
    readonly property bool solid: Palette.solid
    readonly property bool dark: (colors.scheme ?? "dark") !== "light"

    readonly property color accent: colors.accent ?? "#7fa8f5"
    readonly property color success: colors.success ?? "#4ec79b"
    readonly property color warning: colors.warning ?? "#e0a45e"
    readonly property color error: colors.error ?? "#ee7268"
    readonly property color info: colors.info ?? "#e294d2"

    readonly property color bg: colors.bg ?? "#11121a"
    readonly property color bgDim: colors.bgDim ?? "#0d0e14"
    readonly property color bgAlt: colors.bgAlt ?? "#1a1b26"
    readonly property color edge: colors.border ?? "#2a2b3a"
    readonly property color border: Qt.tint(bg, Qt.rgba(edge.r, edge.g, edge.b, 0.5))
    readonly property color fg: colors.fg ?? "#c8ccd8"
    readonly property color fgDim: colors.fgDim ?? "#8a8fa0"
    readonly property color fgMuted: colors.fgMuted ?? "#5a5f70"

    readonly property color red: colors.red ?? "#ee7268"
    readonly property color green: colors.green ?? "#4ec79b"
    readonly property color yellow: colors.yellow ?? "#e0a45e"
    readonly property color blue: colors.blue ?? "#7fa8f5"
    readonly property color magenta: colors.magenta ?? "#e294d2"
    readonly property color cyan: colors.cyan ?? "#5fc9d8"

    readonly property color number: readable(cyan)
    readonly property color time: readable(fgDim)
    readonly property color named: readable(blue)
    readonly property color kind: readable(green)

    readonly property var groupColors: [blue, green, yellow, magenta, cyan, red]

    readonly property string mono: colors.mono || "monospace"
    readonly property string sans: colors.sans || "Outfit"
    readonly property string icons: "lucide"
    readonly property int size: parseInt(colors.size ?? "0") || 16
    readonly property int sizeSmall: parseInt(colors.sizeSmall ?? "0") || Math.round(size * 0.9)
    readonly property int sizeTiny: Math.round(sizeSmall * 0.8)

    readonly property int radius: 10
    readonly property int inset: 6
    readonly property real flat: 0.8

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, solid ? 1 : a);
    }

    function raw(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function luminance(c) {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    function readable(c) {
        const paper = luminance(bg);
        for (let t = 0; t < 1; t += 0.1) {
            const out = Qt.tint(c, raw(fg, t));
            const ink = luminance(out);
            if ((Math.max(ink, paper) + 0.05) / (Math.min(ink, paper) + 0.05) >= 4.5)
                return out;
        }
        return fg;
    }

    function groupColor(name) {
        if (name === "claude")
            return accent;
        let h = 0;
        for (let i = 0; i < name.length; i++)
            h = (h * 31 + name.charCodeAt(i)) >>> 0;
        return groupColors[h % groupColors.length];
    }
}
