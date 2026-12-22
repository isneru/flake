import QtQuick
import "root:/singletons"

Item {
    id: root

    property string text: "00:00"
    property int dot: 8
    property int step: 11
    property color ink: Theme.fg
    property color track: Theme.alpha(Theme.fg, 0.07)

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
        ":": ["0", "0", "1", "0", "1", "0", "0"],
        " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"]
    })

    readonly property var columns: {
        const out = [];
        const chars = root.text.split("");
        chars.forEach((c, i) => {
            const g = root.glyphs[c] ?? root.glyphs["0"];
            for (let x = 0; x < g[0].length; x++)
                out.push(g.map(r => r[x] === "1"));
            if (i < chars.length - 1)
                out.push([false, false, false, false, false, false, false]);
        });
        return out;
    }

    implicitWidth: root.columns.length * root.step - (root.step - root.dot)
    implicitHeight: 7 * root.step - (root.step - root.dot)

    Repeater {
        model: root.columns.length * 7

        Rectangle {
            required property int index
            readonly property int col: Math.floor(index / 7)
            readonly property int row: index % 7
            x: col * root.step
            y: row * root.step
            width: root.dot
            height: root.dot
            color: root.columns[col]?.[row] ? root.ink : root.track
        }
    }
}
