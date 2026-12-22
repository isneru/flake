import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["timer"]
    readonly property var visual: ({ timer: Countdown.active && PaletteState.q === "" ? "TimerView" : "" })

    function dur(text) {
        const s = String(text).replace(/\s/g, "");
        let m;
        if (/^\d+$/.test(s))
            return parseInt(s) * 60;
        if ((m = /^(\d+)h(\d+)$/.exec(s)))
            return parseInt(m[1]) * 3600 + parseInt(m[2]) * 60;
        if (s && (m = /^(?:(\d+)h)?(?:(\d+)(?:m|min))?(?:(\d+)s)?$/.exec(s)))
            return parseInt(m[1] || 0) * 3600 + parseInt(m[2] || 0) * 60 + parseInt(m[3] || 0);
        return 0;
    }

    function rows(lv) {
        if (!Countdown.active)
            return [{ key: "pomodoro", label: "pomodoro" }].concat(["1m", "5m", "10m", "15m", "25m", "45m"].map(s => ({ key: "start:" + root.dur(s), label: s })));
        return [{ key: "toggle", label: Countdown.paused ? "resume" : "pause" }, { key: "add:60", label: "+1m" }, { key: "add:300", label: "+5m" }, { key: "stop", label: "stop" }];
    }

    function typed(lv, q) {
        const text = q.trim();
        const secs = root.dur(text);
        if (!secs)
            return [];
        return Countdown.active ? [{ key: "add:" + secs, label: "add " + text }] : [{ key: "start:" + secs, label: "start a " + text + " timer" }];
    }

    function header(lv) {
        return Countdown.active ? [{ type: "text", label: `${Countdown.title.toLowerCase()} ${Countdown.label}${Countdown.paused ? " (paused)" : ""}` }] : [];
    }

    function placeholder(lv) {
        return "length (12m, 1h30, 90s)";
    }

    function run(lv, it) {
        const k = it.key;
        if (k === "pomodoro")
            Countdown.start(Countdown.focusSecs, "focus");
        else if (k === "toggle")
            Countdown.toggle();
        else if (k === "stop")
            Countdown.stop();
        else if (k.startsWith("start:"))
            Countdown.start(parseInt(k.slice(6)), "timer");
        else if (k.startsWith("add:"))
            Countdown.extend(parseInt(k.slice(4)));
        PaletteState.close();
    }
}
