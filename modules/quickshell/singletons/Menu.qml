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

    function pin(key) {
        Persist.setMediaPin(Persist.mediaPin === key ? "" : key);
        return Persist.mediaPin ? "pinned " + key : "unpinned";
    }

    function sendWhat() {
        const n = LocalSend.outbox.length;
        const parts = [];
        if (LocalSend.compose)
            parts.push("a message");
        if (n)
            parts.push(n === 1 ? LocalSend.name(LocalSend.outbox[0]) : n + " files");
        return parts.join(" and ");
    }

    function sendState() {
        return LocalSend.alive ? sendWhat() : "down";
    }

    function sendStage(path) {
        return LocalSend.stage([path]) ? "staged " + LocalSend.outbox.length : "not staged";
    }

    function sendShelf() {
        return LocalSend.stageShelf() ? "staged " + LocalSend.outbox.length : "shelf is empty";
    }

    function sendPaste() {
        LocalSend.paste();
        return "reading the clipboard";
    }

    function sendCompose(text) {
        LocalSend.compose = text;
        return "composed";
    }

    function sendClear() {
        LocalSend.clearOutbox();
        LocalSend.clearCompose();
        return "cleared";
    }

    function sendScan() {
        LocalSend.scan();
        return "scanning";
    }

    function sendTo(fingerprint) {
        const peer = LocalSend.peers.find(x => x.fingerprint === fingerprint);
        if (!peer)
            return "no such device";
        if (!LocalSend.armed)
            return "nothing staged";
        const what = sendWhat();
        const both = LocalSend.compose && LocalSend.outbox.length;
        LocalSend.sendTo(peer);
        if (both)
            LocalSend.sendTo(peer);
        BareState.showOsd("lsdone", { label: "Sending to " + peer.alias, sub: what + ", waiting for them to accept" });
        return "sending to " + peer.alias;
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

    function btActions(addr) {
        const d = Bluetooth.devices.values.find(x => x.address === addr);
        if (!d)
            return [];
        if (!(d.paired || d.bonded))
            return root.rows([[d.pairing ? "cancel" : "pair", d.pairing ? "cancel pairing" : "pair"]]);
        const noise = Bt.buds?.address === d.address && Bt.ear
            ? Bt.noiseModes.map(m => ["noise-" + m[0], "noise control " + m[1], root.check(Bt.ear.mode === m[0])])
            : [];
        return root.rows([
            [d.connected ? "disconnect" : "connect", d.connected ? "disconnect" : "connect"],
            ...noise,
            ["trust", "trusted", root.check(d.trusted)],
            ["forget", "forget this device"]
        ]);
    }

    function btAct(addr, what) {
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

    function mediaAct(what) {
        const p = BareState.mediaPlayer;
        if (!p)
            return "no player";
        if (what === "toggle" && p.canTogglePlaying)
            p.togglePlaying();
        else if (what === "next" && p.canGoNext)
            p.next();
        else if (what === "previous" && p.canGoPrevious)
            p.previous();
        else if (what === "shuffle" && p.shuffleSupported)
            p.shuffle = !p.shuffle;
        else if (what === "loop" && p.loopSupported)
            p.loopState = p.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                : (p.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None);
        else
            return "not available";
        return what;
    }

    function mediaSeek(spec) {
        const p = BareState.mediaPlayer;
        if (!p?.canSeek || !(p.length > 0))
            return "cannot seek";
        const s = String(spec).trim();
        let to;
        let m;
        if ((m = /^(back|ahead):(\d+)$/.exec(s)))
            to = p.position + (m[1] === "back" ? -1 : 1) * parseInt(m[2]);
        else if ((m = /^(\d+(?:\.\d+)?)%$/.exec(s)))
            to = p.length * parseFloat(m[1]) / 100;
        else if ((m = /^(\d+):(\d{1,2})$/.exec(s)))
            to = parseInt(m[1]) * 60 + parseInt(m[2]);
        else if ((m = /^(\d+)s?$/.exec(s)))
            to = parseInt(m[1]);
        else
            return "not understood";
        p.position = Math.max(0, Math.min(p.length - 1, to));
        return root.clock(p.position);
    }

    function screens() {
        const names = Hyprland.monitors.values.map(m => m.name);
        for (const n of Object.keys(Display.rules))
            if (((Display.ruleFor(n).disabled ?? "") === "1" || Display.ruleFor(n).mirror) && names.indexOf(n) < 0)
                names.push(n);
        return names;
    }
}
