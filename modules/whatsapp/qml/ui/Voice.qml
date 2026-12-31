import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import "root:/singletons"
import "root:/store"
import "root:/components"

RowLayout {
    id: root

    required property string key
    required property string file
    required property real secs
    required property string wave

    readonly property bool mine: Chats.playing === root.key
    readonly property bool loading: !root.file && !!Chats.loading[root.key]
    readonly property var player: deck.item
    property real rate: 1
    readonly property bool running: root.player?.playbackState === MediaPlayer.PlayingState
    readonly property real length: root.player?.duration > 0 ? root.player.duration / 1000 : root.secs
    readonly property real progress: root.player && root.length > 0 ? root.player.position / 1000 / root.length : 0
    readonly property var samples: {
        const v = root.wave ? root.wave.split(",").map(Number) : [];
        return v.length ? v : Array(32).fill(30);
    }

    spacing: 10

    function toggle(): void {
        if (!root.mine) {
            Chats.playing = root.key;
            if (!root.file)
                Chats.load(root.key);
            else
                Qt.callLater(root.play);
        } else if (root.running) {
            root.player.pause();
        } else {
            root.player.play();
        }
    }

    function play(): void {
        root.player?.play();
    }

    onFileChanged: if (root.mine && root.file)
        Qt.callLater(root.play)

    LazyLoader {
        id: deck
        active: root.mine

        MediaPlayer {
            source: root.file ? `file://${root.file}` : ""
            playbackRate: root.rate
            audioOutput: AudioOutput {}
            onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia)
                Chats.playing = ""
        }
    }

    Rectangle {
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        color: playHover.hovered ? Theme.accent : Theme.alpha(Theme.accent, 0.18)

        HoverHandler {
            id: playHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.toggle()
        }

        Icon {
            anchors.centerIn: parent
            text: root.loading ? "hourglass" : root.running ? "pause" : "play"
            size: 20
            color: playHover.hovered ? Style.onAccent : Theme.accent
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 120
        Layout.preferredHeight: plot.implicitHeight

        LedPlot {
            id: plot
            width: parent.width
            cell: 3
            rows: 8
            slots: Math.max(8, Math.floor(parent.width / 4))
            peak: 100
            field: "v"
            running: root.running
            data: {
                const src = root.samples;
                const n = plot.slots;
                const out = [];
                for (let i = 0; i < n; i++) {
                    const a = Math.floor(i * src.length / n);
                    const b = Math.max(a + 1, Math.floor((i + 1) * src.length / n));
                    let peak = 0;
                    for (let j = a; j < b && j < src.length; j++)
                        peak = Math.max(peak, src[j]);
                    out.push({
                        v: Math.max(12, peak),
                        at: (i + 0.5) / n
                    });
                }
                return out;
            }
            tintOf: {
                const p = root.progress;
                return d => d.at <= p ? Theme.accent : Style.dim;
            }
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: point => {
                if (root.player?.duration > 0)
                    root.player.position = point.position.x / parent.width * root.player.duration;
                else
                    root.toggle();
            }
        }
    }

    Column {
        spacing: 1

        Text {
            text: root.mine ? Style.duration((root.player?.position ?? 0) / 1000) : Style.duration(root.length)
            font.family: Style.monoFamily
            font.pixelSize: Style.tiny
            color: Theme.time
        }

        Text {
            visible: root.mine
            text: `${root.rate}×`
            font.family: Style.monoFamily
            font.pixelSize: Style.tiny
            color: rateHover.hovered ? Theme.accent : Style.muted

            HoverHandler {
                id: rateHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: root.rate = root.rate >= 2 ? 1 : root.rate + 0.5
            }
        }
    }
}
