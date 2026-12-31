import QtQuick
import Vela.Core

Item {
    id: strip

    required property var win

    readonly property int chipHeight: Theme.sizeSmall + 16
    readonly property int pinnedWidth: chipHeight + 6
    readonly property int maxWidth: 240
    readonly property int minWidth: 84
    readonly property int addWidth: chipHeight

    property int pinned: 0
    property int normal: 0
    property real headers: 0

    implicitHeight: chipHeight + Theme.inset * 2

    function recount() {
        let p = 0;
        let n = 0;
        let h = 0;
        const groups = win.groups;
        let last = "";
        for (let i = 0; i < win.tabs.count; i++) {
            const t = win.tabs.get(i);
            if (t.pinned)
                p++;
            else if (!(t.group && groups[t.group] && groups[t.group].collapsed))
                n++;
            if (t.group && t.group !== last)
                h += headerWidth(t.group, groups[t.group] && groups[t.group].collapsed) + 6;
            last = t.group;
        }
        pinned = p;
        normal = n;
        headers = h;
    }

    function dropSpot(x) {
        let end = list.x;
        for (let i = 0; i < win.tabs.count; i++) {
            const item = list.itemAtIndex(i);
            if (!item || item.chipWidth <= 0)
                continue;
            const left = list.x + item.x - list.contentX;
            if (x < left + item.headWidth + item.chipWidth / 2)
                return {
                    index: i,
                    x: left - 3
                };
            end = left + item.width - 3;
        }
        return {
            index: win.tabs.count,
            x: end
        };
    }

    function prepareDrag(cell) {
        ghost.title = cell.title;
        ghost.icon = cell.icon;
        ghost.width = Math.min(maxWidth, Math.max(minWidth * 1.6, cell.chipWidth));
        ghost.grabToImage(result => {
            ghost.grab = result;
            ghost.Drag.imageSource = result.url;
        });
    }

    function startDrag(uid, grabX) {
        if (win.browser.dragUid !== "")
            return;
        win.browser.dragUid = uid;
        if (win.previousUid !== uid && win.pages[win.previousUid])
            win.select(win.previousUid);
        ghost.Drag.hotSpot = Qt.point(Math.min(grabX, ghost.width - 8), ghost.height / 2);
        ghost.Drag.active = true;
    }

    function groupLabel(name) {
        return name === "claude" ? "Claude" : name;
    }

    function headerWidth(name, collapsed) {
        metrics.text = collapsed ? groupLabel(name) + "  " + groupSize(name) : groupLabel(name);
        return Math.ceil(metrics.width) + 20;
    }

    function groupSize(name) {
        let n = 0;
        for (let i = 0; i < win.tabs.count; i++)
            if (win.tabs.get(i).group === name)
                n++;
        return n;
    }

    readonly property real tabWidth: {
        const avail = list.width - pinned * (pinnedWidth + 4) - headers - addWidth - 8;
        return Math.max(minWidth, Math.min(maxWidth, normal > 0 ? avail / normal - 4 : maxWidth));
    }

    TextMetrics {
        id: metrics
        font.family: Theme.sans
        font.pixelSize: Theme.sizeTiny
    }

    Connections {
        target: strip.win.tabs
        function onCountChanged() {
            strip.recount();
        }
        function onDataChanged() {
            strip.recount();
        }
        function onRowsMoved() {
            strip.recount();
        }
    }

    Connections {
        target: strip.win
        function onGroupsChanged() {
            strip.recount();
        }
        function onCurrentIndexChanged() {
            if (strip.win.currentIndex >= 0)
                list.positionViewAtIndex(strip.win.currentIndex, ListView.Contain);
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onDoubleClicked: strip.win.commands.run("open -t", 0)
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton)
                strip.win.commands.run("open -t -- {primary}", 0);
        }
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.leftMargin: Theme.inset
        anchors.rightMargin: Theme.inset + (privateTag.visible ? privateTag.width + 8 : 0)
        anchors.topMargin: Theme.inset
        anchors.bottomMargin: Theme.inset
        orientation: ListView.Horizontal
        spacing: 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: strip.win.tabs
        interactive: contentWidth > width
        footer: Item {
            width: strip.addWidth + 4
            height: list.height

            Rectangle {
                x: 4
                width: strip.addWidth
                height: parent.height
                radius: Theme.radius - 2
                color: addMouse.containsMouse ? Theme.alpha(Theme.bgAlt, 0.6) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: addMouse.containsMouse ? Theme.fg : Theme.fgMuted
                    font.family: Theme.sans
                    font.pixelSize: Theme.size
                }

                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: strip.win.commands.run("open -t", 0)
                }
            }
        }

        add: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: Motion.enter
                easing.type: Motion.curve
            }
        }
        remove: Transition {
            NumberAnimation {
                property: "opacity"
                to: 0
                duration: Motion.exit
                easing.type: Motion.curve
            }
        }
        displaced: Transition {
            NumberAnimation {
                property: "x"
                duration: Motion.glide
                easing.type: Motion.curve
            }
        }
        move: Transition {
            NumberAnimation {
                property: "x"
                duration: Motion.glide
                easing.type: Motion.curve
            }
        }

        delegate: Item {
            id: cell

            required property int index
            required property string uid
            required property string title
            required property string url
            required property string icon
            required property bool loading
            required property bool pinned
            required property string group
            required property bool audible
            required property bool muted
            required property bool asleep

            readonly property bool current: uid === strip.win.currentUid
            readonly property string soundIcon: muted ? "\ue1ac" : audible ? "\ue1ab" : ""
            readonly property var groupState: group ? strip.win.groups[group] : null
            readonly property bool collapsed: groupState ? groupState.collapsed : false
            readonly property bool leads: group !== "" && (index === 0 || strip.win.tabs.get(index - 1).group !== group)
            readonly property bool claude: group === "claude"
            readonly property bool trails: claude && (collapsed ? leads : index === strip.win.tabs.count - 1 || strip.win.tabs.get(index + 1).group !== group)
            readonly property bool busy: claude && (strip.win.claudeBusy[uid] ?? 0) > 0
            readonly property bool groupCurrent: claude && strip.win.currentIndex >= 0 && strip.win.tabs.get(strip.win.currentIndex).group === "claude"
            readonly property color groupColor: group ? Theme.groupColor(group) : "transparent"
            readonly property real headWidth: leads ? strip.headerWidth(group, collapsed) + 6 : 0
            readonly property real chipWidth: pinned ? strip.pinnedWidth : collapsed ? 0 : strip.tabWidth
            readonly property var pairState: strip.win.splitOf(uid) ?? undefined
            readonly property bool splitLeads: pairState !== undefined && pairState.left === uid
            readonly property bool splitTrails: pairState !== undefined && pairState.right === uid
            readonly property bool pairCurrent: pairState !== undefined && (pairState.left === strip.win.currentUid || pairState.right === strip.win.currentUid)
            readonly property color baseColor: Theme.dark ? Qt.tint(Theme.bgAlt, Theme.raw(Theme.accent, 0.12)) : Theme.bg
            readonly property color activeColor: Theme.alpha(baseColor, Theme.flat)

            width: headWidth + chipWidth + (chipWidth > 0 ? 4 : 0)
            height: list.height
            z: chipMouse.drag.active ? 10 : 0

            Behavior on width {
                NumberAnimation {
                    duration: Motion.morph
                    easing.type: Motion.curve
                }
            }

            Rectangle {
                id: head

                visible: cell.leads
                width: cell.headWidth - (cell.claude ? 2 : 6)
                height: parent.height
                radius: Theme.radius - 2
                topRightRadius: cell.claude && !cell.collapsed ? 2 : radius
                bottomRightRadius: topRightRadius
                color: {
                    if (cell.claude)
                        return Theme.raw(cell.baseColor, (cell.groupCurrent ? 0.4 : 0.22) + (headMouse.containsMouse ? 0.15 : 0));
                    return Theme.raw(cell.groupColor, headMouse.containsMouse ? 0.28 : 0.18);
                }

                Text {
                    anchors.centerIn: parent
                    text: cell.collapsed ? strip.groupLabel(cell.group) + "  " + strip.groupSize(cell.group) : strip.groupLabel(cell.group)
                    color: cell.groupColor
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeTiny
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: headMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton)
                            strip.win.closeGroup(cell.group);
                        else
                            strip.win.toggleGroup(cell.group);
                    }
                }
            }

            Rectangle {
                id: chip

                x: cell.headWidth
                width: cell.chipWidth + (cell.chipWidth > 0 && (cell.splitLeads || (cell.claude && !cell.trails)) ? 2 : 0)
                height: parent.height
                visible: width > 1
                clip: true
                radius: Theme.radius - 2
                topRightRadius: cell.splitLeads || (cell.claude && !cell.trails) ? 2 : radius
                bottomRightRadius: topRightRadius
                topLeftRadius: cell.splitTrails || cell.claude ? 2 : radius
                bottomLeftRadius: topLeftRadius
                color: {
                    if (cell.current)
                        return cell.activeColor;
                    if (cell.claude)
                        return Theme.raw(cell.baseColor, (cell.groupCurrent ? 0.4 : 0.22) + (chipHover.hovered ? 0.15 : 0));
                    if (cell.pairState !== undefined)
                        return Theme.raw(cell.baseColor, (cell.pairCurrent ? 0.4 : 0.22) + (chipHover.hovered ? 0.15 : 0));
                    return Theme.raw(cell.baseColor, chipHover.hovered ? 0.4 : 0);
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.glide
                    }
                }

                HoverHandler {
                    id: chipHover
                }

                Item {
                    visible: cell.group !== "" && !cell.claude
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2
                    clip: true
                    opacity: cell.current ? 1 : 0.6

                    Rectangle {
                        y: parent.height - chip.height
                        width: chip.width
                        height: chip.height
                        topLeftRadius: chip.topLeftRadius
                        topRightRadius: chip.topRightRadius
                        bottomLeftRadius: chip.bottomLeftRadius
                        bottomRightRadius: chip.bottomRightRadius
                        color: cell.groupColor
                    }
                }

                Item {
                    id: sweep

                    visible: opacity > 0
                    opacity: cell.busy ? 1 : 0
                    anchors.bottom: parent.bottom
                    width: Math.round(chip.width * 0.35)
                    height: 2
                    clip: true

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Motion.glide
                            easing.type: Motion.curve
                        }
                    }

                    NumberAnimation on x {
                        running: cell.busy
                        alwaysRunToEnd: true
                        loops: Animation.Infinite
                        from: -sweep.width
                        to: chip.width
                        duration: 900
                        easing.type: Easing.InOutSine
                    }

                    Rectangle {
                        x: -sweep.x
                        y: sweep.height - chip.height
                        width: chip.width
                        height: chip.height
                        topLeftRadius: chip.topLeftRadius
                        topRightRadius: chip.topRightRadius
                        bottomLeftRadius: chip.bottomLeftRadius
                        bottomRightRadius: chip.bottomRightRadius
                        color: cell.groupColor
                    }
                }

                Item {
                    id: badge

                    x: cell.pinned ? (chip.width - width) / 2 : 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    opacity: cell.asleep ? 0.45 : 1

                    Image {
                        id: favicon
                        anchors.fill: parent
                        source: cell.icon
                        sourceSize: Qt.size(32, 32)
                        visible: !cell.loading && status === Image.Ready
                        smooth: true
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !cell.loading && favicon.status !== Image.Ready
                        text: (cell.url.replace(/^[a-z]+:\/\/(www\.)?/i, "")[0] || "·").toUpperCase()
                        color: cell.current ? Theme.accent : Theme.fgMuted
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeTiny
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        visible: cell.loading
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.accent

                        SequentialAnimation on opacity {
                            running: cell.loading
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: 1
                                to: 0.25
                                duration: 500
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                from: 0.25
                                to: 1
                                duration: 500
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }

                Text {
                    id: label

                    visible: !cell.pinned
                    anchors.left: badge.right
                    anchors.leftMargin: 8
                    anchors.right: flags.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: cell.title
                    elide: Text.ElideRight
                    color: cell.current ? Theme.accent : chipHover.hovered ? Theme.fg : cell.pairCurrent ? Theme.fgDim : Theme.fgMuted
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeSmall
                }

                Text {
                    id: flags

                    visible: !cell.pinned
                    anchors.right: parent.right
                    anchors.rightMargin: text && chip.width > 110 || close.visible ? 30 : 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: text ? implicitWidth : 0
                    text: cell.soundIcon
                    color: soundMouse.containsMouse ? Theme.fg : cell.muted ? Theme.fgMuted : Theme.accent
                    font.family: Theme.icons
                    font.pixelSize: 14
                }

                Rectangle {
                    visible: cell.pinned && cell.soundIcon !== ""
                    x: badge.x + 9
                    y: badge.y - 5
                    width: 14
                    height: 14
                    radius: 7
                    color: cell.baseColor

                    Text {
                        anchors.centerIn: parent
                        text: cell.soundIcon
                        color: cell.muted ? Theme.fgMuted : Theme.accent
                        font.family: Theme.icons
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    id: close

                    visible: !cell.pinned && (chipHover.hovered || cell.current) && chip.width > 110
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: 4
                    color: closeMouse.containsMouse ? Theme.alpha(Theme.bgAlt, 0.9) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: closeMouse.containsMouse ? Theme.error : Theme.fgMuted
                        font.family: Theme.sans
                        font.pixelSize: Theme.size
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: strip.win.closeTab(cell.uid, {})
                    }
                }

                MouseArea {
                    id: chipMouse

                    property real pressX: 0

                    anchors.fill: parent
                    anchors.rightMargin: close.visible ? 28 : 0
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    drag.target: null
                    onPressed: mouse => {
                        pressX = mouse.x;
                        if (mouse.button === Qt.LeftButton && (mouse.modifiers & Qt.ControlModifier))
                            strip.win.splitWith(cell.uid);
                        else if (mouse.button === Qt.LeftButton) {
                            strip.win.select(cell.uid);
                            strip.prepareDrag(cell);
                        }
                    }
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton)
                            strip.win.closeTab(cell.uid, {});
                    }
                    onPositionChanged: mouse => {
                        if (!pressed || !(mouse.buttons & Qt.LeftButton))
                            return;
                        const y = mapToItem(strip, mouse.x, mouse.y).y;
                        if (y < -12 || y > strip.height + 12) {
                            strip.startDrag(cell.uid, pressX);
                            return;
                        }
                        const dx = mouse.x - pressX;
                        if (Math.abs(dx) < (chip.width + 4) * 0.6)
                            return;
                        strip.win.shiftTab(cell.uid, dx > 0 ? 1 : -1);
                    }
                }

                MouseArea {
                    id: soundMouse
                    anchors.centerIn: flags
                    width: 20
                    height: 20
                    visible: flags.visible && flags.text !== ""
                    hoverEnabled: true
                    onClicked: strip.win.toggleMute(cell.uid)
                }
            }
        }
    }

    Rectangle {
        readonly property var hint: strip.win.dropTarget && strip.win.dropTarget.kind === "strip" ? strip.win.dropTarget : null

        visible: hint !== null
        x: hint ? hint.x : 0
        y: Theme.inset
        width: 2
        height: strip.chipHeight
        color: Theme.accent
    }

    Rectangle {
        id: ghost

        property string title: ""
        property string icon: ""
        property var grab: null

        x: -width - 100
        height: strip.chipHeight
        radius: Theme.radius - 2
        color: Theme.dark ? Qt.tint(Theme.bgAlt, Theme.raw(Theme.accent, 0.12)) : Theme.bg
        border.width: 1
        border.color: Theme.edge
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.MoveAction
        Drag.mimeData: ({
                "application/x-vela-tab": strip.win.browser.dragUid
            })
        Drag.onDragFinished: strip.win.browser.finishTabDrag()

        Image {
            id: ghostIcon
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: ghost.icon
            sourceSize: Qt.size(32, 32)
            visible: status === Image.Ready
        }

        Text {
            anchors.left: ghostIcon.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: ghost.title
            elide: Text.ElideRight
            color: Theme.accent
            font.family: Theme.sans
            font.pixelSize: Theme.sizeSmall
        }
    }

    Rectangle {
        id: privateTag

        visible: strip.win.isPrivate
        anchors.right: parent.right
        anchors.rightMargin: Theme.inset
        anchors.verticalCenter: parent.verticalCenter
        width: privateText.implicitWidth + 20
        height: strip.chipHeight
        radius: Theme.radius - 2
        color: Theme.raw(Theme.info, 0.18)

        Text {
            id: privateText
            anchors.centerIn: parent
            text: "Private"
            color: Theme.kind
            font.family: Theme.sans
            font.pixelSize: Theme.sizeTiny
            font.weight: Font.Medium
        }
    }

    Component.onCompleted: recount()
}
