pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "root:/singletons"

Singleton {
    id: root

    property bool connected: false
    property string address: ""
    property var calls: []
    property var contacts: []
    property bool connecting: false
    property bool muted: false
    property bool hidden: false
    property bool hovered: false
    property string tones: ""
    property real since: 0
    property real now: 0
    property var paused: []

    readonly property var rank: ["incoming", "waiting", "active", "dialing", "alerting", "held"]
    readonly property var call: root.calls.filter(c => root.rank.includes(c.state)).sort((a, b) => root.rank.indexOf(a.state) - root.rank.indexOf(b.state))[0] ?? null
    readonly property bool busy: root.call !== null
    readonly property bool ringing: root.call?.state === "incoming" || root.call?.state === "waiting"
    readonly property bool active: root.call?.state === "active"
    readonly property string who: root.call?.name || root.call?.number || "unknown number"
    readonly property string elapsed: root.since > 0 ? Menu.clock((root.now - root.since) / 1000) : ""
    readonly property var mic: Pipewire.nodes.values.find(n => root.address !== "" && n.name.startsWith("bluez_output." + root.address.replace(/:/g, "_"))) ?? null

    function send(line) {
        proc.write(line + "\n");
    }

    function answer() {
        if (root.ringing)
            root.send("answer " + root.call.id);
    }

    function hangup() {
        if (root.busy)
            root.send("hangup " + root.call.id);
    }

    function dial(number) {
        root.send("dial " + number);
    }

    function tone(key) {
        if (!root.active)
            return;
        root.tones = (root.tones + key).slice(-24);
        root.send("tone " + key);
    }

    function connectPhone() {
        root.connecting = true;
        root.send("connect");
    }

    function receive(line) {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (m.contacts)
            root.contacts = m.contacts;
        if (m.error) {
            root.connecting = false;
            BareState.showOsd("msg", { label: "phone", sub: m.error, color: Theme.error });
        }
        if (m.calls) {
            root.connected = m.connected;
            root.address = m.address;
            if (m.connected)
                root.connecting = false;
            root.calls = m.calls;
        }
    }

    function applyMute() {
        if (root.mic?.ready && root.mic.audio && root.mic.audio.muted !== root.muted)
            root.mic.audio.muted = root.muted;
    }

    onMutedChanged: root.applyMute()
    onRingingChanged: if (root.ringing) root.hidden = false

    onBusyChanged: {
        root.hidden = false;
        if (root.busy) {
            root.paused = Mpris.players.values.filter(p => p.isPlaying && p.canPause);
            for (const p of root.paused)
                p.pause();
            return;
        }
        for (const p of root.paused)
            if (Mpris.players.values.includes(p) && !p.isPlaying && p.canPlay)
                p.play();
        root.paused = [];
        root.muted = false;
        root.tones = "";
        root.since = 0;
    }

    onActiveChanged: {
        if (!root.active || root.since > 0)
            return;
        root.now = Date.now();
        root.since = root.now;
    }

    PwObjectTracker {
        objects: root.mic ? [root.mic] : []
    }

    Connections {
        target: root.mic
        function onReadyChanged() {
            root.applyMute();
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.since > 0
        onTriggered: root.now = Date.now()
    }

    Timer {
        interval: 4000
        running: root.active && !root.hidden && !root.hovered
        onTriggered: root.hidden = true
    }

    Process {
        id: proc
        running: true
        stdinEnabled: true
        command: ["system-manager", "phone", "calls"]
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        onRunningChanged: {
            if (proc.running)
                return;
            root.connected = false;
            root.calls = [];
            retry.start();
        }
    }

    Timer {
        id: retry
        interval: 15000
        onTriggered: proc.running = true
    }
}
