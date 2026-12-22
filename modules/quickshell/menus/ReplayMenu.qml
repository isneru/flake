import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["replay"]

    function secs(text) {
        const s = String(text).replace(/\s/g, "");
        const m = /^(?:(\d+)m)?(?:(\d+)s?)?$/.exec(s);
        if (!s || !m)
            return 0;
        const n = parseInt(m[1] || 0) * 60 + parseInt(m[2] || 0);
        return n >= 1 && n <= 120 ? n : 0;
    }

    function rows(lv) {
        return [["10", "10s"], ["30", "30s"], ["60", "1m"], ["120", "2m"]]
            .map(r => ({ key: r[0], label: "the last " + r[1] }));
    }

    function typed(lv, q) {
        const n = root.secs(q.trim());
        return n ? [{ key: String(n), label: "the last " + q.trim() }] : [];
    }

    function placeholder(lv) {
        return "length up to 2m (45, 90s, 1m30)";
    }

    function run(lv, it) {
        PaletteState.close();
        Quickshell.execDetached(["system-manager", "clip", it.key]);
    }
}
