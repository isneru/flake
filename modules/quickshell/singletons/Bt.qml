pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

Singleton {
    id: root

    readonly property var macRe: /^([0-9a-f]{2}[-:]){5}[0-9a-f]{2}$/i

    readonly property var kinds: ({
            "audio-card": "speaker",
            "audio-headphones": "headphones",
            "audio-headset": "headset",
            "audio-speakers": "speaker",
            "camera-photo": "camera",
            "camera-video": "camera",
            "computer": "computer",
            "input-gaming": "controller",
            "input-keyboard": "keyboard",
            "input-mouse": "mouse",
            "input-tablet": "tablet",
            "modem": "modem",
            "multimedia-player": "media player",
            "network-wireless": "network device",
            "phone": "phone",
            "printer": "printer",
            "scanner": "scanner"
        })

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property int discoverWindow: 180
    property real discoverUntil: 0
    property int discoverLeft: 0

    function named(d) {
        const n = d?.name || d?.deviceName || "";
        return n && !root.macRe.test(n) ? n : "";
    }

    function display(d) {
        return root.named(d) || root.kinds[d?.icon ?? ""] || "unknown device";
    }

    function tail(d) {
        if (root.named(d))
            return "";
        const a = d?.address ?? "";
        return a.length >= 5 ? a.slice(-5) : a;
    }

    function clock(s) {
        const t = Math.max(0, Math.round(s));
        return Math.floor(t / 60) + ":" + ("0" + t % 60).slice(-2);
    }

    function setDiscoverable(on) {
        const a = root.adapter;
        if (!a)
            return;
        if (!on) {
            a.discoverable = false;
            a.pairable = false;
            return;
        }
        root.discoverUntil = Date.now() + root.discoverWindow * 1000;
        a.discoverableTimeout = root.discoverWindow;
        a.pairableTimeout = root.discoverWindow;
        a.pairable = true;
        a.discoverable = true;
        root.tick();
    }

    function pair(d) {
        if (root.adapter)
            root.adapter.pairable = true;
        d.pair();
    }

    function tick() {
        root.discoverLeft = root.discoverUntil > Date.now()
            ? Math.round((root.discoverUntil - Date.now()) / 1000)
            : 0;
    }

    function retime() {
        const a = root.adapter;
        if (!(a?.discoverable ?? false)) {
            root.discoverUntil = 0;
            root.discoverLeft = 0;
            return;
        }
        if (root.discoverUntil <= Date.now())
            root.discoverUntil = Date.now() + (a.discoverableTimeout ?? 0) * 1000;
        root.tick();
    }

    readonly property var buds: Bluetooth.devices.values.find(d => d.connected && /^(nothing|cmf)\b/i.test(d.name ?? "")) ?? null
    readonly property var noiseModes: [[5, "off"], [7, "transparency"], [4, "adaptive"], [3, "low"], [2, "mid"], [1, "high"]]
    property var ear: null
    property int earMisses: 0
    property var earNext: null

    onBudsChanged: {
        root.ear = null;
        root.earMisses = 0;
        root.earNext = null;
    }

    function earRun(extra) {
        if (!root.buds)
            return;
        const cmd = ["system-manager", "ear", root.buds.address].concat(extra);
        if (earProc.running)
            root.earNext = cmd;
        else {
            earProc.command = cmd;
            earProc.running = true;
        }
    }

    function earRefresh() {
        if (!earProc.running)
            root.earRun([]);
    }

    function setNoise(mode) {
        if (!root.ear)
            return;
        root.ear = Object.assign({}, root.ear, { mode: mode });
        root.earRun(["mode", String(mode)]);
    }

    function earLevels() {
        const e = root.ear;
        if (!e)
            return "";
        return [["left", "L"], ["right", "R"], ["case", "case"]]
            .filter(p => e[p[0]] !== undefined)
            .map(p => `${p[1]} ${e[p[0]]}%`)
            .join(", ");
    }

    function noiseName(mode) {
        return (root.noiseModes.find(m => m[0] === mode) ?? [0, "unknown"])[1];
    }

    Process {
        id: earProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.ear = JSON.parse(text);
                    root.earMisses = 0;
                } catch (e) {
                    root.earMisses++;
                }
            }
        }
        onExited: {
            if (root.earNext) {
                command = root.earNext;
                root.earNext = null;
                running = true;
            }
        }
    }

    Timer {
        running: !!root.buds
        repeat: true
        interval: root.ear || root.earMisses >= 15 ? 300000 : 2000
        triggeredOnStart: true
        onTriggered: root.earRefresh()
    }

    Component.onCompleted: root.retime()

    Connections {
        target: root.adapter
        function onDiscoverableChanged() {
            root.retime();
        }
    }

    Timer {
        running: root.adapter?.discoverable ?? false
        repeat: true
        interval: 1000
        triggeredOnStart: true
        onTriggered: root.tick()
    }
}
