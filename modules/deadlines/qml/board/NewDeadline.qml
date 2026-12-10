import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/ui"
import "root:/data"

Rectangle {
    id: root

    property string course: ""
    property double due: 0
    property string kind: "deadline"
    property string work: ""
    readonly property bool talk: root.kind !== "deadline"
    readonly property var works: Board.courses.find(c => c.code === root.course)?.work ?? []

    onCourseChanged: root.work = ""
    onTalkChanged: {
        const d = new Date(root.due);
        d.setHours(root.talk ? 9 : 23, root.talk ? 0 : 59, 0, 0);
        root.due = d.getTime();
    }

    color: Theme.bg

    function start(): void {
        root.course = Board.current ? Board.current.course : (Board.columns[0]?.code ?? Board.codes[0] ?? "");
        title.reset();
        root.kind = "deadline";
        root.work = "";
        const d = new Date();
        d.setHours(23, 59, 0, 0);
        root.due = d.getTime();
        picker.open = "";
        Board.error = "";
        title.focusInput();
    }

    function create(): void {
        if (root.course && title.text.trim())
            Board.add(root.course, title.text.trim(), Qt.formatDateTime(new Date(root.due), "dd/MM/yyyy HH:mm"), root.kind, root.work);
    }

    Rectangle {
        width: 1
        height: parent.height
        color: Theme.border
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
                glyph: "close"
                onActivated: Board.adding = false
            }
        }

        Row {
            spacing: 6

            Choice {
                text: "Deadline"
                on: !root.talk
                onActivated: root.kind = "deadline"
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
            label: "Title"
            placeholder: ({ deadline: "Sprint 3", presentation: "Avaliação T2", test: "Ficha 4", exam: "Exame" })[root.kind]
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

        Text {
            width: parent.width
            text: (root.kind === "presentation" ? "Creates the note with sections to prepare, the speaking order and likely questions, then opens it in nvim." : root.talk ? "Creates the note with sections for the subject matter and what to study, then opens it in nvim." : "Creates the note with sections for what to deliver, the brief, the repo and the group, then opens it in nvim.") + (root.talk ? " The room and end time come from the class on the calendar at that time." : "")
            wrapMode: Text.Wrap
            font.family: Style.family
            font.pixelSize: Style.small
            color: Style.faint
        }

        TextButton {
            text: "Create"
            glyph: "add"
            filled: true
            onActivated: root.create()
        }
    }
}
