pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property string family: Theme.themeSans
    readonly property string monoFamily: Theme.themeMono

    readonly property int base: Theme.themeSizeSmall
    readonly property int display: Math.round(base * 2)
    readonly property int title: Math.round(base * 1.3)
    readonly property int row: base
    readonly property int body: Math.round(base * 0.875)
    readonly property int small: Math.round(base * 0.8125)
    readonly property int tiny: Math.round(base * 0.75)

    readonly property color text: Theme.fg
    readonly property color dim: Theme.fgDim
    readonly property color muted: Theme.fgMuted
    readonly property color faint: Theme.alpha(Theme.fgMuted, 0.7)

    readonly property color surface: Theme.alpha(Theme.bgAlt, 0.55)
    readonly property color surfaceHover: Theme.bgAlt
    readonly property color surfaceActive: Theme.alpha(Theme.accent, 0.2)
    readonly property color onAccent: Theme.bg

    readonly property color chrome: Theme.alpha(Theme.bgDim, solid ? 1 : 0.8)
    readonly property color card: Theme.bg
    readonly property color picked: Qt.tint(Theme.bgAlt, Theme.alpha(Theme.accent, 0.12))
    readonly property color well: Theme.alpha(Theme.bgAlt, 0.7)
    readonly property color hover: Theme.alpha(Theme.bgAlt, 0.6)
    readonly property color clear: Theme.alpha(Theme.bgAlt, 0)
    readonly property int inset: 8

    readonly property var tints: [Theme.accent, Theme.named, Theme.number, Theme.kind, Theme.warning]

    function tint(name: string): color {
        let h = 0;
        for (let i = 0; i < name.length; i++)
            h = (h * 31 + name.charCodeAt(i)) | 0;
        return root.tints[Math.abs(h) % root.tints.length];
    }

    function initials(name: string): string {
        const words = name.split(/\s+/).map(w => Array.from(w).filter(c => c.toLowerCase() !== c.toUpperCase() || /[0-9]/.test(c)).join("")).filter(w => w);
        if (!words.length)
            return name.startsWith("+") ? "#" : "?";
        return (words[0][0] + (words.length > 1 ? words[words.length - 1][0] : "")).toUpperCase();
    }

    function duration(secs: real): string {
        const s = Math.max(0, Math.round(secs));
        return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
    }

    property bool solid: false
    readonly property color sidebar: Theme.alpha(Theme.bgDim, solid ? 1 : 0.80)

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/look`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.solid = text().trim() === "solid"
    }

    function r(n: int): int {
        return n;
    }
}
