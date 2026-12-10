import QtQuick
import Vela.Core

Item {
    id: overlay

    required property var win
    property var hints: []
    property real zoom: 1
    property string target: "normal"
    property string args: ""
    property var opts: ({})
    property var page: null
    property string digits: ""
    property string filter: ""

    visible: hints.length > 0

    readonly property var shown: {
        const words = filter.toLowerCase().split(/\s+/).filter(w => w);
        const out = [];
        const width = String(hints.length).length;
        for (let i = 0; i < hints.length; i++) {
            const h = hints[i];
            const label = String(i + 1).padStart(width, "0");
            if (digits && !label.startsWith(digits))
                continue;
            if (words.length && !words.every(w => (h.text + " " + h.href).toLowerCase().indexOf(w) >= 0))
                continue;
            out.push({
                index: i,
                label: label,
                hint: h
            });
        }
        return out;
    }

    function start(list, z, tgt, a, o, p) {
        hints = list;
        zoom = z;
        target = tgt;
        args = a;
        opts = o;
        page = p;
        digits = "";
        filter = "";
    }

    function stop() {
        hints = [];
        page = null;
        if (win.mode === "hint")
            win.mode = "normal";
    }

    function follow(item) {
        const p = page;
        const rapid = opts.rapid;
        if (!rapid)
            stop();
        else {
            digits = "";
            filter = "";
        }
        win.followHint(p, item.hint, item.index, target, args, opts);
    }

    function check() {
        const s = shown;
        if (s.length === 0) {
            return;
        }
        if (digits && s.length === 1 && s[0].label === digits) {
            follow(s[0]);
            return;
        }
        if (!digits && filter && s.length === 1)
            follow(s[0]);
    }

    function press(key) {
        if (key === "<Escape>") {
            stop();
            return;
        }
        if (key === "<Return>") {
            const s = shown;
            if (s.length)
                follow(s[0]);
            return;
        }
        if (key === "<Backspace>") {
            if (digits)
                digits = digits.slice(0, -1);
            else
                filter = filter.slice(0, -1);
            return;
        }
        if (key === " ")
            key = " ";
        if (key.length !== 1)
            return;
        if (/[0-9]/.test(key))
            digits += key;
        else
            filter += key;
        check();
    }

    Repeater {
        model: overlay.shown

        Rectangle {
            id: chip

            required property var modelData

            x: Math.max(0, Math.min(overlay.width - width, modelData.hint.x * overlay.zoom - 2))
            y: Math.max(0, Math.min(overlay.height - height, modelData.hint.y * overlay.zoom - 2))
            width: tag.implicitWidth + 8
            height: tag.implicitHeight + 2
            radius: 4
            color: Theme.accent
            border.width: 1
            border.color: Theme.raw(Theme.bg, 0.6)

            Text {
                id: tag
                anchors.centerIn: parent
                textFormat: Text.StyledText
                text: overlay.digits ? "<font color='" + Theme.raw(Theme.bg, 0.55) + "'>" + overlay.digits + "</font>" + chip.modelData.label.slice(overlay.digits.length) : chip.modelData.label
                color: Theme.bg
                font.family: Theme.mono
                font.pixelSize: Theme.sizeTiny
                font.weight: Font.Bold
            }
        }
    }

    Rectangle {
        visible: overlay.filter !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        width: filterText.implicitWidth + 24
        height: filterText.implicitHeight + 12
        radius: Theme.radius - 2
        color: Theme.bgDim
        border.width: 1
        border.color: Theme.border

        Text {
            id: filterText
            anchors.centerIn: parent
            text: "filter  " + overlay.filter
            color: Theme.fg
            font.family: Theme.mono
            font.pixelSize: Theme.sizeSmall
        }
    }
}
