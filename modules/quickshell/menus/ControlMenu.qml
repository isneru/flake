import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["control"]
    readonly property var kinds: ["toggle", "vpn"]
    property var vpns: []
    property bool caffeinate: false

    function rows(lv) {
        return root.toggleRows();
    }

    function rootRows() {
        return root.toggleRows();
    }

    function toggleRows() {
        const t = BareState.toggles;
        const rows = [
            { key: "scope:wifi", label: "wifi", aliases: ["wireless", "network", "internet", "ssid"], cat: "control", box: "check", on: t.wifi, flip: "wifi", menu: "wifi",
                tint: { right: t.wifi && BareState.ssid ? "named" : "fgMuted" }, right: t.wifi ? BareState.ssid || "not connected" : "off" },
            { key: "scope:bt", label: "bluetooth", aliases: ["bt", "headphones", "earbuds", "pair"], cat: "control", box: "check", on: t.bt, flip: "bt", menu: "bt",
                tint: { right: t.bt && BareState.btConnected > 0 ? "success" : "fgMuted" }, right: t.bt ? BareState.btConnected + " connected" : "off" },
            { key: "scope:night", label: "night light", aliases: ["redshift", "warm", "blue light", "gamma"], cat: "control", box: "check", on: t.night, flip: "night", menu: "night",
                tint: { right: "number" }, right: NightLight.temperature + " K" },
            { key: "toggle:dnd", label: "do not disturb", aliases: ["dnd", "notifications", "quiet", "silence"], cat: "control", box: "check", on: t.dnd },
            { key: "toggle:idleInhibit", label: "keep the screen on", aliases: ["idle", "inhibit", "no lock", "presentation", "movie"], cat: "control", box: "check", on: t.idleInhibit },
            { key: "toggle:caffeinate", label: "keep running with the lid shut", aliases: ["caffeinate", "lid", "clamshell"], cat: "control", box: "check", on: root.caffeinate }
        ];
        for (const v of root.vpns)
            rows.push({ key: "vpn:" + v.unit, label: "vpn " + v.unit.replace(/^wg-quick-/, ""), aliases: ["wireguard", "tunnel", "wg"], cat: "control", box: "check", on: v.on });
        return rows;
    }

    function emptyText(lv) {
        return "no match";
    }

    function show() {
        probe.running = true;
    }

    function act(kind, arg, key) {
        root.flip(kind === "vpn" ? key : arg);
    }

    function flip(key) {
        if (key === "caffeinate") {
            root.caffeinate = !root.caffeinate;
            Quickshell.execDetached(root.caffeinate
                ? ["systemd-run", "--user", "--quiet", "--collect", "--unit=caffeinate", "systemd-inhibit", "--what=handle-lid-switch", "--who=caffeinate", "--why=caffeinate is on", "--mode=block", "sleep", "infinity"]
                : ["systemctl", "--user", "stop", "caffeinate"]);
        } else if (key.startsWith("dev:")) {
            PaletteSources.of("bt").device(key.slice(4));
        } else if (key.startsWith("vpn:")) {
            const unit = key.slice(4);
            const v = root.vpns.find(x => x.unit === unit);
            Quickshell.execDetached(["sh", "-c", `BARE_ASK_SOURCE=sudo sudo -A systemctl ${v?.on ? "stop" : "start"} "$1"`, "sh", unit]);
            vpnSettle.restart();
        } else {
            BareState.toggle(key);
        }
    }

    Process {
        id: probe
        command: ["sh", "-c", 'systemctl list-unit-files --no-legend --plain "wg-quick-*.service" 2>/dev/null | while read -r u _; do '
            + 'u=${u%.service}; if systemctl is-active --quiet "$u"; then echo "$u 1"; else echo "$u 0"; fi; done; '
            + 'if systemctl --user is-active --quiet caffeinate; then echo "caffeinate 1"; else echo "caffeinate 0"; fi']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                root.caffeinate = lines.includes("caffeinate 1");
                root.vpns = lines.filter(l => l.startsWith("wg-quick-")).map(l => ({ unit: l.split(" ")[0], on: l.endsWith(" 1") }));
            }
        }
    }

    Timer {
        id: vpnSettle
        interval: 1500
        onTriggered: probe.running = true
    }
}
