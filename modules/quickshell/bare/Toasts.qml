import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    readonly property int fullH: {
        let h = 0;
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i);
            if (it)
                h += it.full + (h ? col.spacing : 0);
        }
        return Math.max(1, h);
    }

    function sync() {
        const want = Notifs.cards;
        const ids = want.map(c => c.uid);
        for (let i = 0; i < cards.count; i++)
            if (!ids.includes(cards.get(i).uid))
                cards.setProperty(i, "leaving", true);
        want.forEach((c, n) => {
            const row = Object.assign({}, c, { leaving: false });
            for (let i = 0; i < cards.count; i++)
                if (cards.get(i).uid === c.uid)
                    return cards.set(i, row);
            cards.insert(Math.min(n, cards.count), row);
        });
    }

    visible: cards.count > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors.top: true
    anchors.right: true
    margins.top: Math.round((root.screen?.height ?? 1080) * 0.1)
    margins.right: 12
    implicitWidth: 340
    implicitHeight: root.fullH

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bare-toasts"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    onVisibleChanged: if (!visible) Notifs.hovered = false

    HoverHandler {
        onHoveredChanged: Notifs.hovered = hovered
    }

    ListModel {
        id: cards
    }

    Connections {
        target: Notifs
        function onCardsChanged() {
            root.sync();
        }
    }

    Component.onCompleted: sync()

    Column {
        id: col
        width: parent.width
        spacing: 6

        Repeater {
            id: rep
            model: cards

            Item {
                id: slot

                required property var model
                required property int index
                readonly property var modelData: model
                readonly property int full: card.height
                property real grow: 0

                width: col.width
                height: Math.round(full * grow)
                clip: true

                Component.onCompleted: grow = 1
                onGrowChanged: if (grow <= 0 && modelData.leaving) cards.remove(index)

                Behavior on grow {
                    NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                }

                Reveal {
                    id: reveal
                    shown: !slot.modelData.leaving
                    dir: -1
                    width: card.width
                    height: card.height
                    onMappedChanged: if (!mapped) slot.grow = 0

                    Rectangle {
                        id: card

                        readonly property var modelData: slot.modelData

                        width: col.width
                        height: body.implicitHeight + 16
                        radius: Mode.radius
                        color: modelData.urgent ? Theme.error : Theme.accent

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.modelData.leaving
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => mouse.button === Qt.RightButton ? Notifs.dismiss(card.modelData.uid) : Notifs.activate(card.modelData.uid)
                        }

                        Column {
                            id: body
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 4

                            Text {
                                width: parent.width
                                text: card.modelData.app
                                visible: text !== ""
                                color: Theme.bg
                                elide: Text.ElideRight
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize - 3
                                renderType: Text.NativeRendering
                            }

                            Text {
                                width: parent.width
                                text: card.modelData.title
                                visible: text !== ""
                                color: Theme.bg
                                elide: Text.ElideRight
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize
                                renderType: Text.NativeRendering
                            }

                            Text {
                                width: parent.width
                                text: card.modelData.body
                                visible: text !== ""
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                color: Theme.bg
                                elide: Text.ElideRight
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize - 2
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }
            }
        }
    }
}
