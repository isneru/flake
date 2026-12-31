import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["tray", "traymenu"]
    property var stack: []
    property string trayId: ""

    Component {
        id: openerComponent
        QsMenuOpener {}
    }

    function rows(lv) {
        if (lv.key === "tray") {
            const all = Menu.rows(Tray.items.values.map(i => [i.id, i.title || i.tooltipTitle || i.id]));
            return all.length ? all : PaletteSources.info("nothing is in the tray");
        }
        const top = root.stack[root.stack.length - 1];
        if (!top)
            return [];
        const entries = top.children.values;
        const list = [];
        if (root.stack.length === 1) {
            const item = Tray.items.values.find(x => x.id === root.trayId);
            if (item && !item.onlyMenu)
                list.push(["activate", "activate"]);
        }
        entries.forEach((e, n) => {
            if (e.isSeparator || !e.enabled || !e.text)
                return;
            list.push(root.entryRow(e, n));
        });
        if (!entries.length)
            return [];
        return Menu.rows(list).map(r => r.sub ? Object.assign(r, { menu: "traymenu", title: r.label, args: { sub: parseInt(r.key.slice(4)) } }) : r);
    }

    function entryRow(e, n) {
        const key = e.hasChildren ? "sub:" + n : String(n);
        const text = (e.text || "").replace(/_(?!_)/g, "").replace(/&(?!&)/g, "");
        if (e.buttonType === QsMenuButtonType.CheckBox || e.buttonType === QsMenuButtonType.RadioButton)
            return [key, text, Menu.check(e.checkState === Qt.Checked)];
        return e.hasChildren ? [key, text, { sub: true }] : [key, text];
    }

    function enter(lv) {
        if (lv.key === "traymenu" && lv.sub !== undefined)
            root.sub(lv.sub);
    }

    function leave(lv) {
        if (lv.key === "traymenu")
            root.back();
        else
            root.closeMenu();
    }

    function run(lv, it) {
        if (lv.key === "tray") {
            if (root.open(it.key))
                return PaletteState.push({ key: "traymenu", title: it.label });
            return PaletteState.close();
        }
        if (it.key === "activate")
            root.activate(root.trayId);
        else
            root.trigger(parseInt(it.key));
        PaletteState.close();
    }

    function activate(id) {
        const i = Tray.items.values.find(x => x.id === id);
        if (!i)
            return;
        if (i.onlyMenu)
            i.secondaryActivate();
        else
            i.activate();
    }

    function open(id) {
        root.closeMenu();
        const i = Tray.items.values.find(x => x.id === id);
        if (!i)
            return false;
        if (!i.hasMenu || !i.menu) {
            root.activate(id);
            return false;
        }
        root.trayId = id;
        root.stack = [openerComponent.createObject(root, { menu: i.menu })];
        return true;
    }

    function sub(index) {
        const top = root.stack[root.stack.length - 1];
        const entry = top?.children.values[index];
        if (!entry?.hasChildren)
            return;
        root.stack = root.stack.concat([openerComponent.createObject(root, { menu: entry })]);
    }

    function trigger(index) {
        const top = root.stack[root.stack.length - 1];
        const entry = top?.children.values[index];
        if (!entry)
            return;
        entry.triggered();
        root.closeMenu();
    }

    function back() {
        if (root.stack.length <= 1)
            return root.closeMenu();
        root.stack[root.stack.length - 1].destroy();
        root.stack = root.stack.slice(0, -1);
    }

    function closeMenu() {
        for (const o of root.stack)
            o.destroy();
        root.stack = [];
        root.trayId = "";
    }
}
