import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"

Rectangle {
    id: root

    color: Style.chrome

    property string prefix: ""

    HoverHandler {
        onPointChanged: reader.stirred()
    }

    Keys.onPressed: event => event.accepted = root.command(event)

    function command(event): bool {
        const prefix = root.prefix;
        root.prefix = "";
        if (event.key === Qt.Key_Escape) {
            if (Mail.query)
                Mail.query = "";
            else if (Mail.uid)
                Mail.uid = 0;
            return true;
        }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            Mail.step(event.key === Qt.Key_Down ? 1 : -1);
            return true;
        }
        if (event.key === Qt.Key_Delete) {
            Mail.remove();
            return true;
        }
        if (!event.text || event.modifiers & Qt.ControlModifier)
            return false;
        const key = prefix + event.text;
        if (prefix === "g") {
            const role = ({
                    i: "inbox",
                    c: "clutter",
                    s: "sent",
                    d: "drafts",
                    a: "archive",
                    t: "trash",
                    j: "junk"
                })[event.text];
            const f = Mail.folders.find(x => x.role === role);
            if (f)
                Mail.selectFolder(f.path);
            return true;
        }
        switch (key) {
        case "j":
            Mail.step(1);
            return true;
        case "k":
            Mail.step(-1);
            return true;
        case "/":
            list.focusSearch();
            return true;
        case "c":
            Mail.compose("new");
            compose.focusStart();
            return true;
        case "r":
            Mail.compose("reply");
            compose.focusBody();
            return true;
        case "a":
            Mail.compose("all");
            compose.focusBody();
            return true;
        case "f":
            Mail.compose("forward");
            compose.focusStart();
            return true;
        case "u":
            Mail.toggleSeen();
            return true;
        case "s":
            Mail.toggleFlag();
            return true;
        case "e":
            Mail.file();
            return true;
        case "d":
        case "#":
            Mail.remove();
            return true;
        case "i":
            Mail.toInbox();
            return true;
        case "R":
            Mail.sync();
            return true;
        case "v":
            Mail.simple = !Mail.simple;
            return true;
        case "g":
            root.prefix = "g";
            return true;
        }
        return false;
    }

    Login {
        anchors.fill: parent
        visible: Mail.indexLoaded && (Mail.status === "login" || Mail.status === "")
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        visible: Mail.status !== "login" && Mail.status !== ""

        Sidebar {
            Layout.preferredWidth: 220
            Layout.fillHeight: true
        }

        Rectangle {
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

        RowLayout {
            anchors.fill: parent
            spacing: 0

        MessageList {
            id: list
            readonly property bool reading: !!Mail.current || Mail.composing
            Layout.preferredWidth: Math.max(320, Math.min(420, root.width * 0.3))
            Layout.fillWidth: !reading
            Layout.fillHeight: true
            onDone: root.forceActiveFocus()
        }

        Rectangle {
            visible: list.reading
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            Layout.topMargin: 18
            Layout.bottomMargin: 18
            color: Theme.alpha(Theme.border, 0.5)
        }

        Item {
            visible: list.reading
            Layout.fillWidth: true
            Layout.fillHeight: true

            Reader {
                id: reader
                anchors.fill: parent
                visible: !Mail.composing
            }

            Compose {
                id: compose
                anchors.fill: parent
                visible: Mail.composing
                onDone: root.forceActiveFocus()
            }
        }
        }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        visible: Mail.error !== ""
        width: Math.min(root.width - 40, problem.implicitWidth + 28)
        height: problem.implicitHeight + 16
        radius: Style.r(10)
        color: Theme.bgAlt
        border.color: Theme.edge
        border.width: 1

        Text {
            id: problem
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.width - 68)
            text: Mail.error.charAt(0).toUpperCase() + Mail.error.slice(1)
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.body
            color: Style.text
        }

        TapHandler {
            onTapped: Mail.error = ""
        }
    }
}
