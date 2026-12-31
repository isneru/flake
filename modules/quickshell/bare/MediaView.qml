import QtQuick
import "root:/singletons"
import "root:/components"

Item {
    id: root

    readonly property var p: BareState.mediaPlayer
    readonly property int art: cover.status === Image.Ready ? Math.round(Mode.barFont * 8) : 0
    readonly property int lead: art ? art + gap : 0
    readonly property bool timed: !!p && p.length > 0
    readonly property real frac: timed ? Math.max(0, Math.min(1, p.position / p.length)) : 0

    readonly property int gap: 20

    implicitHeight: Math.max(art, info.implicitHeight + (progress.visible ? 16 + progress.implicitHeight : 0))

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

    Rounded {
        width: root.art
        height: root.art
        visible: root.art > 0

        Image {
            id: cover
            anchors.fill: parent
            source: root.p?.trackArtUrl ?? ""
            sourceSize: Qt.size(Math.round(Mode.barFont * 16), Math.round(Mode.barFont * 16))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Column {
        id: info
        x: root.lead
        width: root.width - x
        spacing: 4

        Label {
            width: parent.width
            text: BareState.bareTitle(root.p?.trackTitle ?? "", root.p?.trackArtist ?? "")
            font.pixelSize: Math.round(Mode.barFont * 1.6)
        }
        Label {
            width: parent.width
            visible: !!root.p?.trackArtist
            text: root.p?.trackArtist ?? ""
            color: Theme.named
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
        x: root.lead
        y: root.height - height
        width: root.width - x
        spacing: 12

        Label {
            id: at
            text: Menu.clock(root.p?.position ?? 0)
            color: Theme.time
        }
        Led {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - at.width - len.width - parent.spacing * 2
            cell: 4
            rows: 2
            outline: false
            interactive: false
            glide: 0
            segments: [{ start: 0, end: Math.max(0, Math.min(1, root.shown)), color: Theme.accent, density: 0.6, gain: 1 }]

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
