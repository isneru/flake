pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "root:/singletons"

Singleton {
    id: root

    Component.onCompleted: {
        DesktopEntries.applications;
        Usage.loaded;
    }

    function short(name) {
        if (!name)
            return "";
        const parts = name.split(".");
        return parts.length > 1 ? parts[parts.length - 1] : name;
    }

    function launch(id) {
        const a = DesktopEntries.applications.values.find(x => x.id === id);
        if (!a)
            return "no such app";
        Usage.bump(a.id);
        spawn(a.runInTerminal ? ["kitty", "-e"].concat(a.command) : a.command);
        return "launched " + a.name;
    }

    function spawn(argv) {
        return Quickshell.execDetached(["systemd-run", "--user", "--scope", "--quiet", "--collect", "--slice=app-graphical.slice", "--"].concat(argv));
    }

    function open(id, order) {
        const hex = s => String(s ?? "").toLowerCase().replace(/^0x/, "");
        const mine = Hyprland.toplevels.values
            .filter(t => DesktopEntries.heuristicLookup(t.wayland?.appId ?? "")?.id === id)
            .map(t => hex(t.address));
        const addr = order.split(" ").find(x => x && mine.includes(hex(x)));
        if (!addr)
            return launch(id);
        Usage.bump(id);
        return focus(addr);
    }

    property string focusAfterPalette: ""

    function focus(addr) {
        root.focusAfterPalette = addr;
        return "focused";
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "closelayer" || event.data !== "quickshell-bare-palette" || !root.focusAfterPalette)
                return;
            Hyprland.dispatch(`hl.dsp.focus{ window = "address:${root.focusAfterPalette}" }`);
            root.focusAfterPalette = "";
        }
    }

    function line(s) {
        return String(s ?? "").replace(/[\t\n\r]+/g, " ").trim();
    }

    function name(s) {
        return "\u2068" + root.line(s) + "\u2069";
    }
    function check(on) {
        return { box: "check", on: !!on };
    }
    function rows(list) {
        return list.map(r => Object.assign({ key: r[0], label: r[1], cat: "" }, r[2]));
    }

    function btName(d) {
        const t = Bt.tail(d);
        return root.line(Bt.display(d) + (t ? ` (${t})` : ""));
    }

    function btScan() {
        const a = Bluetooth.defaultAdapter;
        if (!a)
            return "no adapter";
        a.discovering = !a.discovering;
        return a.discovering ? "scanning" : "stopped";
    }

    function btDevice(addr) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return "no such device";
        if (!(d.paired || d.bonded)) {
            d.pair();
            return "pairing";
        }
        if (d.connected)
            d.disconnect();
        else
            d.connect();
        return "toggled";
    }

    readonly property var audioNodes: Pipewire.nodes.values.filter(n => n.audio)
    PwObjectTracker {
        objects: root.audioNodes
    }

    function clock(sec) {
        const t = Math.max(0, Math.floor(sec || 0));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    function mediaState() {
        const p = BareState.mediaPlayer;
        if (!p)
            return "nothing is playing";
        const what = p.trackTitle ? root.name(BareState.bareTitle(p.trackTitle, p.trackArtist ?? "")) + (p.trackArtist ? " - " + root.line(p.trackArtist) : "") : "no track";
        const at = p.length > 0 ? `, ${root.clock(p.position)}/${root.clock(p.length)}` : "";
        return `${root.short(p.identity)}: ${p.isPlaying ? "playing" : "paused"} ${what}${at}`;
    }

    function screens() {
        const names = Hyprland.monitors.values.map(m => m.name);
        for (const n of Object.keys(Display.rules))
            if (((Display.ruleFor(n).disabled ?? "") === "1" || Display.ruleFor(n).mirror) && names.indexOf(n) < 0)
                names.push(n);
        return names;
    }
}
