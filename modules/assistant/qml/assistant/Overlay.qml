import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/components"
import "root:/ui"

Item {
    id: root

    property alias voice: voice
    property size card: Qt.size(0, 0)
    property bool up: false
    readonly property int gap: 40

    readonly property var place: [Math.round((width - card.width) / 2), Math.round(up ? gap : height - gap - card.height), Math.round(card.width), Math.round(card.height)]
    onPlaceChanged: tell.restart()

    Timer {
        id: tell
        interval: 60
        onTriggered: voice.room(...root.place)
    }

    // The only part of the drawing that takes the mouse: its button, or all of it when small.
    readonly property rect grip: !sheet.open ? Qt.rect(0, 0, 0, 0) : sheet.small ? Qt.rect(sheet.x, sheet.y, sheet.width, sheet.height) : Qt.rect(sheet.x + shrink.x, sheet.y + shrink.y, shrink.width, shrink.height)

    function clear(x: real, y: real): void {
        const reach = card.height + gap + 40;
        const across = Math.abs(x - width / 2) < card.width / 2 + 40;
        up = across && (up ? y >= reach : y > height - reach);
    }

    Backend {
        id: voice
        property bool wasSmall: false
        onPeekChanged: {
            const before = wasSmall || sheet.small;
            sheet.small = peek === 0 && before && !board.empty;
            wasSmall = peek > 0 && before;
        }
        onMutedChanged: if (muted) {
            root.up = false;
            pointer.shown = false;
        }
        onStep: line => {
            if (line.mostra)
                board.clear(null);
            if (line.mostra || line.limpa)
                voice.peek = 0;
            if (line.limpa === true)
                sheet.small = false;
            glass.begin(line);
            board.begin(line);
            if (line.grande !== undefined && line.grande !== null)
                sheet.big = line.grande;
        }
        onShape: (n, op) => {
            if (op.onde !== "ecra")
                voice.peek = 0;
            glass.take(n, op);
            board.take(n, op);
        }
        onTimed: (n, dur) => {
            glass.stretch(n, dur);
            board.stretch(n, dur);
        }
        onTouched: (x, y) => {
            glass.point(x, y);
            pointer.press();
        }
        onShown: (x, y) => {
            glass.clear(null);
            glass.point(x, y);
        }
        onCut: {
            glass.drop();
            board.drop();
            root.up = false;
        }
        onMoved: {
            glass.drop();
            glass.clear(null);
            pointer.shown = false;
        }
    }

    Board {
        id: glass
        anchors.fill: parent
        area: voice.seen
        halo: true
        paused: voice.paused
        wants: op => op.onde === "ecra"
        onPointed: (x, y) => {
            if (!pointer.shown) {
                pointer.x = root.width / 2;
                pointer.y = root.up ? root.gap + root.card.height : root.height - root.gap - root.card.height;
            }
            root.clear(x, y);
            pointer.shown = true;
            pointer.x = x;
            pointer.y = y;
        }
    }

    Rectangle {
        readonly property bool open: !board.empty || voice.peek > 0
        readonly property bool wide: big || voice.peek > 0
        property bool big: false
        property bool small: false
        // The card's top. The drawings never cover its buttons.
        readonly property real floor: root.height - root.gap - root.card.height
        readonly property real middle: (root.height - height) / 2

        y: small ? parent.height - root.gap - height : wide ? (floor - height) / 2 : root.up ? Math.max(middle, root.gap + root.card.height + 12) : Math.min(middle, floor - height - 12)
        x: small ? parent.width - width - 24 : wide ? (root.width - width) / 2 : pointer.shown && pointer.x > root.width / 2 ? 24 : root.width - width - 24
        width: small ? 220 : Math.min(wide ? root.width * 0.72 : Math.min(root.width * 0.46, 900), (floor - 72) * 1200 / 640)
        id: sheet
        height: width * 640 / 1200 + 24
        radius: 14
        color: Theme.bg
        border.width: 1
        border.color: Theme.edge
        opacity: open ? 1 : 0
        scale: open ? 1 : 0.97
        onOpenChanged: if (!open)
            big = small = false

        Behavior on x {
            enabled: sheet.open
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }
        Behavior on y {
            enabled: sheet.open
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }
        Behavior on width {
            enabled: sheet.open
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }

        Behavior on opacity {
            NumberAnimation { duration: Motion.morph }
        }
        Behavior on scale {
            NumberAnimation { duration: Motion.morph; easing.type: Motion.curve }
        }

        Board {
            id: board
            anchors.fill: parent
            anchors.margins: 12
            paused: voice.paused
            wants: op => op.onde !== "ecra"
            visible: voice.peek === 0
        }
        Board {
            anchors.fill: parent
            anchors.margins: 12
            still: true
            shown: voice.figures[voice.peek] ?? []
        }

        HoverHandler {
            id: over
            enabled: sheet.small
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: sheet.small
            onTapped: sheet.small = false
        }
        Icon {
            visible: sheet.small && over.hovered
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            text: "maximize-2"
            size: 14
            color: Theme.accent
        }
        IconButton {
            id: shrink
            visible: !sheet.small
            x: parent.width - width - 10
            y: 10
            glyph: "minimize-2"
            onActivated: sheet.small = true
        }
    }

    Pointer {
        id: pointer
    }
}
