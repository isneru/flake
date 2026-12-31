import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["call"]

    function rows(lv) {
        if (!Calls.connected)
            return [{ key: "connect", label: Calls.connecting ? "connecting the phone" : "connect the phone", cat: "" }];
        return Calls.contacts.map(c => ({ key: "dial:" + c.number + ":" + c.name, label: Menu.name(c.name), cat: "", detail: c.kind ?? "", tint: { right: "number" }, right: c.number }));
    }

    function typed(lv, q) {
        const number = q.replace(/[\s().-]/g, "");
        return Calls.connected && /^\+?[0-9*#]{3,}$/.test(number) ? [{ key: "dial:" + number, label: "call " + number }] : [];
    }

    function emptyText(lv) {
        return PaletteState.q ? "no match" : "no contacts from the phone yet";
    }

    function placeholder(lv) {
        return "name or number (912 345 678)";
    }

    function run(lv, it) {
        if (it.key === "connect")
            return Calls.connectPhone();
        PaletteState.close();
        Calls.dial(it.key.split(":")[1]);
    }
}
