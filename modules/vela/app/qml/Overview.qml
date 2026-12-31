import QtQuick
import Vela.Core

Item {
    id: view

    required property var win
    property bool shown: false
    property real t: shown ? 1 : 0
    property string filter: ""
    property string cursor: ""
    property var sections: []
    property var cards: ({})
    property string dragUid: ""
    property string dropKey: ""
    property bool dirty: false

    readonly property var order: [].concat(...sections.map(s => [].concat(...s.slots))).map(t => t.uid)
    readonly property real cardHeight: 172 + Theme.sizeSmall + 16

    function open() {
        filter = "";
        cursor = win.currentUid;
        if (win.currentPage)
            win.currentPage.capture();
        build();
        shown = true;
        Qt.callLater(reveal);
    }

    function build() {
        if (dragUid !== "") {
            dirty = true;
            return;
        }
        const words = filter.toLowerCase().split(/\s+/).filter(w => w);
        const map = {};
        const list = [];
        for (let i = 0; i < win.tabs.count; i++) {
            const r = win.tabs.get(i);
            if (!words.every(w => (r.title + " " + r.url).toLowerCase().indexOf(w) >= 0))
                continue;
            const key = r.pinned ? "pinned" : "group:" + r.group;
            if (!map[key]) {
                map[key] = {
                    key: key,
                    group: r.pinned ? null : r.group,
                    title: r.pinned ? "Pinned" : r.group === "" ? "Tabs" : r.group === "claude" ? "Claude" : r.group,
                    tone: r.group ? Theme.readable(Theme.groupColor(r.group)) : Theme.kind,
                    slots: []
                };
                list.push(map[key]);
            }
            const tab = {
                uid: r.uid,
                title: r.title,
                url: r.url,
                icon: r.icon,
                asleep: r.asleep
            };
            const sp = win.splitOf(r.uid);
            const slots = map[key].slots;
            const last = slots[slots.length - 1];
            if (sp && sp.right === r.uid && last && last.length === 1 && last[0].uid === sp.left)
                last.push(tab);
            else
                slots.push([tab]);
        }
        const rank = s => s.key === "pinned" ? 0 : s.key === "group:" ? 1 : 2;
        list.sort((a, b) => rank(a) - rank(b));
        sections = list;
        if (order.indexOf(cursor) < 0)
            cursor = order[0] ?? "";
    }

    function pick(uid) {
        if (!uid)
            return;
        win.select(uid);
        win.setMode("normal");
    }

    function close(uid) {
        const at = order.indexOf(uid);
        if (cursor === uid)
            cursor = order[at + 1] ?? order[at - 1] ?? "";
        win.closeTab(uid, {});
    }

    function step(n) {
        if (!order.length)
            return;
        const at = order.indexOf(cursor);
        cursor = order[(at + n + order.length) % order.length];
        reveal();
    }

    function jump(dx, dy) {
        const from = cards[cursor];
        if (!from)
            return;
        const a = from.mapToItem(view, from.width / 2, from.height / 2);
        let best = "";
        let score = Infinity;
        for (const uid of order) {
            const c = cards[uid];
            if (!c || uid === cursor)
                continue;
            const b = c.mapToItem(view, c.width / 2, c.height / 2);
            const along = (b.x - a.x) * dx + (b.y - a.y) * dy;
            const off = Math.abs((b.x - a.x) * dy) + Math.abs((b.y - a.y) * dx);
            if (along < 20)
                continue;
            const s = along + off * 2;
            if (s < score) {
                score = s;
                best = uid;
            }
        }
        if (best) {
            cursor = best;
            reveal();
        }
    }

    function reveal() {
        const c = cards[cursor];
        if (!c)
            return;
        const p = c.mapToItem(body, 0, 0);
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, Math.max(p.y + c.height + 16 - flick.height, Math.min(flick.contentY, p.y - 48))));
    }

    function press(key) {
        switch (key) {
        case "<Escape>":
            if (dragUid !== "")
                dragCancel();
            else if (filter !== "")
                filter = "";
            else
                win.setMode("normal");
            return;
        case "<Return>":
            pick(cursor);
            return;
        case "<Tab>":
            step(1);
            return;
        case "<Shift-Tab>":
            step(-1);
            return;
        case "<Left>":
            jump(-1, 0);
            return;
        case "<Right>":
            jump(1, 0);
            return;
        case "<Up>":
            jump(0, -1);
            return;
        case "<Down>":
            jump(0, 1);
            return;
        case "<Delete>":
        case "<Ctrl-w>":
            if (cursor)
                close(cursor);
            return;
        case "<Backspace>":
            filter = filter.slice(0, -1);
            return;
        case "<Ctrl-u>":
            filter = "";
            return;
        }
        if (key.length === 1)
            filter += key;
    }

    function dragStart(card, at) {
        dragUid = card.tab.uid;
        ghost.source = card;
        ghost.width = card.width;
        ghost.height = card.height;
        dragMove(at);
    }

    function dragMove(at) {
        ghost.x = at.x - ghost.width * ghost.scale / 2;
        ghost.y = at.y - ghost.height * ghost.scale / 2;
        dropKey = "";
        for (let i = 0; i < groups.count; i++) {
            const s = groups.itemAt(i);
            if (s && s.contains(s.mapFromItem(view, at.x, at.y)))
                dropKey = s.modelData.key;
        }
        if (fresh.contains(fresh.mapFromItem(view, at.x, at.y)))
            dropKey = "new";
    }

    function dragCancel() {
        dragUid = "";
        dropKey = "";
        if (dirty) {
            dirty = false;
            build();
        }
    }

    function dragEnd() {
        const uid = dragUid;
        const key = dropKey;
        dragCancel();
        if (key === "" || win.indexOf(uid) < 0)
            return;
        const pinned = win.tabValue(uid, "pinned");
        if (key === "pinned") {
            if (!pinned)
                win.togglePin(uid);
            return;
        }
        const into = name => {
            if (win.tabValue(uid, "pinned"))
                win.togglePin(uid);
            if (win.tabValue(uid, "group") !== name)
                win.setGroup(uid, name);
        };
        if (key !== "new") {
            into(key.slice(6));
            return;
        }
        win.ask({
            kind: "text",
            title: "New group",
            text: "",
            accept: v => {
                if (v.trim())
                    into(v.trim());
            }
        });
    }

    onFilterChanged: build()

    Connections {
        target: view.win.tabs
        enabled: view.shown
        function onCountChanged() {
            Qt.callLater(view.build);
        }
        function onDataChanged() {
            Qt.callLater(view.build);
        }
        function onRowsMoved() {
            Qt.callLater(view.build);
        }
    }

    visible: t > 0

    Behavior on t {
        NumberAnimation {
            duration: Motion.morph
            easing.type: Motion.curve
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: view.win.fullscreen ? 0 : Theme.radius
        color: Theme.bg
        opacity: view.t
    }

    MouseArea {
        anchors.fill: parent
        enabled: view.shown
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onClicked: view.win.setMode("normal")
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: head

        x: 24
        y: 14
        width: parent.width - 48
        height: Theme.size + 20
        opacity: view.t

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - total.width - 24)
            elide: Text.ElideLeft
            text: view.filter || "Type to find a tab"
            color: view.filter ? Theme.fg : Theme.fgMuted
            font.family: Theme.sans
            font.pixelSize: Theme.size
        }

        Text {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: view.filter ? view.order.length + " of " + view.win.tabs.count : String(view.win.tabs.count)
            color: Theme.number
            font.family: Theme.mono
            font.pixelSize: Theme.sizeSmall
        }
    }

    Flickable {
        id: flick

        anchors.fill: parent
        anchors.topMargin: head.y + head.height + 6
        contentWidth: width
        contentHeight: body.height + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: view.dragUid === ""
        opacity: view.t

        Column {
            id: body

            x: 24
            spacing: 22

            Repeater {
                id: groups
                model: view.sections

                Section {
                    required property var modelData
                    board: view
                    section: modelData
                }
            }

            Section {
                id: fresh
                visible: view.dragUid !== ""
                board: view
                section: ({
                        key: "new",
                        title: "New group",
                        tone: Theme.fgDim,
                        slots: []
                    })
            }
        }
    }

    component Section: Item {
        id: part

        required property var board
        required property var section
        readonly property int across: Math.max(1, Math.floor((part.board.width - 48 + 14) / 294))
        readonly property real slotWidth: Math.floor((part.board.width - 48 - (across - 1) * 14) / across)

        width: part.board.width - 48
        height: Math.max(inside.height, 76)

        Rectangle {
            anchors.fill: parent
            anchors.margins: -10
            radius: Theme.radius
            color: part.board.dropKey === part.section.key ? Theme.raw(Theme.accent, 0.14) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Motion.glide
                }
            }
        }

        Column {
            id: inside

            width: parent.width
            spacing: 10

            Row {
                spacing: 10

                Text {
                    width: Math.min(implicitWidth, 220)
                    elide: Text.ElideRight
                    text: part.section.title
                    color: part.section.tone
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeSmall
                    font.weight: Font.Medium
                }

                Text {
                    visible: part.section.slots.length > 0
                    text: part.section.slots.reduce((n, s) => n + s.length, 0)
                    color: Theme.fgMuted
                    font.family: Theme.mono
                    font.pixelSize: Theme.sizeSmall
                }
            }

            Flow {
                width: parent.width
                spacing: 14

                Repeater {
                    model: part.section.slots

                    Row {
                        id: slot

                        required property var modelData

                        spacing: 2

                        Repeater {
                            model: slot.modelData

                            TabCard {
                                required property var modelData
                                required property int index

                                tab: modelData
                                board: part.board
                                width: slot.modelData.length > 1 ? (part.slotWidth - 2) / 2 : part.slotWidth
                                height: part.board.cardHeight
                                joinRight: slot.modelData.length > 1 && index === 0
                                joinLeft: index === 1
                            }
                        }
                    }
                }
            }
        }
    }

    ShaderEffectSource {
        id: ghost

        property alias source: ghost.sourceItem

        visible: view.dragUid !== ""
        scale: 0.7
        transformOrigin: Item.TopLeft
        live: false
        opacity: 0.92
    }

    ShaderEffectSource {
        id: hero

        readonly property var page: view.win.currentPage
        readonly property rect full: page ? Qt.rect(page.x, 0, page.width, page.height) : Qt.rect(0, 0, 0, 0)
        property rect spot: full

        function aim() {
            const card = view.cards[view.win.currentUid];
            if (!card) {
                spot = full;
                return;
            }
            const p = card.mapToItem(view, 0, 0);
            spot = Qt.rect(p.x, p.y, card.width, card.width * full.height / Math.max(1, full.width));
        }

        visible: view.t > 0 && view.t < 1
        sourceItem: visible ? page : null
        x: spot.x + (full.x - spot.x) * (1 - view.t)
        y: spot.y + (full.y - spot.y) * (1 - view.t)
        width: spot.width + (full.width - spot.width) * (1 - view.t)
        height: spot.height + (full.height - spot.height) * (1 - view.t)
    }

    onShownChanged: {
        if (shown)
            Qt.callLater(hero.aim);
        else
            hero.aim();
    }
}
