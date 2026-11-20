import QtQuick
import Quickshell
import Quickshell.Networking
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["wifi", "netact", "password"]
    readonly property var kinds: ["net", "rescan", "disconnect", "forget"]
    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    property var connecting: null

    function rows(lv) {
        if (lv.key === "netact")
            return [{ key: "disconnect", label: "disconnect", cat: "" }, { key: "forget", label: "forget this network", cat: "" }];
        if (lv.key === "password")
            return [];
        const d = root.wifiDevice;
        if (!BareState.toggles.wifi || !d)
            return [{ key: "info", label: "The radio is off. Press Up and Enter to turn it on.", info: true }];
        const seen = {};
        const nets = d.networks.values
            .filter(n => n.name && !seen[n.name] && (seen[n.name] = true))
            .sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength));
        const rows = nets.map(n => ({ key: "net:" + n.name, label: Menu.line(n.name), cat: "", box: "check", on: n.connected,
            detail: Math.round(n.signalStrength * 100) + "%" + (n.security === WifiSecurityType.Open ? " (open)" : "") + (n.known && !n.connected ? " (saved)" : "") + (n.stateChanging ? " (working)" : "") }));
        rows.push({ key: "rescan", label: "rescan", cat: "" });
        rows.push({ key: "saved", label: "saved networks", cat: "", menu: "saved" });
        return rows;
    }

    function emptyText(lv) {
        return "no match";
    }

    function header(lv) {
        if (lv.key !== "wifi")
            return [];
        const t = BareState.toggles;
        return [{ type: "check", key: "wifi", label: "wifi", on: t.wifi },
            { type: "text", label: !t.wifi ? "radio off" : BareState.ssid ? "connected to " + Menu.name(BareState.ssid) : "not connected" }];
    }

    function headAct(lv, c) {
        if (c.type === "check")
            PaletteState.flip(c.key);
    }

    function enter(lv) {
        if (lv.key === "wifi" && root.wifiDevice)
            root.wifiDevice.scannerEnabled = true;
    }

    function leave(lv) {
        if (lv.key === "wifi" && root.wifiDevice)
            root.wifiDevice.scannerEnabled = false;
    }

    function hide() {
        if (root.wifiDevice)
            root.wifiDevice.scannerEnabled = false;
    }

    function act(kind, arg) {
        if (kind === "net")
            return root.pickNetwork(arg);
        if (kind === "rescan") {
            if (root.wifiDevice) {
                root.wifiDevice.scannerEnabled = false;
                root.wifiDevice.scannerEnabled = true;
            }
            return;
        }
        const n = root.network(PaletteState.level.ssid);
        PaletteState.close();
        if (n)
            kind === "forget" ? n.forget() : n.disconnect();
    }

    function network(ssid) {
        return root.wifiDevice?.networks.values.find(n => n.name === ssid) ?? null;
    }

    function pickNetwork(ssid) {
        const n = root.network(ssid);
        if (!n)
            return;
        if (n.connected)
            return PaletteState.push({ key: "netact", title: Menu.name(ssid), ssid: ssid });
        if (n.known || n.security === WifiSecurityType.Open) {
            root.connecting = n;
            PaletteState.close();
            BareState.showOsd("busy", { label: "Wi-Fi", sub: "connecting to " + Menu.name(ssid) });
            return n.connect();
        }
        PaletteState.push({ key: "password", title: Menu.name(ssid) + " password", ssid: ssid });
    }

    function connectWith(ssid, psk) {
        const n = root.network(ssid);
        if (!n || !psk)
            return;
        root.connecting = n;
        PaletteState.close();
        BareState.showOsd("busy", { label: "Wi-Fi", sub: "connecting to " + Menu.name(ssid) });
        n.connectWithPsk(psk);
    }

    Connections {
        target: root.connecting
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (!root.connecting?.connected)
                return;
            BareState.showOsd("msg", { label: "Wi-Fi", sub: "connected to " + Menu.name(root.connecting.name) });
            root.connecting = null;
        }
        function onConnectionFailed(reason) {
            BareState.showOsd("msg", { label: "Wi-Fi", sub: "could not connect to " + Menu.name(root.connecting?.name ?? ""), color: Theme.error });
            root.connecting = null;
        }
    }
}
