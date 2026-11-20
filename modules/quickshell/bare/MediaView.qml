import QtQuick
import "root:/singletons"

Item {
    id: root

    readonly property var p: BareState.mediaPlayer
    readonly property int art: Math.round(Mode.barFont * 8)
    readonly property bool timed: !!p && p.length > 0
    readonly property real frac: timed ? Math.max(0, Math.min(1, p.position / p.length)) : 0

    readonly property int gap: 20

    implicitHeight: Math.max(art, info.implicitHeight + 16 + progress.implicitHeight)

    property real shown: 0

    Component.onCompleted: shown = frac

    onFracChanged: {
        const jump = !root.p?.isPlaying || Math.abs(root.frac - root.shown) * (root.p?.length ?? 0) > 2;
        slide.stop();
        slide.from = root.shown;
        slide.to = root.frac;
        slide.duration = jump ? Motion.morph : 1000;
        slide.easing.type = jump ? Motion.curve : Easing.Linear;
        slide.start();
    }

    NumberAnimation {
        id: slide
        target: root
        property: "shown"
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Rectangle {
        width: root.art
        height: root.art
        color: Theme.bgAlt
        border.width: 1
        border.color: Theme.border

        Image {
            id: cover
            anchors.fill: parent
            anchors.margins: 1
            source: root.p?.trackArtUrl ?? ""
            sourceSize: Qt.size(root.art * 2, root.art * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Label {
            visible: cover.status !== Image.Ready
            anchors.centerIn: parent
            text: root.p ? "no cover" : "nothing playing"
            color: Theme.fgMuted
        }
    }

    Column {
        id: info
        x: root.art + root.gap
        width: root.width - x
        spacing: 4

        Label {
            width: parent.width
            text: root.p ? (root.p.trackTitle ? BareState.bareTitle(root.p.trackTitle, root.p.trackArtist ?? "") : "no track") : "Nothing is playing."
            font.pixelSize: Math.round(Mode.barFont * 1.6)
        }
        Label {
            width: parent.width
            visible: !!root.p?.trackArtist
            text: root.p?.trackArtist ?? ""
            color: Theme.fgDim
        }
        Label {
            width: parent.width
            visible: !!root.p?.trackAlbum
            text: root.p?.trackAlbum ?? ""
            color: Theme.fgMuted
        }
    }

    Row {
        id: progress
        visible: root.timed
        x: root.art + root.gap
        y: root.height - height
        width: root.width - x
        spacing: 12

        Label {
            id: at
            text: Menu.clock(root.p?.position ?? 0)
            color: Theme.fgDim
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - at.width - len.width - parent.spacing * 2
            height: 3
            color: Theme.border

            Rectangle {
                width: parent.width * root.shown
                height: parent.height
                color: Theme.accent
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: root.timed && root.p.canSeek
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => root.p.position = Math.max(0, Math.min(1, (mouse.x - 6) / (width - 12))) * root.p.length
            }
        }
        Label {
            id: len
            text: Menu.clock(root.p?.length ?? 0)
            color: Theme.fgMuted
        }
    }
}
