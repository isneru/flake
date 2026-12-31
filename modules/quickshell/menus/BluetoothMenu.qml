import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["bt", "device"]
    readonly property var kinds: ["bt", "btscan"]
    readonly property var adapter: Bluetooth.defaultAdapter

    function rows(lv) {
        if (lv.key === "bt")
            return root.deviceRows();
        return root.actions(lv.addr)
            .filter(r => r.key.startsWith("noise-") || r.key === "forget")
            .map(r => r.key === "forget" ? Object.assign(r, { ask: true }) : Object.assign(r, { box: "radio" }));
    }

    function emptyText(lv) {
        return lv.key === "bt" ? (PaletteState.q ? "no match" : "no devices") : "";
    }

    function header(lv) {
        if (lv.key === "bt")
            return [{ type: "check", key: "bt", label: "powered", on: BareState.toggles.bt },
                { type: "check", key: "visible", label: "visible", on: root.adapter?.discoverable ?? false }];
        const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
        return d ? [{ type: "check", key: "conn", label: "connected", on: d.connected }, { type: "check", key: "trust", label: "trusted", on: d.trusted }] : [];
    }

    function headAct(lv, c) {
        if (lv.key === "bt") {
            if (c.key === "visible")
                Bt.setDiscoverable(!(root.adapter?.discoverable ?? false));
            else if (c.type === "check")
                PaletteState.flip(c.key);
            return;
        }
        const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
        if (c.key === "conn")
            root.deviceAct(lv.addr, d?.connected ? "disconnect" : "connect");
        else if (c.key === "trust")
            root.deviceAct(lv.addr, "trust");
    }

    function run(lv, it) {
        if (lv.key === "bt") {
            const [kind, ...rest] = it.key.split(":");
            return root.act(kind, rest.join(":"), it.key);
        }
        if (it.key === "forget") {
            root.deviceAct(lv.addr, "forget");
            return PaletteState.back();
        }
        root.deviceAct(lv.addr, it.key);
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

    function deviceAct(addr, what) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return "no such device";
        if (what === "pair")
            Bt.pair(d);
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

    function act(kind, arg) {
        if (kind === "bt")
            return root.device(arg);
        const a = Bluetooth.defaultAdapter;
        if (a)
            a.discovering = !a.discovering;
    }

    function deviceRows() {
        const a = root.adapter;
        if (!a || !a.enabled)
            return [{ key: "info", label: "bluetooth is off", info: true }];
        const all = Bluetooth.devices.values;
        const rows = all.filter(d => d.paired || d.bonded).map(d => ({ key: "dev:" + d.address, label: root.name(d), cat: "", box: "check", on: d.connected,
            tint: { right: (d.battery ?? 1) <= 0.15 ? "error" : "number" }, right: d.batteryAvailable ? Math.round((d.battery ?? 0) * 100) + "%" : "", menu: "device", args: { addr: d.address }, flip: "dev:" + d.address }));
        for (const d of all.filter(d => !(d.paired || d.bonded)))
            rows.push({ key: "bt:" + d.address, label: (d.pairing ? "pairing " : "pair ") + Menu.name(root.name(d)), cat: "" });
        rows.push({ key: "btscan", label: a.discovering ? "stop scanning" : "scan for devices", cat: "" });
        return rows;
    }

    function name(d) {
        const t = Bt.tail(d);
        return Menu.line(Bt.display(d) + (t ? ` (${t})` : ""));
    }

    function device(addr) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return "no such device";
        if (!(d.paired || d.bonded)) {
            Bt.pair(d);
            return "pairing";
        }
        if (d.connected)
            d.disconnect();
        else
            d.connect();
        return "toggled";
    }
}
