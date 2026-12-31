import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["rebuild"]
    readonly property var kinds: ["rebuild"]
    readonly property var visual: ({ rebuild: Rebuild.phase && PaletteState.q === "" ? "RebuildView" : "" })

    function rootRows() {
        return [{ key: "rebuild:switch", label: Rebuild.busy ? "switch progress" : "switch the system", aliases: ["rebuild", "nixos", "just switch", "apply config", "flake"], cat: "nix" }];
    }

    function rows(lv) {
        const st = Rebuild.st;
        const out = [];
        if (Rebuild.canStop)
            out.push({ key: "rebuild:stop", label: "stop" });
        if (!Rebuild.busy)
            out.push({ key: "rebuild:switch", label: Rebuild.phase ? "switch again" : "switch now" });
        if (Rebuild.phase && Rebuild.phase !== "evaluating")
            out.push({ key: "rebuild:log", label: "open the log" });
        const info = (i, sec, r) => Object.assign({ key: `info:${sec}:${i}`, info: true }, i === 0 ? { section: sec } : {}, r);
        if (Rebuild.failed)
            out.push(...(st.error ?? []).filter(l => l.trim()).map((l, i) => info(i, "error", { label: l.trim() })));
        out.push(...(st.changes ?? []).map((c, i) => info(i, "changes", {
            label: c.name,
            tint: { right: c.kind === "added" ? "success" : c.kind === "removed" ? "error" : "number" },
            right: (c.kind === "added" ? `new ${c.to}` : c.kind === "removed" ? `removed ${c.from}` : `${c.from} → ${c.to}`).trim() + (c.size ? `, ${c.size}` : "")
        })));
        out.push(...(st.steps ?? []).map((s, i) => info(i, "activation", { label: s.label, detail: s.detail, muted: !s.bad && !s.detail })));
        return out;
    }

    function header(lv) {
        return Rebuild.phase ? [{ type: "text", label: Rebuild.summary }] : [];
    }

    function placeholder(lv) {
        return "filter";
    }

    function enter(lv) {
        Rebuild.unseen = false;
    }

    function act(kind, arg) {
        if (arg === "switch" && Rebuild.busy) {
            if (PaletteState.level.key !== "rebuild")
                PaletteState.push({ key: "rebuild", title: "switch" });
        } else if (arg === "switch") {
            PaletteState.close();
            Rebuild.start();
        } else if (arg === "stop") {
            Rebuild.stop();
        } else if (arg === "log") {
            PaletteState.close();
            Rebuild.openLog();
        }
    }
}
