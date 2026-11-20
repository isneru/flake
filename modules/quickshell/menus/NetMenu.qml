import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["net", "wifiqr"]
    readonly property var width: ({ net: 900 })
    readonly property var visual: ({ net: "NetView", wifiqr: "QrView" })

    function rows(lv) {
        if (lv.key === "wifiqr")
            return [];
        const list = [["ping", "run a ping"], ["speed", "run a speed test"]];
        const current = Net.dnsPresets.find(p => p.servers !== "" && p.servers === Net.dns) ?? Net.dnsPresets[0];
        for (const p of Net.dnsPresets)
            list.push(["dns:" + p.label, "dns " + p.label.toLowerCase() + (p.servers ? ` (${p.servers.split(",")[0]})` : ""),
                { box: "radio", on: p === current }]);
        if (BareState.ssid)
            list.push(["qr", `share ${Menu.name(BareState.ssid)} as a qr code`, { menu: "wifiqr", title: "wifi qr code" }]);
        return Menu.rows(list);
    }

    function enter(lv) {
        if (lv.key === "net")
            Net.readDns();
        else
            Net.makeQr();
    }

    function leave(lv) {
        if (lv.key === "wifiqr")
            Net.clearQr();
    }

    function run(lv, it) {
        const k = it.key;
        if (k === "ping")
            Net.runPing();
        else if (k === "speed")
            Net.runSpeed();
        else if (k.startsWith("dns:")) {
            const p = Net.dnsPresets.find(x => "dns:" + x.label === k);
            if (p)
                Net.setDns(p.label, p.servers);
        }
    }
}
