import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"
import "root:/ui"
import "root:/data"

Item {
    id: root

    readonly property int gap: 18
    readonly property int laneWidth: 300
    readonly property var open: Board.open
    readonly property var next: root.open.filter(d => d.due > Board.now).sort((a, b) => a.due - b.due)[0] ?? null
    readonly property bool pinned: width >= 1400
    readonly property bool showDetail: !Board.adding && Board.current !== null && (root.pinned || Board.detail)
    readonly property bool drawer: Board.adding || root.showDetail
    property string flash: ""

    function copy(): void {
        root.flash = Board.copy() ? "timeline copied" : "nothing upcoming to copy";
        flashTimer.restart();
    }

    Timer {
        id: flashTimer
        interval: 2000
        onTriggered: root.flash = ""
    }

    onPinnedChanged: root.pick()
    Component.onCompleted: root.pick()

    function pick(): void {
        if (root.pinned && !Board.adding && !Board.current && root.open.length)
            Board.select((root.next ?? root.open[0]).file);
    }

    Keys.onPressed: event => {
        event.accepted = root.command(event);
    }

    Shortcut {
        sequence: "Escape"
        enabled: Board.adding
        onActivated: Board.adding = false
    }

    Connections {
        target: Board
        function onAddingChanged(): void {
            if (Board.adding)
                form.start();
            else {
                root.forceActiveFocus();
                root.pick();
            }
        }
        function onColumnsChanged(): void {
            root.pick();
        }
        function onViewChanged(): void {
            paneIn.restart();
            Qt.callLater(root.reveal);
        }
    }

    function command(event): bool {
        if (Board.adding)
            return false;
        switch (event.key) {
        case Qt.Key_Left:
            return root.move(-1, 0);
        case Qt.Key_Right:
            return root.move(1, 0);
        case Qt.Key_Up:
            return root.move(0, -1);
        case Qt.Key_Down:
            return root.move(0, 1);
        case Qt.Key_Return:
        case Qt.Key_Enter:
            Board.detail = Board.current !== null && !Board.detail;
            return true;
        case Qt.Key_Escape:
            if (Board.error)
                Board.error = "";
            else
                Board.detail = false;
            return true;
        }
        switch (event.text) {
        case "h":
            return root.move(-1, 0);
        case "l":
            return root.move(1, 0);
        case "k":
            return root.move(0, -1);
        case "j":
            return root.move(0, 1);
        case "n":
            Board.adding = true;
            return true;
        case "o":
            if (Board.current)
                Board.edit(Board.current);
            return true;
        case "r":
            Board.reload();
            return true;
        case "y":
            root.copy();
            return true;
        case "v":
            Board.show(Board.views[(Board.views.findIndex(v => v.key === Board.view) + 1) % Board.views.length].key);
            return true;
        case "1":
        case "2":
        case "3":
        case "4":
            Board.show(Board.views[Number(event.text) - 1].key);
            return true;
        }
        return false;
    }

    function at(): var {
        const c = Board.lanes.findIndex(l => l.deadlines.some(d => d.file === Board.selected));
        return { c: c, r: c < 0 ? 0 : Board.lanes[c].deadlines.findIndex(d => d.file === Board.selected) };
    }

    function reveal(): void {
        const p = root.at();
        if (p.c < 0)
            return;
        if (Board.view === "list")
            rows.reveal(p.r);
        else
            lanes.reveal(p.c);
    }

    function move(dc: int, dr: int): bool {
        const cols = Board.lanes;
        if (!cols.length)
            return true;
        let { c, r } = root.at();
        if (c < 0)
            c = 0;
        else {
            c = Math.max(0, Math.min(cols.length - 1, c + dc));
            r = Math.max(0, Math.min(cols[c].deadlines.length - 1, r + dr));
        }
        Board.select(cols[c].deadlines[r].file);
        root.reveal();
        return true;
    }

    Rectangle {
        anchors.fill: parent
        color: Style.chrome
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.inset
        anchors.topMargin: 18
        anchors.rightMargin: root.drawer ? 420 + Style.inset * 2 : Style.inset
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 20
            Layout.rightMargin: 12
            spacing: 10

            Column {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "Deadlines"
                    font.family: Style.family
                    font.pixelSize: Style.display
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.flash || (!Board.loaded ? "" : root.open.length === 0 ? "nothing due" : root.open.length + (root.open.length === 1 ? " open in " : " open across ") + Board.columns.length + (Board.columns.length === 1 ? " course" : " courses") + (root.next ? ", next is " + root.next.label + " " + Board.remaining(root.next.due) : ""))
                    font.family: Style.family
                    font.pixelSize: Style.row
                    color: Style.dim
                }
            }

            ViewTabs {
                options: Board.views
                current: Board.view
                onPicked: key => Board.show(key)
            }

            IconButton {
                glyph: "copy"
                onActivated: root.copy()
            }

            IconButton {
                glyph: "refresh-cw"
                onActivated: Board.reload()
            }

            TextButton {
                text: "New deadline"
                glyph: "plus"
                filled: true
                onActivated: Board.adding = true
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Style.r(14)
            color: Style.card

            Rectangle {
                z: 100
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                border.width: 1
                border.color: Theme.border
            }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            anchors.rightMargin: 0
            anchors.bottomMargin: 12
            spacing: 18

        Timeline {
            Layout.fillWidth: true
            Layout.rightMargin: 24
            Layout.preferredHeight: implicitHeight
        }

        Item {
            id: pane
            property real rise: 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: pane.rise

            NumberAnimation {
                id: paneIn
                target: pane
                property: "rise"
                from: 0
                to: 1
                duration: 190
                easing.type: Easing.OutQuint
            }

            Flickable {
                id: lanes
                anchors.fill: parent
                visible: Board.view !== "list"
                contentWidth: row.implicitWidth
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                function reveal(i: int): void {
                    const x = i * (root.laneWidth + root.gap);
                    if (x < contentX)
                        contentX = x;
                    else if (x + root.laneWidth > contentX + width)
                        contentX = Math.min(contentWidth - width, x + root.laneWidth - width);
                }

                Row {
                    id: row
                    height: lanes.height
                    spacing: root.gap

                    Repeater {
                        model: Board.view === "list" ? [] : Board.lanes

                        Lane {
                            required property var modelData
                            lane: modelData
                            width: root.laneWidth
                            height: row.height
                        }
                    }
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 48
                visible: lanes.visible && lanes.contentX < lanes.contentWidth - lanes.width - 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(Style.card.r, Style.card.g, Style.card.b, 0) }
                    GradientStop { position: 1; color: Style.card }
                }
            }

            Rows {
                id: rows
                anchors.fill: parent
                visible: Board.view === "list"
                items: Board.view === "list" ? Board.open : []
            }

            Skeleton {
                width: Math.min(parent.width - 24, 620)
                loading: !Board.loaded && !Board.error
            }

            Empty {
                anchors.centerIn: parent
                visible: Board.loaded && Board.lanes.length === 0
                glyph: "circle-check"
                title: "Nothing due"
                detail: "Every deadline note is done."
            }
        }
        }
        }
    }

    Detail {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: Style.inset
        width: 420
        pinned: root.pinned
        visible: root.showDetail
    }

    NewDeadline {
        id: form
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: Style.inset
        width: 420
        visible: Board.adding
    }

    Rectangle {
        visible: Board.error !== ""
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 60, problem.implicitWidth + 28)
        height: problem.implicitHeight + 16
        z: 20
        radius: Style.r(10)
        color: Qt.tint(Theme.bgAlt, Theme.alpha(Theme.error, 0.22))

        TapHandler {
            onTapped: Board.error = ""
        }

        Text {
            id: problem
            anchors.centerIn: parent
            width: parent.width - 28
            text: Board.error.charAt(0).toUpperCase() + Board.error.slice(1)
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.small
            color: Style.text
        }
    }
}
