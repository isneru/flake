import QtQuick
import "root:/singletons"

Led {
    id: root

    property var data: []
    property string field: ""
    property string lineField: ""
    property real lo: 0
    property real peak: 100
    property int slots: 60
    property color tint: Theme.accent
    property color lineTint: Theme.fgDim
    property real mark: -1
    property color markTint: Theme.error
    property var tintOf: null
    property var densityOf: null

    function norm(v) {
        return Math.max(0, Math.min(1, (v - lo) / Math.max(1e-9, peak - lo)));
    }

    function at(v) {
        return lift + barH * (1 - norm(v));
    }

    outline: false
    interactive: false
    segments: {
        const recent = data.slice(-slots);
        const out = [];
        for (let k = 0; k < slots; k++) {
            const d = recent[k - (slots - recent.length)] ?? null;
            const seg = { start: k / slots, end: (k + 1) / slots, color: d && tintOf ? tintOf(d) : tint, density: d && densityOf ? densityOf(d) : 0.55, gain: 1, fill: d ? norm(d[field]) : 0 };
            if (mark >= 0) {
                seg.line = norm(mark);
                seg.lineColor = markTint;
            } else if (lineField !== "" && d) {
                seg.line = norm(d[lineField]);
                seg.lineColor = lineTint;
            }
            out.push(seg);
        }
        return out;
    }
}
