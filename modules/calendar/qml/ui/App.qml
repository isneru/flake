import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"

Rectangle {
    id: root

    color: Style.chrome

    readonly property Item page: Cal.view === "day" ? dayView : Cal.view === "week" ? weekView : Cal.view === "month" ? null : agendaView
    readonly property Flickable list: root.page?.list ?? null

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
            id: main

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Style.inset
            Layout.bottomMargin: Style.inset
            Layout.rightMargin: Style.inset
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
                anchors.margins: 28
                anchors.topMargin: 24
                anchors.rightMargin: 24
                anchors.bottomMargin: 16
                spacing: 18

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: Cal.title
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.display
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
                        glyph: "chevron-left"
                        onActivated: Cal.step(-1)
                    }

                    IconButton {
                        glyph: "calendar-days"
                        active: Cal.day === Cal.midnight(Cal.now)
                        onActivated: Cal.today()
                    }

                    IconButton {
                        glyph: "chevron-right"
                        onActivated: Cal.step(1)
                    }
                }

                Item {
                    id: pane
                    property real rise: 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    opacity: rise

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
                            paneIn.restart();
                        }
                        function onViewChanged() {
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

                    Loader {
                        anchors.fill: parent
                        active: Cal.view === "month"

                        sourceComponent: MonthView {}
                    }

                    AgendaView {
                        id: agendaView
                        anchors.fill: parent
                        visible: Cal.view === "agenda"
                    }
                }
            }


            Rectangle {
                visible: Cal.error !== ""
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width - 60, problem.implicitWidth + 28)
                height: problem.implicitHeight + 16
                z: 20
                radius: Style.r(10)
                color: Qt.tint(Theme.bgAlt, Theme.alpha(Theme.error, 0.22))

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

        Editor {
            id: editor
            Layout.preferredWidth: 380
            Layout.fillHeight: true
            Layout.topMargin: Style.inset
            Layout.bottomMargin: Style.inset
            Layout.rightMargin: Style.inset
            visible: Cal.editing !== null
        }
    }
}
