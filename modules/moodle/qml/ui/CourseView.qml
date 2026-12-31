import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    readonly property var course: Moodle.course
    readonly property var detail: Moodle.detail
    readonly property var sections: Moodle.detailReady ? root.detail.sections.map((s, i) => Object.assign({ key: `${i} ${s.name}` }, s)) : []
    readonly property var grades: Moodle.detailReady ? root.detail.grades : []
    readonly property var posts: Moodle.detailReady ? root.detail.announcements : []
    readonly property var assessments: Moodle.detailReady ? root.detail.assessments : []
    readonly property bool excluded: root.course && root.course.hidden ? true : false
    readonly property Flickable list: Moodle.tab === "content" ? contentList : Moodle.tab === "work" ? workList : Moodle.tab === "grades" ? gradeList : Moodle.tab === "notes" ? noteList : newsList

    function step(n: int): void {
        const keys = tabs.options.map(o => o.key);
        Moodle.tab = keys[(keys.indexOf(Moodle.tab) + n + keys.length) % keys.length];
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 32
        anchors.rightMargin: 24
        anchors.bottomMargin: 20
        spacing: 18

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: root.course ? Moodle.title(root.course.fullname) : ""
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.display
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.course ? Moodle.code(root.course.shortname) : ""
                        font.family: Style.monoFamily
                        font.pixelSize: Style.small
                        font.letterSpacing: 0.6
                        color: Theme.named
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            const c = root.course;
                            if (!c)
                                return "";
                            const parts = [];
                            if (c.term)
                                parts.push(c.term);
                            if (c.classification === "past")
                                parts.push("archived");
                            if (c.files > 0)
                                parts.push(c.files + " files");
                            return parts.join(", ");
                        }
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.row
                        color: Style.dim
                    }
                }
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: "pin"
                active: root.course && root.course.pinned
                onActivated: Moodle.toggle("pin", Moodle.courseId, !(root.course && root.course.pinned))
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: root.course && root.course.hidden ? "eye-off" : "eye"
                active: root.course && root.course.hidden
                onActivated: Moodle.toggle("hide", Moodle.courseId, !(root.course && root.course.hidden))
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: "notebook-pen"
                visible: root.course && root.course.home ? true : false
                onActivated: Moodle.newNote()
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: "folder-open"
                onActivated: Moodle.reveal((root.course && root.course.dir ? root.course.dir : "") + "/.")
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: "refresh-cw"
                spinning: Moodle.refreshing
                onActivated: Moodle.refresh(Moodle.courseId)
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                glyph: "external-link"
                onActivated: Moodle.browse(root.course ? root.course.url : "")
            }
        }

        ViewTabs {
            id: tabs
            Layout.fillWidth: true
            current: Moodle.tab
            options: [
                {
                    key: "content",
                    label: "Content"
                },
                {
                    key: "notes",
                    label: "Notes"
                },
                {
                    key: "work",
                    label: "Assessment"
                },
                {
                    key: "grades",
                    label: "Grades"
                },
                {
                    key: "news",
                    label: "Announcements"
                }
            ]
            onPicked: key => Moodle.tab = key
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Skeleton {
                width: parent.width
                loading: Moodle.courseId !== 0 && !Moodle.detailReady && !Moodle.detailFailed && !root.excluded && Moodle.tab !== "notes"
            }

            Empty {
                anchors.centerIn: parent
                visible: Moodle.detailFailed && !root.excluded && Moodle.tab !== "notes"
                glyph: "cloud-off"
                title: "Couldn't fetch this course"
            }

            Empty {
                anchors.centerIn: parent
                visible: root.excluded
                glyph: "eye-off"
                title: "Excluded from sync"
                detail: "Nothing is mirrored for this course and its files were removed.\nUnhide it, then run a full sync to get it back."
            }

            ListView {
                id: contentList
                anchors.fill: parent
                visible: Moodle.detailReady && Moodle.tab === "content"
                clip: true
                spacing: 18
                model: ScriptModel {
                    values: root.sections
                    objectProp: "key"
                }
                boundsBehavior: Flickable.StopAtBounds

                delegate: ColumnLayout {
                    id: section

                    required property var modelData

                    width: ListView.view.width
                    spacing: 6

                    Heading {
                        text: String(section.modelData.name)
                    }

                    Rich {
                        Layout.fillWidth: true
                        visible: section.modelData.html !== ""
                        text: section.modelData.html
                    }

                    Repeater {
                        model: ScriptModel {
                            values: section.modelData.modules
                            objectProp: "cmid"
                        }

                        delegate: ModuleRow {
                            required property var modelData
                            Layout.fillWidth: true
                            module: modelData
                        }
                    }
                }
            }

            ListView {
                id: workList
                anchors.fill: parent
                visible: Moodle.detailReady && Moodle.tab === "work"
                clip: true
                spacing: 6
                model: root.assessments
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: work

                    required property var modelData
                    readonly property bool submitted: work.modelData.state === "submitted"

                    function primary(): void {
                        Moodle.browse(work.modelData.url);
                    }

                    width: ListView.view.width
                    height: 58
                    radius: Style.r(10)
                    color: workHover.hovered ? Theme.alpha(Theme.bgAlt, 0.6) : Theme.alpha(Theme.bgAlt, 0)

                    HoverHandler {
                        id: workHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: work.primary()
                    }

                    Hint {
                        onActivated: work.primary()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Column {
                            Layout.preferredWidth: 34
                            spacing: -2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: work.modelData.due ? Qt.formatDateTime(new Date(work.modelData.due * 1000), "d") : "-"
                                font.family: Style.family
                                font.pixelSize: Style.title
                                font.weight: Font.DemiBold
                                color: work.submitted ? Style.muted : Style.text
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: work.modelData.due > 0
                                text: work.modelData.due ? Qt.formatDateTime(new Date(work.modelData.due * 1000), "MMM") : ""
                                font.family: Style.family
                                font.pixelSize: Style.tiny
                                color: Style.muted
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: Moodle.tidy(work.modelData.name)
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.row
                                font.weight: Font.Medium
                                color: Style.text
                            }

                            Text {
                                Layout.fillWidth: true
                                text: work.modelData.due ? Qt.formatDateTime(new Date(work.modelData.due * 1000), "dddd, HH:mm") : "No due date"
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: Theme.time
                            }
                        }

                        Chip {
                            visible: work.modelData.state !== ""
                            text: work.modelData.state
                            tint: work.submitted ? Theme.success : Theme.warning
                        }

                        Text {
                            visible: work.modelData.due > 0
                            text: Moodle.until(work.modelData.due)
                            font.family: Style.family
                            font.pixelSize: Style.body
                            font.weight: Font.DemiBold
                            color: work.submitted ? Style.muted : work.modelData.due < Date.now() / 1000 ? Theme.error : work.modelData.due - Date.now() / 1000 < 172800 ? Theme.warning : Style.dim
                        }
                    }
                }
            }

            ListView {
                id: gradeList
                anchors.fill: parent
                visible: Moodle.detailReady && Moodle.tab === "grades"
                clip: true
                spacing: 4
                model: root.grades
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: grade

                    required property var modelData
                    readonly property bool marked: /\d/.test(grade.modelData.grade || "")
                    readonly property string outOf: String(grade.modelData.range || "").split("-")[1] || ""
                    readonly property real frac: {
                        const pc = parseFloat(String(grade.modelData.percentage || "").replace(",", "."));
                        if (!isNaN(pc))
                            return Math.max(0, Math.min(1, pc / 100));
                        const g = parseFloat(String(grade.modelData.grade || "").replace(",", "."));
                        const t = parseFloat(grade.outOf);
                        return !isNaN(g) && t > 0 ? Math.max(0, Math.min(1, g / t)) : 0;
                    }

                    width: ListView.view.width
                    height: gradeBody.implicitHeight + 26
                    radius: Style.r(12)
                    color: Style.well

                    ColumnLayout {
                        id: gradeBody
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            Text {
                                Layout.fillWidth: true
                                text: Moodle.tidy(grade.modelData.name)
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.row
                                color: Style.text
                            }

                            Text {
                                visible: grade.modelData.weight !== ""
                                text: grade.modelData.weight
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: Theme.number
                            }

                            Row {
                                spacing: 3

                                Repeater {
                                    model: 20

                                    Rectangle {
                                        required property int index
                                        width: 6
                                        height: 6
                                        radius: Style.r(3)
                                        color: index < Math.round(grade.frac * 20) ? Theme.accent : Theme.alpha(Theme.fg, 0.08)
                                    }
                                }
                            }

                            Text {
                                Layout.preferredWidth: 70
                                horizontalAlignment: Text.AlignRight
                                text: grade.marked ? grade.modelData.grade + (grade.outOf ? " / " + grade.outOf : "") : "-"
                                font.family: Style.monoFamily
                                font.pixelSize: Style.body
                                font.weight: Font.DemiBold
                                color: grade.marked ? Theme.number : Style.faint
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: grade.modelData.feedback !== ""
                            text: grade.modelData.feedback
                            wrapMode: Text.WordWrap
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.muted
                        }
                    }
                }
            }

            ListView {
                id: newsList
                anchors.fill: parent
                visible: Moodle.detailReady && Moodle.tab === "news"
                clip: true
                spacing: 8
                model: ScriptModel {
                    values: root.posts
                    objectProp: "id"
                }
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: post

                    required property var modelData
                    property bool open: false

                    width: ListView.view.width
                    height: postBody.implicitHeight + 22
                    radius: Style.r(10)
                    color: postHover.hovered || post.open ? Style.surfaceHover : Style.well

                    HoverHandler {
                        id: postHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: post.open = !post.open
                    }

                    Hint {
                        onActivated: post.open = !post.open
                    }

                    ColumnLayout {
                        id: postBody
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.topMargin: 11
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: post.modelData.subject
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.row
                                font.weight: Font.Medium
                                color: Style.text
                            }

                            Text {
                                text: post.modelData.author
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: Theme.named
                            }

                            Text {
                                text: Moodle.stamp(post.modelData.time)
                                font.family: Style.family
                                font.pixelSize: Style.tiny
                                color: Theme.time
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: !post.open
                            text: post.modelData.text
                            maximumLineCount: 2
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: Style.muted
                        }

                        Rich {
                            Layout.fillWidth: true
                            visible: post.open
                            text: post.open ? post.modelData.html : ""
                        }
                    }
                }
            }

            Empty {
                anchors.centerIn: parent
                visible: Moodle.tab === "notes" && !root.excluded && Moodle.notes.length === 0
                glyph: "notebook-pen"
                title: "No notes yet"
            }

            ListView {
                id: noteList
                anchors.fill: parent
                visible: Moodle.tab === "notes"
                clip: true
                spacing: 2
                model: Moodle.notes
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: note

                    required property var modelData

                    width: ListView.view.width
                    height: 34
                    radius: Style.r(9)
                    color: noteHover.hovered ? Theme.alpha(Theme.bgAlt, 0.6) : Theme.alpha(Theme.bgAlt, 0)

                    HoverHandler {
                        id: noteHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: Moodle.openNote(note.modelData.path)
                    }

                    Hint {
                        onActivated: Moodle.openNote(note.modelData.path)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Icon {
                            text: "file-text"
                            size: 16
                            color: Theme.kind
                        }

                        Text {
                            Layout.fillWidth: true
                            text: note.modelData.name
                            elide: Text.ElideMiddle
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: Style.dim
                        }

                        Text {
                            text: note.modelData.day
                            font.family: Style.monoFamily
                            font.pixelSize: Style.tiny
                            color: Theme.time
                        }
                    }
                }
            }

            FastScroll {
                view: root.list
            }
        }
    }
}
