import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/ui"
import "root:/data"

Rectangle {
    id: root

    property string course: ""
    property double due: 0
    property string kind: "delivery"
    property string work: ""
    readonly property bool talk: root.kind !== "delivery"
    readonly property var works: Board.courses.find(c => c.code === root.course)?.work ?? []

    onCourseChanged: root.work = ""
    onTalkChanged: {
        const d = new Date(root.due);
        d.setHours(root.talk ? 9 : 23, root.talk ? 0 : 59, 0, 0);
        root.due = d.getTime();
    }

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

    function start(): void {
        root.course = Board.current ? Board.current.course : (Board.columns[0]?.code ?? Board.codes[0] ?? "");
        title.reset();
        root.kind = "delivery";
        root.work = "";
        const d = new Date();
        d.setHours(23, 59, 0, 0);
        root.due = d.getTime();
        picker.open = "";
        Board.error = "";
        title.focusInput();
    }

    function create(): void {
        if (root.course)
            Board.add(root.course, title.text.trim() || root.kind, Qt.formatDateTime(new Date(root.due), "dd/MM/yyyy HH:mm"), root.kind, root.work);
    }

    Column {
        x: 24
        y: 22
        width: parent.width - 48
        spacing: 16

        Item {
            width: parent.width
            height: 28

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "New " + root.kind
                font.family: Style.family
                font.pixelSize: Style.title
                font.weight: Font.DemiBold
                color: Style.text
            }

            IconButton {
                anchors.right: parent.right
                glyph: "x"
                onActivated: Board.adding = false
            }
        }

        Row {
            spacing: 6

            Choice {
                text: "Delivery"
                on: !root.talk
                onActivated: root.kind = "delivery"
            }

            Repeater {
                model: ["presentation", "test", "exam"]

                Choice {
                    required property string modelData
                    text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                    on: root.kind === modelData
                    onActivated: root.kind = modelData
                }
            }
        }

        Column {
            width: parent.width
            spacing: 6

            Text {
                text: "Course"
                font.family: Style.family
                font.pixelSize: Style.tiny
                font.weight: Font.Medium
                color: Style.muted
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: Board.codes

                    Choice {
                        required property string modelData
                        text: modelData.toUpperCase()
                        on: root.course === modelData
                        onActivated: root.course = modelData
                    }
                }
            }
        }

        Field {
            id: title
            width: parent.width
            label: "Name"
            placeholder: ({ delivery: "sprint 3", presentation: "assignment 2", test: "resit", exam: "optional" })[root.kind]
            onAccepted: root.create()
        }

        Column {
            visible: root.kind === "presentation"
            width: parent.width
            spacing: 6

            Text {
                text: "For"
                font.family: Style.family
                font.pixelSize: Style.tiny
                font.weight: Font.Medium
                color: Style.muted
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.works

                    Choice {
                        required property var modelData
                        text: modelData.title === modelData.slug.replace(/-/g, " ") ? modelData.title : modelData.slug + ": " + modelData.title
                        on: root.work === modelData.slug
                        onActivated: root.work = root.work === modelData.slug ? "" : modelData.slug
                    }
                }
            }

            Text {
                visible: root.works.length === 0
                text: "no deliverables in this course yet"
                font.family: Style.family
                font.pixelSize: Style.small
                color: Style.faint
            }
        }

        WhenPicker {
            id: picker
            width: parent.width
            label: root.talk ? "Starts" : "Due"
            value: root.due
            onDayPicked: day => {
                const d = new Date(root.due);
                const next = new Date(day);
                next.setHours(d.getHours(), d.getMinutes(), 0, 0);
                root.due = next.getTime();
            }
            onTimePicked: mins => {
                const d = new Date(root.due);
                d.setHours(0, mins, 0, 0);
                root.due = d.getTime();
            }
            onStepped: (part, n) => {
                const d = new Date(root.due);
                if (part === "date")
                    d.setDate(d.getDate() + n);
                else
                    d.setMinutes(d.getMinutes() + n * 15);
                root.due = d.getTime();
            }
        }

        TextButton {
            text: "Create"
            glyph: "plus"
            filled: true
            onActivated: root.create()
        }
    }
}
