import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["device"]

    function rows(lv) {
        return root.actions(lv.addr)
            .filter(r => r.key.startsWith("noise-") || r.key === "forget")
            .map(r => r.key === "forget" ? Object.assign(r, { ask: true }) : Object.assign(r, { box: "radio" }));
    }

    function header(lv) {
        const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
        return d ? [{ type: "check", key: "conn", label: "connected", on: d.connected }, { type: "check", key: "trust", label: "trusted", on: d.trusted }] : [];
    }

    function headAct(lv, c) {
        const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
        if (c.key === "conn")
            root.act(lv.addr, d?.connected ? "disconnect" : "connect");
        else if (c.key === "trust")
            root.act(lv.addr, "trust");
    }

    function run(lv, it) {
        if (it.key === "forget") {
            root.act(lv.addr, "forget");
            return PaletteState.back();
        }
        root.act(lv.addr, it.key);
    }

    function actions(addr) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return [];
        if (!(d.paired || d.bonded))
            return Menu.rows([[d.pairing ? "cancel" : "pair", d.pairing ? "cancel pairing" : "pair"]]);
        const noise = Bt.buds?.address === d.address && Bt.ear
            ? Bt.noiseModes.map(m => ["noise-" + m[0], "noise control " + m[1], Menu.check(Bt.ear.mode === m[0])])
            : [];
        return Menu.rows([
            [d.connected ? "disconnect" : "connect", d.connected ? "disconnect" : "connect"],
            ...noise,
            ["trust", "trusted", Menu.check(d.trusted)],
            ["forget", "forget this device"]
        ]);
    }

    function act(addr, what) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return "no such device";
        if (what === "pair")
            d.pair();
        else if (what === "cancel")
            d.cancelPair();
        else if (what === "connect")
            d.connect();
        else if (what === "disconnect")
            d.disconnect();
        else if (what === "trust")
            d.trusted = !d.trusted;
        else if (what === "forget")
            d.forget();
        else if (what.startsWith("noise-") && Bt.buds?.address === d.address)
            Bt.setNoise(parseInt(what.slice(6)));
        else
            return "no such action";
        return what;
    }
}
