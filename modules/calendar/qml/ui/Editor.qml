import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    readonly property var source: Cal.editing
    readonly property bool fresh: root.source !== null && !root.source.id
    readonly property bool note: root.source !== null && !!root.source.file
    readonly property bool editable: root.source !== null && root.source.editable

    property string title: ""
    property string location: ""
    property string description: ""
    property string calendarId: ""
    property string colorId: ""
    property bool allDay: false
    property double s: 0
    property double t: 0
    property string problem: ""

    property string preset: ""
    property var custom: Recur.preset("weekly", 0)
    property string originalPreset: ""
    property string originalRule: ""
    property bool menu: false
    property string ask: ""

    readonly property bool series: root.source !== null && !!root.source.recurringId
    readonly property string rrule: root.preset === "" ? "" : Recur.build(root.preset === "custom" ? root.custom : Recur.preset(root.preset, root.s))
    readonly property bool ruleChanged: root.preset !== root.originalPreset || (root.preset === "custom" && root.rrule !== root.originalRule)
    readonly property string repeatLabel: root.preset === "custom" ? Recur.describe(root.custom, root.s) : Recur.label(root.preset, root.s)

    readonly property double shownEnd: root.allDay ? Cal.addDays(root.t, -1) : root.t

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

    onSourceChanged: if (root.source)
        root.load()

    function load(): void {
        const e = root.source;
        root.title = e.course && String(e.title).startsWith(`${e.course} - `) ? e.title.slice(e.course.length + 3) : (e.title === "(no title)" ? "" : e.title);
        root.location = e.location ?? "";
        root.description = e.description ?? "";
        root.calendarId = e.calendarId;
        root.colorId = e.colorId ?? "";
        root.allDay = e.allDay;
        root.s = e.s;
        root.t = e.t;
        root.problem = "";
        const line = (e.recurrence ?? []).find(l => l.startsWith("RRULE")) ?? "";
        root.originalRule = line ? Recur.build(Recur.parse(line)) : "";
        root.originalPreset = line ? Recur.match(line, e.s) : "";
        root.preset = root.originalPreset;
        root.custom = line ? Recur.parse(line) : Recur.preset("weekly", e.s);
        root.menu = false;
        root.ask = "";
        notes.text = root.description;
        notes.cursorPosition = 0;
        notesFlick.contentY = 0;
        Qt.callLater(() => titleField.focusInput());
    }

    function onDay(ms: double, day: double): double {
        const a = new Date(ms);
        const d = new Date(day);
        d.setHours(a.getHours(), a.getMinutes(), 0, 0);
        return d.getTime();
    }

    function atTime(ms: double, mins: int): double {
        const d = new Date(ms);
        d.setHours(0, mins, 0, 0);
        return d.getTime();
    }

    function moveStart(next: double): void {
        root.t += next - root.s;
        root.s = next;
    }

    function setAllDay(on: bool): void {
        if (on === root.allDay)
            return;
        if (on) {
            root.s = Cal.midnight(root.s);
            root.t = Math.max(Cal.addDays(root.s, 1), Cal.addDays(Cal.midnight(root.t - 1), 1));
        } else {
            const d = new Date(root.s);
            d.setHours(9);
            root.s = d.getTime();
            root.t = root.s + 3600000;
        }
        root.allDay = on;
    }

    function pickDay(day: double, start: bool): void {
        root.problem = "";
        if (start)
            root.moveStart(root.onDay(root.s, day));
        else
            root.t = root.allDay ? Cal.addDays(day, 1) : root.onDay(root.t, day);
    }

    function pickTime(mins: int, start: bool): void {
        root.problem = "";
        if (start)
            root.moveStart(root.atTime(root.s, mins));
        else
            root.t = root.atTime(root.t, mins);
    }

    function save(): void {
        if (!root.editable)
            return;
        for (const f of [titleField, placeField])
            f.committed(f.text);
        if (root.problem)
            return;
        if (!root.note && (root.t < root.s || (root.allDay && root.t <= root.s))) {
            root.problem = "It ends before it starts";
            return;
        }
        if (root.series && !root.fresh)
            root.ask = "save";
        else
            root.commit("");
    }

    function commit(scope: string): void {
        const d = {
            id: root.source.id,
            calendarId: root.calendarId,
            file: root.source.file ?? "",
            course: root.source.course ?? "",
            title: root.title.trim(),
            location: root.location.trim(),
            description: notes.text.trim(),
            allDay: root.allDay,
            s: root.s,
            t: root.note ? root.s : root.t,
            recurringId: root.source.recurringId ?? "",
            colorId: root.colorId,
            from: root.source.s,
            scope: scope
        };
        if (!root.note && (root.ruleChanged || (root.preset !== "" && root.preset !== "custom")))
            d.recurrence = root.rrule ? [root.rrule] : [];
        Cal.save(d);
    }

    function drop(scope: string): void {
        Cal.remove(Object.assign({}, root.source, {
            from: root.source.s
        }), scope);
    }

    function pick(key: string): void {
        if (key === "custom" && root.preset !== "custom")
            root.custom = root.rrule ? Recur.parse(root.rrule) : Recur.preset("weekly", root.s);
        root.preset = key;
        root.menu = false;
    }

    function tweak(change): void {
        root.custom = Object.assign({}, root.custom, change);
    }

    function setFreq(freq: string): void {
        const code = Recur.codes[new Date(root.s).getDay()];
        root.tweak({
            freq: freq,
            byday: freq === "WEEKLY" ? [code] : [],
            monthday: 0
        });
    }

    function toggleDay(code: string): void {
        const days = root.custom.byday.includes(code) ? root.custom.byday.filter(c => c !== code) : root.custom.byday.concat([code]);
        root.tweak({
            byday: days.length ? days : [code]
        });
    }

    function links(text: string): var {
        const found = [];
        const pattern = /\b(?:https?|file):\/\/[^\s<>"“”«»]+/gi;
        let m;
        while ((m = pattern.exec(text)) !== null) {
            let url = m[0];
            for (;;) {
                const last = url.slice(-1);
                const open = ({ ")": "(", "]": "[", "}": "{" })[last];
                if (open ? url.split(last).length > url.split(open).length : /[.,;:!?'’*…]/.test(last))
                    url = url.slice(0, -1);
                else
                    break;
            }
            if (!url.endsWith("//"))
                found.push({ url: url, start: m.index, end: m.index + url.length });
        }
        return found;
    }

    function linkRects(): var {
        const rects = [];
        for (const link of root.links(notes.text)) {
            let line = null;
            for (let i = link.start; i < link.end; i++) {
                const at = notes.positionToRectangle(i);
                if (!line || line.y !== at.y) {
                    line = { url: link.url, x: at.x, y: at.y, width: 0, height: at.height };
                    rects.push(line);
                }
                line.width = at.x + notesFont.advanceWidth(notes.text[i]) - line.x;
            }
        }
        return rects;
    }

    Flickable {
        anchors.fill: parent
        anchors.leftMargin: 1
        contentHeight: form.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: form

            x: 20
            y: 20
            width: parent.width - 40
            spacing: 14

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: root.fresh ? "New event" : (root.note ? "Deadline" : (root.editable ? "Edit event" : "Event"))
                    font.family: Style.family
                    font.pixelSize: Style.title
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                IconButton {
                    glyph: "x"
                    onActivated: Cal.editing = null
                }
            }

            Field {
                id: titleField
                Layout.fillWidth: true
                label: root.note && root.source.course ? `TITLE - ${root.source.course}` : "TITLE"
                value: root.title
                placeholder: "Add a title"
                size: Style.row
                readOnly: !root.editable
                onEdited: text => root.title = text
                onAccepted: root.save()
            }

            Column {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "CALENDAR"
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: root.fresh ? Cal.writable : Cal.calendars.filter(c => root.source && c.id === root.source.calendarId)

                        delegate: Rectangle {
                            id: pick

                            required property var modelData
                            readonly property bool on: pick.modelData.id === root.calendarId
                            readonly property color tint: Cal.palette[Math.max(0, Cal.calendars.findIndex(c => c.id === pick.modelData.id)) % Cal.palette.length]

                            width: pickLabel.implicitWidth + 30
                            height: 28
                            radius: Style.r(9)
                            color: pick.on ? Theme.alpha(pick.tint, 0.22) : (pickHover.hovered ? Theme.bgAlt : Style.well)

                            HoverHandler {
                                id: pickHover
                                cursorShape: root.fresh ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }

                            TapHandler {
                                enabled: root.fresh
                                onTapped: root.calendarId = pick.modelData.id
                            }

                            Rectangle {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8
                                height: 8
                                color: pick.tint
                            }

                            Text {
                                id: pickLabel
                                x: 24
                                anchors.verticalCenter: parent.verticalCenter
                                text: pick.modelData.name
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: pick.on ? Style.text : Style.dim
                            }
                        }
                    }
                }
            }

            Column {
                id: colours
                visible: !root.note
                Layout.fillWidth: true
                spacing: 4

                readonly property color fallback: Cal.palette[Math.max(0, Cal.calendars.findIndex(c => c.id === root.calendarId)) % Cal.palette.length]
                readonly property var choices: [{ id: "", name: "Calendar colour" }].concat(Cal.eventColours)
                property string hovered: ""
                readonly property var named: colours.choices.find(c => c.id === (colours.hovered || root.colorId)) ?? colours.choices[0]

                Text {
                    width: parent.width
                    text: `COLOUR - ${colours.named.name.toUpperCase()}`
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }

                Row {
                    spacing: Math.min(6, (colours.width - 24 * colours.choices.length) / (colours.choices.length - 1))

                    Repeater {
                        model: colours.choices

                        delegate: Rectangle {
                            id: swatch

                            required property var modelData
                            readonly property bool on: swatch.modelData.id === root.colorId
                            readonly property color tint: swatch.modelData.id ? Cal.eventPalette[swatch.modelData.id] : colours.fallback

                            width: 24
                            height: 24
                            radius: Style.r(9)
                            color: swatch.on ? Style.picked : swatchHover.hovered ? Style.hover : Style.clear

                            HoverHandler {
                                id: swatchHover
                                cursorShape: root.editable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onHoveredChanged: colours.hovered = swatchHover.hovered ? (swatch.modelData.id || "none") : (colours.hovered === (swatch.modelData.id || "none") ? "" : colours.hovered)
                            }

                            TapHandler {
                                enabled: root.editable
                                onTapped: root.colorId = swatch.modelData.id
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                color: swatch.modelData.id ? swatch.tint : "transparent"
                                border.width: swatch.modelData.id ? 0 : 2
                                border.color: swatch.tint
                            }
                        }
                    }
                }
            }

            TextButton {
                visible: !root.note
                text: "All day"
                glyph: root.allDay ? "square-check" : "square"
                tint: root.allDay ? Theme.accent : Style.dim
                onActivated: if (root.editable)
                    root.setAllDay(!root.allDay)
            }

            WhenPicker {
                Layout.fillWidth: true
                label: root.note ? "DUE" : "STARTS"
                value: root.s
                showTime: !root.allDay
                readOnly: !root.editable
                onDayPicked: day => root.pickDay(day, true)
                onTimePicked: mins => root.pickTime(mins, true)
                onStepped: (part, n) => root.moveStart(part === "date" ? Cal.addDays(root.s, n) : root.s + n * 900000)
            }

            WhenPicker {
                visible: !root.note
                Layout.fillWidth: true
                label: "ENDS"
                value: root.allDay ? root.shownEnd : root.t
                showTime: !root.allDay
                readOnly: !root.editable
                onDayPicked: day => root.pickDay(day, false)
                onTimePicked: mins => root.pickTime(mins, false)
                onStepped: (part, n) => root.t = part === "date" ? Math.max(root.allDay ? Cal.addDays(root.s, 1) : root.s, Cal.addDays(root.t, n)) : Math.max(root.s, root.t + n * 900000)
            }

            Column {
                visible: !root.note
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "REPEAT"
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }

                Rectangle {
                    width: parent.width
                    height: 32
                    radius: Style.r(9)
                    color: root.menu ? Style.picked : (repeatHover.hovered && root.editable ? Theme.bgAlt : Style.well)

                    HoverHandler {
                        id: repeatHover
                        cursorShape: root.editable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }

                    TapHandler {
                        enabled: root.editable
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.menu = !root.menu
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: chevron.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.repeatLabel
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        color: Style.text
                    }

                    Icon {
                        id: chevron
                        visible: root.editable
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.menu ? "chevron-up" : "chevron-down"
                        size: 18
                        color: Style.muted
                    }
                }

                Column {
                    visible: root.menu
                    width: parent.width

                    Repeater {
                        model: ["", "daily", "weekly", "monthly", "yearly", "weekdays", "custom"]

                        delegate: Rectangle {
                            id: option

                            required property string modelData

                            width: parent.width
                            height: 30
                            radius: Style.r(9)
                            color: optionHover.hovered ? Theme.bgAlt : Theme.alpha(Theme.bgAlt, 0.3)

                            HoverHandler {
                                id: optionHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.pick(option.modelData)
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: Recur.label(option.modelData, root.s)
                                font.family: Style.family
                                font.pixelSize: Style.body
                                color: root.preset === option.modelData ? Theme.accent : Style.dim
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: !root.note && root.preset === "custom" && !root.menu
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    spacing: 6

                    Text {
                        text: "Every"
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Style.dim
                    }

                    Field {
                        id: everyField
                        Layout.preferredWidth: 52
                        value: String(root.custom.interval)
                        readOnly: !root.editable
                        onCommitted: text => {
                            const n = parseInt(text);
                            if (n > 0)
                                root.tweak({
                                    interval: n
                                });
                            else
                                everyField.reset();
                        }
                        onStepped: n => root.tweak({
                                interval: Math.max(1, root.custom.interval + n)
                            })
                    }

                    Repeater {
                        model: [["DAILY", "day"], ["WEEKLY", "week"], ["MONTHLY", "month"], ["YEARLY", "year"]]

                        delegate: Choice {
                            required property var modelData
                            text: modelData[1] + (root.custom.interval > 1 ? "s" : "")
                            on: root.custom.freq === modelData[0]
                            enabled: root.editable
                            onActivated: root.setFreq(modelData[0])
                        }
                    }
                }

                Row {
                    visible: root.custom.freq === "WEEKLY"
                    spacing: 4

                    Repeater {
                        model: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

                        delegate: Choice {
                            required property string modelData
                            implicitWidth: 34
                            text: Recur.dayName(modelData).slice(0, 1)
                            on: root.custom.byday.includes(modelData)
                            enabled: root.editable
                            onActivated: root.toggleDay(modelData)
                        }
                    }
                }

                Flow {
                    visible: root.custom.freq === "MONTHLY"
                    Layout.fillWidth: true
                    spacing: 6

                    Choice {
                        text: `On day ${new Date(root.s).getDate()}`
                        on: root.custom.byday.length === 0
                        enabled: root.editable
                        onActivated: root.tweak({
                            byday: [],
                            monthday: 0
                        })
                    }

                    Choice {
                        readonly property string code: `${Math.ceil(new Date(root.s).getDate() / 7)}${Recur.codes[new Date(root.s).getDay()]}`
                        visible: Math.ceil(new Date(root.s).getDate() / 7) < 5
                        text: `On the ${Recur.ordinal(Math.ceil(new Date(root.s).getDate() / 7))} ${Recur.names[new Date(root.s).getDay()]}`
                        on: root.custom.byday.length === 1 && root.custom.byday[0] === code
                        enabled: root.editable
                        onActivated: root.tweak({
                            byday: [code],
                            monthday: 0
                        })
                    }

                    Choice {
                        readonly property string code: `-1${Recur.codes[new Date(root.s).getDay()]}`
                        visible: Recur.isLast(root.s)
                        text: `On the last ${Recur.names[new Date(root.s).getDay()]}`
                        on: root.custom.byday.length === 1 && root.custom.byday[0] === code
                        enabled: root.editable
                        onActivated: root.tweak({
                            byday: [code],
                            monthday: 0
                        })
                    }
                }

                Text {
                    text: "Ends"
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Style.dim
                }

                RowLayout {
                    spacing: 6

                    Choice {
                        text: "Never"
                        on: !root.custom.count && !root.custom.until
                        enabled: root.editable
                        onActivated: root.tweak({
                            count: 0,
                            until: ""
                        })
                    }

                    Choice {
                        text: "On"
                        on: !root.custom.count && !!root.custom.until
                        enabled: root.editable
                        onActivated: root.tweak({
                            count: 0,
                            until: Recur.untilStamp(Cal.addDays(root.s, 90), root.allDay)
                        })
                    }
                }

                WhenPicker {
                    visible: !root.custom.count && !!root.custom.until
                    Layout.fillWidth: true
                    value: root.custom.until ? Recur.untilMs(root.custom.until) : Date.now()
                    showTime: false
                    readOnly: !root.editable
                    onDayPicked: day => root.tweak({
                            until: Recur.untilStamp(day, root.allDay)
                        })
                    onStepped: (part, n) => root.tweak({
                            until: Recur.untilStamp(Cal.addDays(Cal.midnight(Recur.untilMs(root.custom.until)), n), root.allDay)
                        })
                }

                RowLayout {
                    spacing: 6

                    Choice {
                        text: "After"
                        on: root.custom.count > 0
                        enabled: root.editable
                        onActivated: root.tweak({
                            count: 13,
                            until: ""
                        })
                    }

                    Field {
                        id: countField
                        visible: root.custom.count > 0
                        Layout.preferredWidth: 60
                        value: String(root.custom.count)
                        readOnly: !root.editable
                        onCommitted: text => {
                            const n = parseInt(text);
                            if (n > 0)
                                root.tweak({
                                    count: n
                                });
                            else
                                countField.reset();
                        }
                        onStepped: n => root.tweak({
                                count: Math.max(1, root.custom.count + n)
                            })
                    }

                    Text {
                        visible: root.custom.count > 0
                        text: root.custom.count === 1 ? "occurrence" : "occurrences"
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Style.dim
                    }
                }
            }

            Field {
                id: placeField
                visible: !root.note
                Layout.fillWidth: true
                label: "LOCATION"
                value: root.location
                placeholder: "Add a place"
                readOnly: !root.editable
                onEdited: text => root.location = text
                onAccepted: root.save()
            }

            Column {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "NOTES"
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }

                Rectangle {
                    width: parent.width
                    height: 150
                    radius: Style.r(9)
                    color: notes.activeFocus ? Style.picked : Style.well

                    Flickable {
                        id: notesFlick
                        anchors.fill: parent
                        anchors.margins: 10
                        contentHeight: notes.contentHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        TextEdit {
                            id: notes
                            width: notesFlick.width
                            wrapMode: TextEdit.Wrap
                            readOnly: !root.editable || root.note
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: Style.text
                            selectionColor: Theme.accent
                            selectedTextColor: Style.onAccent
                            onCursorRectangleChanged: {
                                if (cursorRectangle.y < notesFlick.contentY)
                                    notesFlick.contentY = cursorRectangle.y;
                                else if (cursorRectangle.y + cursorRectangle.height > notesFlick.contentY + notesFlick.height)
                                    notesFlick.contentY = cursorRectangle.y + cursorRectangle.height - notesFlick.height;
                            }

                            property var linkAreas: []
                            function relink(): void {
                                notes.linkAreas = root.linkRects();
                            }
                            function linkAt(p: point): string {
                                return notes.linkAreas.find(r => p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height)?.url ?? "";
                            }
                            onTextChanged: Qt.callLater(notes.relink)
                            onWidthChanged: Qt.callLater(notes.relink)
                            onFontChanged: Qt.callLater(notes.relink)

                            FontMetrics {
                                id: notesFont
                                font: notes.font
                            }

                            Repeater {
                                model: notes.linkAreas

                                delegate: Rectangle {
                                    required property var modelData

                                    x: modelData.x
                                    y: modelData.y + modelData.height - 1
                                    width: modelData.width
                                    height: 1
                                    color: Theme.accent
                                }
                            }

                            HoverHandler {
                                cursorShape: notes.linkAt(point.position) ? Qt.PointingHandCursor : Qt.IBeamCursor
                            }

                            TapHandler {
                                acceptedModifiers: Qt.NoModifier
                                onSingleTapped: point => {
                                    const url = notes.linkAt(point.position);
                                    if (url)
                                        Quickshell.execDetached(["xdg-open", url]);
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: root.problem || !root.editable || root.note
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.problem || (!root.editable ? (root.source && root.source.pending ? "Saving..." : "This calendar is read-only.") : "Title and due date are saved into the note file. Edit the notes there.")
                font.family: Style.family
                font.pixelSize: Style.small
                color: root.problem ? Theme.error : Style.faint
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                TextButton {
                    visible: root.source && !!root.source.meetLink
                    text: "Join"
                    glyph: "video"
                    onActivated: Quickshell.execDetached(["xdg-open", root.source.meetLink])
                }

                TextButton {
                    visible: root.note
                    text: "Open note"
                    glyph: "file-text"
                    onActivated: Quickshell.execDetached(["emacs", root.source.file])
                }

                TextButton {
                    visible: root.source && !!root.source.link
                    text: "Google"
                    glyph: "external-link"
                    onActivated: Quickshell.execDetached(["xdg-open", root.source.link])
                }
            }

            RowLayout {
                visible: root.editable
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                TextButton {
                    visible: !root.fresh
                    text: root.note ? "Mark done" : "Delete"
                    glyph: root.note ? "circle-check" : "trash-2"
                    tint: root.note ? Theme.success : Theme.error
                    onActivated: {
                        if (root.series)
                            root.ask = "delete";
                        else
                            root.drop("one");
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                TextButton {
                    text: "Save"
                    glyph: "check"
                    filled: true
                    onActivated: root.save()
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: root.ask !== ""
        color: Theme.alpha(Theme.bg, 0.85)

        TapHandler {
            onTapped: root.ask = ""
        }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 48
            height: askColumn.implicitHeight + 32
            color: Theme.bgAlt
            border.color: Theme.edge
            border.width: 1

            TapHandler {}

            Column {
                id: askColumn

                x: 16
                y: 16
                width: parent.width - 32
                spacing: 8

                Text {
                    text: root.ask === "delete" ? "Delete recurring event" : "Edit recurring event"
                    font.family: Style.family
                    font.pixelSize: Style.row
                    font.weight: Font.DemiBold
                    color: Style.text
                    bottomPadding: 4
                }

                Repeater {
                    model: [["one", "This event"], ["following", "This and following events"], ["all", "All events"]]

                    delegate: TextButton {
                        required property var modelData
                        visible: !(modelData[0] === "one" && root.ask === "save" && root.ruleChanged)
                        width: parent.width
                        text: modelData[1]
                        tint: root.ask === "delete" ? Theme.error : Style.text
                        onActivated: {
                            const scope = modelData[0];
                            const mode = root.ask;
                            root.ask = "";
                            if (mode === "delete")
                                root.drop(scope);
                            else
                                root.commit(scope);
                        }
                    }
                }

                TextButton {
                    width: parent.width
                    text: "Cancel"
                    onActivated: root.ask = ""
                }
            }
        }
    }
}
