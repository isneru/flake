import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["displays", "display", "displayopt", "displaymode"]
    readonly property var width: ({ displays: 900 })
    readonly property var visual: ({ displays: "DisplayView" })

    function rows(lv) {
        if (lv.key === "displays") {
            const all = root.screenRows();
            if (all.length === 1)
                return root.actionRows(all[0].key);
            return all.map(r => r.key === "mode" ? Object.assign(r, { menu: "displaymode", title: "displays mode" })
                : Object.assign(r, { menu: "display", title: r.key, args: { name: r.key } }));
        }
        if (lv.key === "display")
            return root.actionRows(lv.name);
        if (lv.key === "displayopt")
            return root.options(lv.name, lv.opt);
        const on = root.mirrored();
        return Menu.rows([["extend", "extend", { box: "radio", on: !on }], ["mirror", "mirror eDP-1", { box: "radio", on: on }]]);
    }

    function header(lv) {
        return lv.key === "display" ? [{ type: "text", label: root.label(lv.name) }] : [];
    }

    function enter(lv) {
        if (lv.key !== "displays")
            return;
        Wm.api.refreshMonitors();
        settle.restart();
    }

    function run(lv, it) {
        const k = it.key;
        if (lv.key === "displays" || lv.key === "display")
            return root.apply(it.name ?? lv.name, k, "");
        if (lv.key === "displayopt") {
            root.apply(lv.name, lv.opt, k);
            return PaletteState.back();
        }
        if (k === "mirror")
            Display.mirrorAll(Menu.screens(), "eDP-1");
        else
            Display.mirrorAll(Object.keys(Display.rules), "");
        PaletteSources.busy("Displays", "applying");
        settle.restart();
        PaletteState.back();
    }

    function monitor(name) {
        return Wm.api.monitors.values.find(m => m.name === name) ?? null;
    }

    function label(name) {
        const g = root.monitor(name)?.lastIpcObject;
        if (!g)
            return Display.ruleFor(name).mirror ? "mirroring " + Display.ruleFor(name).mirror : "disabled";
        const vrr = Display.ruleFor(name).vrr ?? "0";
        return `${g.width ?? 0}x${g.height ?? 0} @ ${Math.round(g.refreshRate ?? 0)} Hz, scale ${(g.scale ?? 1).toFixed(2)}, `
            + `rotated ${90 * ((g.transform ?? 0) % 4)}°, vrr ${vrr === "1" ? "on" : (vrr === "2" ? "fullscreen" : "off")}`
            + (!Wm.canvas && Display.ruleFor(name).mirror ? ", mirroring " + Display.ruleFor(name).mirror : "");
    }

    function mirrored() {
        const others = Menu.screens().filter(n => n !== "eDP-1");
        return others.length > 0 && others.every(n => Display.ruleFor(n).mirror === "eDP-1");
    }

    function screenRows() {
        const names = Menu.screens();
        const list = names.map(n => [n, `${n}: ${root.label(n)}`]);
        if (names.length > 1 && !Wm.canvas)
            list.unshift(["mode", `mode: ${root.mirrored() ? "mirror" : "extend"}`, { sub: true }]);
        return Menu.rows(list);
    }

    function actionRows(name) {
        const on = (Display.ruleFor(name).disabled ?? "") !== "1";
        const list = [];
        if (on && root.monitor(name)) {
            list.push(["mode", "resolution and refresh", { sub: true }], ["scale", "scale", { sub: true }],
                ["transform", "rotation", { sub: true }]);
            if (!Wm.canvas)
                list.push(["vrr", "variable refresh", { sub: true }]);
            if (!Wm.canvas && Wm.api.monitors.values.length > 1)
                list.push(["mirror", "mirror", { sub: true }]);
        }
        list.push(["disabled", "enabled", Menu.check(on)], ["reset", "reset to defaults"]);
        return Menu.rows(list).map(r => r.sub
            ? Object.assign(r, { menu: "displayopt", title: name + " " + r.label, args: { name: name, opt: r.key } })
            : Object.assign(r, { name: name }));
    }

    function options(name, key) {
        const g = root.monitor(name)?.lastIpcObject ?? {};
        const rule = Display.ruleFor(name);
        let opts = [];
        if (key === "mode") {
            const here = `${g.width}x${g.height}@${Math.round(g.refreshRate ?? 0)}`;
            opts = (g.availableModes ?? []).map(m => m.replace("Hz", ""))
                .filter((m, i, all) => all.indexOf(m) === i)
                .map(m => [m, m.replace(/@(\d+)\.\d+$/, (_, hz) => ` @ ${hz} Hz`), m.startsWith(here)]);
        } else if (key === "scale") {
            const now = parseFloat((g.scale ?? 1).toFixed(2));
            opts = ["1", "1.25", "1.5", "1.75", "2"].map(v => [v, v, parseFloat(v) === now]);
        } else if (key === "transform") {
            opts = ["0", "1", "2", "3"].map(v => [v, 90 * parseInt(v) + "°", parseInt(v) === (g.transform ?? 0) % 4]);
        } else if (key === "vrr") {
            const now = rule.vrr ?? "0";
            opts = [["0", "off"], ["1", "on"], ["2", "fullscreen only"]].map(o => [o[0], o[1], o[0] === now]);
        } else if (key === "mirror") {
            const now = rule.mirror ?? "";
            opts = [["", "none"]].concat(Wm.api.monitors.values.filter(m => m.name !== name).map(m => [m.name, m.name]))
                .map(o => [o[0] || "none", o[1], o[0] === now]);
        }
        return Menu.rows(opts.map(o => [o[0], o[1], { box: "radio", on: !!o[2] }]));
    }

    function apply(name, key, value) {
        if (key === "reset") {
            Display.reset(name);
        } else {
            if (key === "disabled")
                value = (Display.ruleFor(name).disabled ?? "") === "1" ? "" : "1";
            if (key === "mirror" && value === "none")
                value = "";
            if (!Display.set(name, key, value))
                return BareState.showOsd("msg", { label: "Displays", sub: name + " is the last screen on, it stays enabled", color: Theme.warning });
        }
        PaletteSources.busy("Displays", "applying");
        settle.restart();
    }

    Timer {
        id: settle
        interval: 1000
        onTriggered: {
            Wm.api.refreshMonitors();
            PaletteSources.settleSoon();
        }
    }
}
