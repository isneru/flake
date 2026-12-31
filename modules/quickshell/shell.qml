//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "root:/singletons"
import "root:/lock"
import "root:/bare"

ShellRoot {
    Component.onCompleted: {
        Menu.line;
        Polkit.registered;
        Notifs.strip;
        Tray.items;
        LocalSend.alive;
        Music.ready;
        Bt.ear;
    }

    WlSessionLock {
        id: sessionLock
        locked: Lock.locked
        onSecureChanged: if (secure) Lock.secured()

        WlSessionLockSurface {
            id: lockSurface
            color: Theme.bg
            LockSurface {
                anchors.fill: parent
                screen: lockSurface.screen
            }
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: Bar {}
    }

    Osd {}
    Toasts {}
    Auth {}
    Share {}
    Transfer {}
    CallCard {}
    Cheatsheet {}
    Overview {}
    Edges {}
    PaletteWindow {}
    ShotEditor {}

    IpcHandler {
        target: "bare"
        function pop(kind: string): void { Mode.popRequested(kind); }
        function keys(): void { Mode.cheatsheet = !Mode.cheatsheet; }
        function overview(): void {
            if (Wm.canvas)
                Wm.send({ Action: "zoom-to-fit" });
            else
                Mode.overview = !Mode.overview;
        }
        function close(): void {
            BareState.close();
            Mode.popRequested("");
        }
        function osd(kind: string): void { BareState.showOsd(kind); }
        function say(label: string, sub: string): void { BareState.showOsd("msg", { label: label, sub: sub }); }
        function busy(label: string, sub: string): void { BareState.showOsd("busy", { label: label, sub: sub }); }
        function idle(): void {
            if (BareState.osdKind === "busy")
                BareState.close();
        }

        function screenshot(path: string): void { BareState.showOsd("shot", { path: path }); }
        function shotSaved(path: string): void { BareState.showOsd("shot", { path: path, saved: true }); }

        function volume(v: int): void { BareState.setVolume(v); }
        function brightness(v: int): void { BareState.setBrightness(v); BareState.showOsd("bri"); }

        function micMute(): void { BareState.toggleMicMute(); }
        function caps(): void { BareState.capsToggled(); }
        function brightnessUp(): void { BareState.stepBrightness(5); }
        function brightnessDown(): void { BareState.stepBrightness(-5); }

        function playPause(): void { const p = BareState.mediaToggle; if (p?.canTogglePlaying) p.togglePlaying(); }
        function next(): void { const p = BareState.mediaPlayer; if (p?.canGoNext) p.next(); }
        function previous(): void { const p = BareState.mediaPlayer; if (p?.canGoPrevious) p.previous(); }
        function nowPlaying(): string {
            const p = BareState.mediaToggle;
            return JSON.stringify(p ? { title: p.trackTitle ?? "", artist: p.trackArtist ?? "", playing: !!p.isPlaying } : {});
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: Dim {}
    }

    Variants {
        model: Quickshell.screens
        delegate: Living {}
    }

    Loader {
        active: true
        asynchronous: true
        onLoaded: active = false
        sourceComponent: ScreencopyView {
            captureSource: Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "wm"
        function pad(): void { Wm.togglePad(); }
        function pin(): void { Wm.togglePin(); }
        function full(): void { Wm.toggleFullscreen(); }
    }

    IpcHandler {
        target: "palette"
        function toggle(): void { PaletteState.toggle(""); }
        function open(key: string): void { PaletteState.show(key); }
        function search(text: string): void {
            PaletteState.show("");
            PaletteState.query = text;
        }
    }

    IpcHandler {
        target: "look"
        function toggle(): string {
            Mode.toggle();
            return Mode.current();
        }
        function flat(): string {
            Mode.set(false);
            return Mode.current();
        }
        function solid(): string {
            Mode.set(true);
            return Mode.current();
        }
        function status(): string { return Mode.current(); }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { Lock.lock(); }
        function snap(): void { Lock.snap(); }
        function dim(): void { Lock.dim(); }
        function undim(): void { Lock.undim(); }
        function status(): string { return Lock.locked ? "locked" : "unlocked"; }
    }

    IpcHandler {
        target: "ask"
        function request(json: string): string { return Auth.request(json); }
        function pending(): int { return Auth.queue.length; }
        function cancel(): void { Auth.cancelAll(); }
    }

    IpcHandler {
        target: "shot"
        function edit(path: string, output: string): void { Shot.edit(path, output); }
        function close(): void { Shot.close(); }
    }

    IpcHandler {
        target: "qr"
        function scan(): void { Qr.scan(); }
        function last(): string { return Qr.text; }
    }

    IpcHandler {
        target: "shelf"
        function add(path: string): string {
            return Shelf.add([path]) ? "added" : "not added";
        }
        function list(): string { return Shelf.items.map(i => i.path).join("\n"); }
        function count(): int { return Shelf.count; }
        function clear(): void { Shelf.clear(); }
        function rows(): string {
            const home = Quickshell.env("HOME");
            return Shelf.items.map(i => {
                const tag = i.state === "missing" ? " [missing]" : "";
                const slash = i.state === "dir" ? "/" : "";
                return `${i.path}\t"${Shelf.name(i.path)}${slash}" (${Shelf.dir(i.path).replace(home, "~")})${tag}`;
            }).join("\n");
        }
        function open(path: string): void { Shelf.open(path); }
        function reveal(path: string): void {
            const it = Shelf.items.find(i => i.path === path);
            if (it)
                Shelf.reveal(it);
        }
        function copy(path: string): void { Shelf.copyFile(path); }
        function copyPath(path: string): void { Shelf.copyPath(path); }
        function remove(path: string): void { Shelf.remove(path); }
    }

    IpcHandler {
        target: "timer"
        function start(seconds: int): string {
            if (seconds <= 0)
                return "seconds must be positive";
            Countdown.start(seconds, "timer");
            return "running " + Countdown.label;
        }
        function focus(): void { Countdown.start(Countdown.focusSecs, "focus"); }
        function toggle(): void { Countdown.toggle(); }
        function stop(): void { Countdown.stop(); }
        function extend(seconds: int): void { Countdown.extend(seconds); }
        function status(): string {
            return Countdown.active
                ? Countdown.title + " " + Countdown.label + (Countdown.paused ? " (paused)" : "")
                : "idle";
        }
    }

    IpcHandler {
        target: "share"
        function request(json: string): string { return Screencast.request(json); }
        function region(sel: string): void { Screencast.region(sel); }
        function cancel(id: string): void { Screencast.abandon(id); }
        function forget(): void { Screencast.forget(); }
    }

    IpcHandler {
        target: "localsend"
        function send(path: string): string {
            if (!Shelf.add([path]))
                return "not added";
            PaletteState.show("share");
            return "on the shelf";
        }
        function to(device: string): string {
            const p = LocalSend.peers.find(x => x.alias === device || x.ip === device);
            if (!p)
                return "no such device";
            if (!LocalSend.outbox.length)
                return "nothing staged";
            const n = LocalSend.outbox.length;
            LocalSend.sendTo(p);
            return "sending " + n + " to " + p.alias;
        }
        function phone(paths: string): string {
            const d = LocalSend.targets[0];
            if (!d)
                return "no trusted device";
            const urls = paths.split("\n").filter(p => p !== "");
            return LocalSend.beamWaking(urls, d.fingerprint) ? "sending to " + d.alias : "nothing to send";
        }
        function paste(): string {
            LocalSend.paste();
            return "reading the clipboard";
        }
        function trust(device: string): string {
            const hits = LocalSend.peers.filter(p => p.alias === device);
            if (hits.length !== 1)
                return hits.length ? "more than one device is called " + device : "no visible device is called " + device;
            LocalSend.trust(hits[0].fingerprint, hits[0].alias);
            return "trusted " + device;
        }
        function untrust(device: string): string {
            const d = LocalSend.targets.find(x => x.alias === device || x.fingerprint === device);
            if (!d)
                return "no trusted device is called " + device;
            LocalSend.untrust(d.fingerprint);
            return "removed " + d.alias;
        }
        function trusted(): string {
            return LocalSend.targets.map(d => d.alias + "\t" + (d.visible ? "visible" : "not visible")).join("\n");
        }
        function hide(): void {
            LocalSend.hideStrip();
            LocalSend.unseen = false;
        }
        function scan(): void { LocalSend.scan(); }
        function accept(id: string): void { LocalSend.accept(id); }
        function deny(id: string): void { LocalSend.deny(id); }
        function cancel(id: string): void { LocalSend.cancel(id); }
        function peers(): string {
            return LocalSend.peers.map(p => p.alias + "\t" + p.ip).join("\n");
        }
        function status(): string {
            if (!LocalSend.alive)
                return "daemon not running";
            const t = LocalSend.running;
            if (t)
                return t.dir + " " + t.name + " " + Math.floor(100 * t.sent / Math.max(1, t.total)) + "%";
            return LocalSend.ask ? "asking: " + LocalSend.ask.alias : "idle";
        }
    }

    IpcHandler {
        target: "call"
        function answer(): void { Calls.answer(); }
        function hangup(): void { Calls.hangup(); }
        function mute(): void { Calls.muted = !Calls.muted; }
        function status(): string { return Calls.busy ? Calls.call.state : Calls.connected ? "idle" : "phone not connected"; }
    }

    IpcHandler {
        target: "camera"
        function on(facing: string): void { BareState.webcam = facing; }
        function off(): void { BareState.webcam = ""; }
    }

    IpcHandler {
        target: "recording"
        function start(): void { BareState.startRecording(); }
        function stop(): void { BareState.stopRecording(); }
        function saved(path: string): void { BareState.recordingSaved(path); }
        function toggle(): void {
            if (BareState.recording)
                Quickshell.execDetached(["system-manager", "rec"]);
            else
                PaletteState.show("record");
        }
    }
}
