import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["audio", "audiolevel"]
    readonly property var width: ({ audio: 1000 })

    function rows(lv) {
        if (lv.key === "audio")
            return root.mixerRows();
        const n = root.node(lv.node);
        return [{ key: "mute", label: "muted", box: "check", on: !!n?.audio?.muted }]
            .concat([100, 75, 50, 25].map(v => ({ key: "lvl:" + v, label: v + "%", box: "radio", on: Math.round((n?.audio?.volume ?? 0) * 100) === v })));
    }

    function typed(lv, q) {
        if (lv.key !== "audiolevel")
            return [];
        const text = q.trim();
        return /^\d+%?$/.test(text) ? [{ key: "lvl:" + parseInt(text), label: "set to " + parseInt(text) + "%" }] : [];
    }

    function header(lv) {
        return lv.key === "audiolevel" ? [{ type: "text", label: root.levelText(root.node(lv.node)) }] : [];
    }

    function adjust(lv, it, d) {
        if (lv.key !== "audio" || !it.adjust)
            return false;
        const n = root.node(it.key);
        if (n?.audio)
            root.setLevel(it.key, Math.round(n.audio.volume * 100) + d * 5);
        return true;
    }

    function run(lv, it) {
        const k = it.key;
        if (lv.key === "audio")
            return root.setDefault(k);
        if (k === "mute")
            return root.toggleMute(lv.node);
        root.setLevel(lv.node, parseInt(k.slice(4)));
    }

    function mixerRows() {
        const level = (key, label, n, section) => ({ key: key, label: label, cat: "", section: section, menu: "audiolevel", title: label, args: { node: key }, adjust: true,
            meter: n?.audio?.volume ?? 0, muted: !!n?.audio?.muted,
            tint: { right: n?.audio?.muted ? "warning" : "number" },
            right: n?.audio?.muted ? "muted" : Math.round((n?.audio?.volume ?? 0) * 100) + "%" });
        const devs = Menu.audioNodes.filter(n => !n.isStream);
        const device = (list, current, section) => {
            const nicks = list.map(n => root.nodeName(n));
            const names = root.shortNames(nicks.map((nick, i) => nicks.indexOf(nick) !== nicks.lastIndexOf(nick) ? Menu.line(list[i].description || nick) : nick));
            return list.map((n, i) => ({ key: "dev:" + n.id, label: names[i], cat: "", box: "radio", on: current === n }))
                .sort((a, b) => a.label.localeCompare(b.label, undefined, { numeric: true }))
                .map((r, i) => i === 0 ? Object.assign(r, { section: section }) : r);
        };
        const streams = Menu.audioNodes.filter(n => n.isStream && n.isSink);
        const external = Wm.api.monitors.values.some(m => !m.name.startsWith("eDP"));
        return [level("volume", "volume", Audio.sink, "levels"), level("mic", "microphone", Audio.micNode)]
            .concat(device(devs.filter(n => n.isSink && (external || n === Pipewire.defaultAudioSink || !/HDMI|DisplayPort/.test(n.description ?? ""))), Pipewire.defaultAudioSink, "outputs"))
            .concat(device(devs.filter(n => !n.isSink), Pipewire.defaultAudioSource, "inputs"))
            .concat(root.streamNames(streams).map((name, i) => level("stream:" + streams[i].id, name, streams[i], i === 0 ? "apps" : undefined)));
    }

    function streamNames(streams) {
        const names = streams.map(n => Menu.line(Apps.nameFor(n)));
        return names.map((name, i) => {
            const twins = names.map((o, j) => o === name ? j : -1).filter(j => j >= 0);
            if (twins.length < 2)
                return name;
            const media = twins.map(j => Menu.line(streams[j].properties?.["media.name"] ?? ""));
            const own = media[twins.indexOf(i)];
            return own && media.filter(m => m === own).length === 1 ? name + " - " + own : name + " " + (twins.indexOf(i) + 1);
        });
    }

    function shortNames(names) {
        const words = names.map(n => n.split(" "));
        const head = w => w.slice(0, 3).join(" ");
        return words.map(w => {
            const group = words.filter(o => head(o) === head(w));
            if (group.length < 2 || w.length < 4)
                return w.join(" ");
            let k = 0;
            while (group.every(o => k < o.length - 1 && o[k] === w[k]))
                k++;
            return k >= 3 ? w.slice(k).join(" ") : w.join(" ");
        });
    }

    function nodeName(n) {
        return Menu.line(n.nickname || n.description || n.name).replace(/ (Sink|Source)$/, "");
    }

    function levelText(n) {
        return Math.round((n?.audio?.volume ?? 0) * 100) + "%" + (n?.audio?.muted ? " muted" : "");
    }

    function node(key) {
        if (key === "volume")
            return Audio.sink;
        if (key === "mic")
            return Audio.micNode;
        const id = parseInt(key.split(":")[1]);
        return Pipewire.nodes.values.find(n => n.id === id) ?? null;
    }

    function setDefault(key) {
        const n = root.node(key);
        if (!n || n.isStream)
            return;
        if (n.isSink)
            Pipewire.preferredDefaultAudioSink = n;
        else
            Pipewire.preferredDefaultAudioSource = n;
    }

    function setLevel(key, v) {
        const n = root.node(key);
        if (n?.audio)
            n.audio.volume = Math.max(0, Math.min(100, v)) / 100;
    }

    function toggleMute(key) {
        const n = root.node(key);
        if (n?.audio)
            n.audio.muted = !n.audio.muted;
    }
}
