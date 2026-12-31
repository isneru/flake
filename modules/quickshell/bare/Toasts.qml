import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/singletons"

PanelWindow {
    id: root

    readonly property int liveH: {
        let h = 0;
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i);
            if (it)
                h += it.height;
        }
        return Math.max(1, h - root.gap);
    }
    readonly property bool live: Notifs.cards.length > 0
    readonly property int inkW: {
        let w = 0, all = 0;
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i);
            if (!it)
                continue;
            all = Math.max(all, it.ink);
            if (!it.modelData.leaving)
                w = Math.max(w, it.ink);
        }
        return Math.max(120, w || all);
    }
    readonly property int maxW: Math.round((screen ? screen.width : 1920) / 2)
    readonly property int padTop: 18
    readonly property int padBottom: 20
    readonly property int padSide: 26
    readonly property int fall: 210
    readonly property int gap: 16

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
    anchors.left: true
    implicitWidth: root.maxW + root.padSide * 2 + root.fall
    implicitHeight: screen ? screen.height : 1080
    mask: Region {
        item: col
    }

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

    Scrim {
        x: -60
        y: -60
        width: root.inkW + root.padSide * 2 + 60
        height: 60 + root.padTop + root.liveH + root.padBottom
        opacity: root.live ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: root.live ? Motion.enter : Motion.exit; easing.type: Motion.curve }
        }

        Behavior on width {
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }
    }

    Column {
        id: col
        x: root.padSide
        y: root.padTop - root.gap
        width: root.inkW

        Repeater {
            id: rep
            model: cards

            Item {
                id: slot

                required property var model
                required property int index
                readonly property var modelData: model
                readonly property int full: card.height
                readonly property real ink: Math.min(root.maxW, card.lead + Math.max(appRow.implicitWidth, titleText.implicitWidth, bodyText.implicitWidth, actions.visible ? actions.childrenRect.width : 0))
                property real grow: 0

                width: root.maxW
                height: Math.round((full + root.gap) * grow)
                clip: true

                Component.onCompleted: grow = 1
                onGrowChanged: if (grow <= 0 && modelData.leaving) cards.remove(index)

                Behavior on grow {
                    NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
                }

                Reveal {
                    id: reveal
                    y: root.gap
                    shown: !slot.modelData.leaving
                    width: card.width
                    height: card.height
                    onMappedChanged: if (!mapped) slot.grow = 0

                    Item {
                        id: card

                        readonly property var modelData: slot.modelData
                        readonly property color tint: modelData.urgent ? Theme.error : Theme.accent
                        readonly property var acts: JSON.parse(modelData.acts || "[]")
                        readonly property int pic: Math.round(Theme.themeSize * 2.6)
                        readonly property int lead: pictureBox.visible ? pic + 14 : 0

                        width: root.maxW
                        height: Math.max(body.implicitHeight, pictureBox.visible ? card.pic : 0)

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.modelData.leaving
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => mouse.button === Qt.RightButton ? Notifs.dismiss(card.modelData.uid) : Notifs.activate(card.modelData.uid)
                        }

                        Rounded {
                            id: pictureBox
                            width: card.pic
                            height: card.pic
                            visible: card.modelData.image !== "" && picture.status === Image.Ready

                            Image {
                                id: picture
                                anchors.fill: parent
                                source: card.modelData.image
                                sourceSize.width: card.pic * 2
                                sourceSize.height: card.pic * 2
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                mipmap: true
                            }
                        }

                        Column {
                            id: body
                            anchors.left: parent.left
                            anchors.leftMargin: card.lead
                            anchors.right: parent.right
                            spacing: 4

                            Row {
                                id: appRow
                                spacing: 8
                                visible: card.modelData.app !== ""

                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: appIcon.ready ? appIcon.width : dots.width
                                    height: appIcon.height

                                    MarkIcon {
                                        id: appIcon
                                        width: Theme.themeSizeSmall
                                        height: Theme.themeSizeSmall
                                        source: card.modelData.icon
                                        tint: card.tint
                                    }

                                    Grid {
                                        id: dots
                                        visible: !appIcon.ready
                                        anchors.verticalCenter: parent.verticalCenter
                                        columns: 2
                                        spacing: 2

                                        Repeater {
                                            model: 4

                                            Rectangle {
                                                required property int index
                                                width: 4
                                                height: 4
                                                color: index === 0 || index === 3 ? card.tint : Theme.alpha(card.tint, 0.35)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: Math.min(implicitWidth, root.maxW - card.lead - 18)
                                    text: card.modelData.app.toLowerCase()
                                    color: card.tint
                                    elide: Text.ElideRight
                                    font.family: Theme.themeMono
                                    font.pixelSize: Theme.themeSizeSmall
                                    renderType: Text.NativeRendering
                                }
                            }

                            Text {
                                id: titleText
                                width: Math.min(implicitWidth, root.maxW - card.lead)
                                text: card.modelData.title
                                visible: text !== ""
                                maximumLineCount: 1
                                color: Theme.fg
                                elide: Text.ElideRight
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSize
                                renderType: Text.NativeRendering
                            }

                            Text {
                                id: bodyText
                                width: Math.min(implicitWidth, root.maxW - card.lead)
                                text: card.modelData.body
                                visible: text !== ""
                                maximumLineCount: 3
                                color: Theme.fgDim
                                elide: Text.ElideRight
                                font.family: Theme.themeMono
                                font.pixelSize: Theme.themeSizeSmall
                                renderType: Text.NativeRendering
                            }

                            Flow {
                                id: actions
                                width: root.maxW - card.lead
                                spacing: 8
                                topPadding: 4
                                visible: card.acts.length > 0

                                Repeater {
                                    model: card.acts

                                    TextButton {
                                        required property var modelData
                                        required property int index
                                        label: modelData.label
                                        primary: index === 0
                                        color: primary ? Theme.accent : Theme.bgAlt
                                        size: Theme.themeSizeSmall
                                        width: Math.min(implicitWidth, actions.width)
                                        onClicked: Notifs.invoke(card.modelData.uid, modelData.id)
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
