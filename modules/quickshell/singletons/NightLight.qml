pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property int minTemp: 2500
    readonly property int maxTemp: 6000
    readonly property int stepK: 100

    readonly property int temperature: Persist.nightTemp
    readonly property bool enabled: Persist.night

    Process { id: daemon }
    Process {
        id: ctl
        onExited: code => {
            if (!root.enabled || code === 0)
                return;
            if (!daemon.running) {
                daemon.command = Wm.canvas ? ["wl-gammarelay-rs", "run"] : ["hyprsunset", "-t", String(root.temperature)];
                daemon.running = true;
            }
            if (Wm.canvas)
                settle.restart();
        }
    }

    onEnabledChanged: apply()
    onTemperatureChanged: if (enabled) settle.restart()
    Component.onCompleted: if (enabled) apply()

    Timer {
        id: settle
        interval: 120
        onTriggered: root.apply()
    }

    function setEnabled(on) {
        Persist.setNight(on);
    }

    function setTemperature(k) {
        Persist.setNightTemp(Math.max(root.minTemp, Math.min(root.maxTemp, Math.round(k / root.stepK) * root.stepK)));
    }

    function step(steps) {
        if (root.enabled)
            root.setTemperature(root.temperature + steps * root.stepK);
    }

    function apply() {
        if (Wm.canvas)
            return run(["busctl", "--user", "set-property", "rs.wl-gammarelay", "/", "rs.wl.gammarelay", "Temperature", "q", String(enabled ? temperature : 6500)]);
        run(enabled ? ["hyprctl", "hyprsunset", "temperature", String(temperature)] : ["hyprctl", "hyprsunset", "identity"]);
    }

    function run(cmd) {
        ctl.running = false;
        ctl.command = cmd;
        ctl.running = true;
    }
}
