import QtQuick
import "root:/singletons"

Column {
    id: root

    readonly property int lo: NightLight.minTemp
    readonly property int hi: NightLight.maxTemp
    readonly property var marks: PaletteSources.of("night").temps

    spacing: 8

    function kelvin(k) {
        const t = k / 100;
        const c = v => Math.max(0, Math.min(255, v)) / 255;
        const r = t <= 66 ? 1 : c(329.698727446 * Math.pow(t - 60, -0.1332047592));
        const g = t <= 66 ? c(99.4708025861 * Math.log(t) - 161.1195681661) : c(288.1221695283 * Math.pow(t - 60, -0.0755148492));
        const b = t >= 66 ? 1 : t <= 19 ? 0 : c(138.5177312231 * Math.log(t - 10) - 305.0447927307);
        return Qt.rgba(r, g, b, 1);
    }
    function xAt(k) {
        return (k - lo) / (hi - lo) * strip.width;
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
    }

    Label {
        text: NightLight.enabled ? `on at ${NightLight.temperature} K` : `off, set to ${NightLight.temperature} K`
        color: NightLight.enabled ? Theme.fg : Theme.fgMuted
    }

    Item {
        width: parent.width
        height: Math.round(Mode.barFont * 2.6)

        Rectangle {
            id: strip
            width: parent.width
            height: parent.height
            border.width: 1
            border.color: Theme.border
            opacity: NightLight.enabled ? 1 : 0.55
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: root.kelvin(root.lo) }
                GradientStop { position: 0.15; color: root.kelvin(root.lo + 0.15 * (root.hi - root.lo)) }
                GradientStop { position: 0.3; color: root.kelvin(root.lo + 0.3 * (root.hi - root.lo)) }
                GradientStop { position: 0.5; color: root.kelvin(root.lo + 0.5 * (root.hi - root.lo)) }
                GradientStop { position: 0.75; color: root.kelvin(root.lo + 0.75 * (root.hi - root.lo)) }
                GradientStop { position: 1.0; color: root.kelvin(root.hi) }
            }
        }

        Rectangle {
            x: Math.round(root.xAt(NightLight.temperature)) - width / 2
            y: -4
            width: 4
            height: parent.height + 8
            color: Theme.bg
            border.width: 1
            border.color: Theme.fg
            Behavior on x {
                NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                const k = Math.round((root.lo + mouse.x / width * (root.hi - root.lo)) / NightLight.stepK) * NightLight.stepK;
                NightLight.setTemperature(k);
                if (!NightLight.enabled)
                    NightLight.setEnabled(true);
            }
        }
    }

    Item {
        width: parent.width
        height: Mode.barFont + 4

        Repeater {
            model: root.marks

            Label {
                required property int modelData
                readonly property real at: root.xAt(modelData)
                x: Math.max(0, Math.min(parent.width - width, at - width / 2))
                text: modelData
                color: modelData === NightLight.temperature ? Theme.fg : Theme.fgMuted
            }
        }
    }
}
