pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property int enter: 190
    readonly property int exit: 120
    readonly property int morph: 220
    readonly property int glide: 110
    readonly property int curve: Easing.OutQuint
    readonly property string ditherShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/quickshell/dither.frag.qsb"
    readonly property string portalShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/quickshell/portal.frag.qsb"
    readonly property string waveShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/quickshell/wave.frag.qsb"
    readonly property string ledShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/quickshell/led.frag.qsb"
}
