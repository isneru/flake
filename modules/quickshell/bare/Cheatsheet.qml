import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

Drop {
    id: root

    readonly property var groups: Bindings.groups
    readonly property int columns: 3

    readonly property var split: {
        const cols = [];
        const load = [];
        for (let c = 0; c < root.columns; c++) {
            cols.push([]);
            load.push(0);
        }
        for (const g of root.groups) {
            let c = 0;
            for (let k = 1; k < root.columns; k++)
                if (load[k] < load[c])
                    c = k;
            cols[c].push(g);
            load[c] += g.items.length + 2;
        }
        return cols;
    }

    readonly property bool open: Mode.cheatsheet

    shown: open
    dismissable: true
    bodyWidth: Math.min(1500, (screen ? screen.width : 1920) - pad * 4)
    bodyHeight: Math.min(cols.implicitHeight, Math.round((screen ? screen.height : 1080) * 0.8) - Theme.themeSize * 7 - Mode.barHeight)
    title: "keybindings"
    WlrLayershell.namespace: "quickshell-bare-keys"

    onDismissed: Mode.cheatsheet = false
    onOpenChanged: if (open) {
        Bindings.refresh();
        view.forceActiveFocus();
    }

    TextMetrics {
        id: keyWidth
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        text: "M"
    }

    Flickable {
        id: view
        anchors.fill: parent
        contentWidth: width
        contentHeight: cols.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        focus: true

        Keys.onEscapePressed: Mode.cheatsheet = false

        MouseArea {
            width: cols.implicitWidth
            height: cols.implicitHeight
        }

        Row {
            id: cols
            spacing: 64

            Repeater {
                model: root.split

                Column {
                    id: column
                    required property var modelData
                    width: Math.floor((view.width - cols.spacing * (root.columns - 1)) / root.columns)
                    readonly property int keyChars: column.modelData.reduce((a, g) => g.items.reduce((b, i) => Math.max(b, i[0].length), a), 0)
                    spacing: 18

                    Repeater {
                        model: column.modelData

                        Column {
                            id: group
                            required property var modelData
                            spacing: 4

                            Text {
                                text: group.modelData.title.toUpperCase()
                                color: Theme.fgMuted
                                font.family: Theme.themeMono
                                font.pixelSize: Math.round(Mode.barFont * 0.8)
                                font.letterSpacing: 1
                                renderType: Text.NativeRendering
                            }

                            Repeater {
                                model: group.modelData.items

                                Row {
                                    id: line
                                    required property var modelData
                                    spacing: 16

                                    Text {
                                        width: keyWidth.advanceWidth * column.keyChars
                                        text: line.modelData[0]
                                        color: Theme.accent
                                        font.family: Theme.themeMono
                                        font.pixelSize: Mode.barFont
                                        renderType: Text.NativeRendering
                                    }

                                    Text {
                                        width: column.width - keyWidth.advanceWidth * column.keyChars - 16
                                        text: line.modelData[1].charAt(0).toLowerCase() + line.modelData[1].slice(1)
                                        wrapMode: Text.Wrap
                                        color: Theme.fg
                                        font.family: Theme.themeMono
                                        font.pixelSize: Mode.barFont
                                        renderType: Text.NativeRendering
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

}
