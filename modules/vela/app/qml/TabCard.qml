import QtQuick
import QtQuick.Effects
import Vela.Core

Item {
    id: card

    required property var tab
    required property var board
    property bool joinLeft: false
    property bool joinRight: false

    readonly property bool picked: board.cursor === tab.uid
    readonly property bool current: board.win.currentUid === tab.uid
    readonly property var page: board.win.pages[tab.uid] ?? null
    readonly property int captionHeight: Theme.sizeSmall + 16

    Component.onCompleted: board.cards[tab.uid] = card
    Component.onDestruction: {
        if (board.cards[tab.uid] === card)
            delete board.cards[tab.uid];
    }

    opacity: board.dragUid === tab.uid ? 0.35 : 1

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.bgAlt
        }

        Image {
            id: shot
            width: parent.width
            height: parent.height - card.captionHeight
            source: card.page ? card.page.thumb() : ""
            cache: false
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            horizontalAlignment: Image.AlignHCenter
            verticalAlignment: Image.AlignTop
            mipmap: true
            opacity: card.tab.asleep ? 0.55 : 1
        }

        SiteIcon {
            visible: shot.status !== Image.Ready
            anchors.centerIn: shot
            size: 32
            url: card.tab.url
            icon: card.tab.icon
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: card.captionHeight
            color: card.picked ? Theme.accent : hover.hovered ? Qt.tint(Theme.bgAlt, Theme.raw(Theme.fg, 0.08)) : Theme.bgAlt

            SiteIcon {
                id: icon
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                url: card.tab.url
                icon: card.tab.icon
                tone: card.picked ? Theme.bg : Theme.fgMuted
            }

            Text {
                anchors.left: icon.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.rightMargin: hover.hovered ? 30 : 10
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: card.tab.title
                color: card.picked ? Theme.bg : card.current ? Theme.accent : Theme.fg
                font.family: Theme.sans
                font.pixelSize: Theme.sizeSmall
                font.weight: card.current ? Font.Medium : Font.Normal
            }

            Text {
                visible: hover.hovered
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                color: closeMouse.containsMouse ? Theme.error : card.picked ? Theme.bg : Theme.fgMuted
                font.family: Theme.sans
                font.pixelSize: Theme.size
            }
        }
    }

    Rectangle {
        id: shape
        anchors.fill: parent
        visible: false
        layer.enabled: true
        radius: Theme.radius
        topLeftRadius: card.joinLeft ? 2 : radius
        bottomLeftRadius: topLeftRadius
        topRightRadius: card.joinRight ? 2 : radius
        bottomRightRadius: topRightRadius
    }

    HoverHandler {
        id: hover
        enabled: card.board.dragUid === ""
    }

    MouseArea {
        id: mouse

        property point from
        property bool moved: false

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        preventStealing: true
        onPressed: e => {
            from = Qt.point(e.x, e.y);
            moved = false;
        }
        onPositionChanged: e => {
            const at = mapToItem(card.board, e.x, e.y);
            if (card.board.dragUid !== "")
                card.board.dragMove(at);
            else if (!moved && (e.buttons & Qt.LeftButton) && Math.hypot(e.x - from.x, e.y - from.y) > 8) {
                moved = true;
                card.board.dragStart(card, at);
            }
        }
        onReleased: e => {
            if (card.board.dragUid !== "")
                card.board.dragEnd();
            else if (moved)
                return;
            else if (e.button === Qt.MiddleButton)
                card.board.close(card.tab.uid);
            else if (contains(Qt.point(e.x, e.y)))
                card.board.pick(card.tab.uid);
        }
        onCanceled: card.board.dragCancel()
    }

    MouseArea {
        id: closeMouse
        visible: hover.hovered
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 30
        height: card.captionHeight
        hoverEnabled: true
        onClicked: card.board.close(card.tab.uid)
    }
}
