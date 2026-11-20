import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"

Item {
    id: root

    readonly property Item page: Cal.view === "day" ? dayView : Cal.view === "week" ? weekView : Cal.view === "month" ? monthView : agendaView
    readonly property Flickable list: root.page.list ?? null

    Keys.onPressed: event => {
        event.accepted = root.command(event);
    }

    Connections {
        target: Cal
        function onEditingChanged(): void {
            if (!Cal.editing)
                root.forceActiveFocus();
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: Cal.editing !== null
        onActivated: {
            if (editor.ask)
                editor.ask = "";
            else
                Cal.editing = null;
        }
    }

    Shortcut {
        sequences: ["Ctrl+Return", "Ctrl+Enter", "Ctrl+S"]
        enabled: Cal.editing !== null
        onActivated: editor.save()
    }

    function command(event): bool {
        if (event.modifiers & Qt.ControlModifier) {
            switch (event.key) {
            case Qt.Key_R:
                Cal.sync();
                return true;
            case Qt.Key_D:
                root.scroll(root.height / 2);
                return true;
            case Qt.Key_U:
                root.scroll(-root.height / 2);
                return true;
            }
            return false;
        }
        switch (event.key) {
        case Qt.Key_Left:
            Cal.step(-1);
            return true;
        case Qt.Key_Right:
            Cal.step(1);
            return true;
        case Qt.Key_Escape:
            Cal.error = "";
            return true;
        }
        switch (event.text) {
        case "h":
        case "l":
            Cal.step(event.text === "l" ? 1 : -1);
            return true;
        case "j":
            root.scroll(60);
            return true;
        case "k":
            root.scroll(-60);
            return true;
        case "t":
            Cal.today();
            return true;
        case "d":
            Cal.view = "day";
            return true;
        case "w":
            Cal.view = "week";
            return true;
        case "m":
            Cal.view = "month";
            return true;
        case "a":
            Cal.view = "agenda";
            return true;
        case "n":
            root.create();
            return true;
        case "r":
            Cal.sync();
            return true;
        }
        return false;
    }

    function scroll(dy: real): void {
        const view = root.list;
        const span = view ? view.contentHeight - view.height : 0;
        if (span <= 0)
            return;
        const lo = view.originY;
        view.contentY = Math.max(lo, Math.min(lo + span, view.contentY + dy));
        Qt.callLater(() => view.returnToBounds());
    }

    function create(): void {
        const d = new Date(Cal.midnight(Cal.day) === Cal.midnight(Date.now()) ? Date.now() : Cal.day);
        if (Cal.midnight(Cal.day) === Cal.midnight(Date.now()))
            d.setHours(d.getHours() + 1, 0, 0, 0);
        else
            d.setHours(9);
        Cal.draft(d.getTime(), d.getTime() + 3600000, false);
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            Layout.preferredWidth: 260
            Layout.fillHeight: true
            onCreate: root.create()
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: Theme.border
        }

        Rectangle {
            id: main

            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.bg

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                anchors.rightMargin: Cal.editing ? editor.width + 22 : 22
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: Cal.title
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.title
                        font.weight: Font.DemiBold
                        color: Style.text
                    }

                    ViewTabs {
                        current: Cal.view
                        options: [
                            {
                                key: "day",
                                label: "Day"
                            },
                            {
                                key: "week",
                                label: "Week"
                            },
                            {
                                key: "month",
                                label: "Month"
                            },
                            {
                                key: "agenda",
                                label: "Agenda"
                            }
                        ]
                        onPicked: key => Cal.view = key
                    }

                    Item {
                        Layout.preferredWidth: 6
                    }

                    IconButton {
                        glyph: "chevron_left"
                        onActivated: Cal.step(-1)
                    }

                    IconButton {
                        glyph: "today"
                        active: Cal.day === Cal.midnight(Cal.now)
                        onActivated: Cal.today()
                    }

                    IconButton {
                        glyph: "chevron_right"
                        onActivated: Cal.step(1)
                    }
                }

                Item {
                    id: pane
                    property string view: ""
                    property double first: 0
                    property real rise: 1
                    property int dir: 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    opacity: rise
                    transform: Translate { x: (1 - pane.rise) * 14 * pane.dir }

                    Component.onCompleted: {
                        view = Cal.view;
                        first = Cal.first;
                    }

                    NumberAnimation {
                        id: paneIn
                        target: pane
                        property: "rise"
                        from: 0
                        to: 1
                        duration: 190
                        easing.type: Easing.OutQuint
                    }

                    Connections {
                        target: Cal
                        function onFirstChanged() {
                            pane.dir = Cal.view === pane.view && Cal.first < pane.first ? -1 : 1;
                            pane.view = Cal.view;
                            pane.first = Cal.first;
                            paneIn.restart();
                        }
                        function onViewChanged() {
                            pane.dir = 1;
                            pane.view = Cal.view;
                            pane.first = Cal.first;
                            paneIn.restart();
                        }
                    }

                    TimeGrid {
                        id: dayView
                        anchors.fill: parent
                        days: 1
                        editor: editor
                        visible: Cal.view === "day"
                    }

                    TimeGrid {
                        id: weekView
                        anchors.fill: parent
                        days: 7
                        editor: editor
                        visible: Cal.view === "week"
                    }

                    MonthView {
                        id: monthView
                        anchors.fill: parent
                        visible: Cal.view === "month"
                    }

                    AgendaView {
                        id: agendaView
                        anchors.fill: parent
                        visible: Cal.view === "agenda"
                    }
                }
            }

            Editor {
                id: editor
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 380
                visible: Cal.editing !== null
            }

            Rectangle {
                visible: Cal.error !== ""
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width - 60, problem.implicitWidth + 28)
                height: problem.implicitHeight + 16
                z: 20
                color: Theme.alpha(Theme.error, 0.18)
                border.color: Theme.error
                border.width: 1

                TapHandler {
                    onTapped: Cal.error = ""
                }

                Text {
                    id: problem
                    anchors.centerIn: parent
                    width: parent.width - 28
                    text: Cal.error
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Style.text
                }
            }
        }
    }
}
