import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["power"]
    readonly property var kinds: ["power", "profile"]
    readonly property var width: ({ power: 900 })
    readonly property var visual: ({ power: "PowerView" })

    readonly property var power: [
        ["lock", "lock", ["lock screen"], false],
        ["suspend", "suspend", ["sleep", "zzz"], false],
        ["logout", "logout", ["exit", "log out", "quit hyprland"], true],
        ["reboot", "reboot", ["restart"], true],
        ["windows", "reboot into windows", ["win", "boot windows", "dual boot", "gaming"], true],
        ["uefi", "reboot into firmware settings", ["uefi", "bios", "setup"], true],
        ["poweroff", "poweroff", ["shutdown", "shut down", "off"], true]
    ]

    readonly property var profileNames: [[PowerProfile.PowerSaver, "power saver"], [PowerProfile.Balanced, "balanced"], [PowerProfile.Performance, "performance"]]
        .filter(p => p[0] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)

    function rows(lv) {
        return root.powerRows();
    }

    function rootRows() {
        return root.powerRows().concat(root.profileNames.map(p => ({ key: "profile:" + p[0], label: "power profile: " + p[1], aliases: ["battery", "saver", "profile"], cat: "power", box: "radio", on: PowerProfiles.profile === p[0] })));
    }

    function powerRows() {
        return root.power.map(p => ({ key: "power:" + p[0], label: p[1], aliases: p[2], cat: "power", ask: p[3] }));
    }

    function emptyText(lv) {
        return "no match";
    }

    function header(lv) {
        return [root.profileControl()];
    }

    function profileControl() {
        return { type: "seg", key: "profile", label: "profile", options: root.profileNames.map(p => p[1]), value: root.profileNames.findIndex(p => p[0] === PowerProfiles.profile) };
    }

    function setProfile(i) {
        const p = root.profileNames[i];
        if (p)
            PowerProfiles.profile = p[0];
    }

    function act(kind, arg) {
        if (kind === "profile") {
            PowerProfiles.profile = parseInt(arg);
            return;
        }
        PaletteState.close();
        switch (arg) {
        case "lock": return Lock.lock();
        case "suspend": return Quickshell.execDetached(["systemctl", "suspend"]);
        case "logout": return Hyprland.dispatch("hl.dsp.exit()");
        case "reboot": return Quickshell.execDetached(["systemctl", "reboot"]);
        case "windows": return Quickshell.execDetached(["systemctl", "reboot", "--boot-loader-entry=auto-windows"]);
        case "uefi": return Quickshell.execDetached(["systemctl", "reboot", "--firmware-setup"]);
        case "poweroff": return Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }
}
