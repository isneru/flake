import QtQuick
import Vela.Core

Rectangle {
    id: card

    required property var win
    readonly property var prompt: win.prompt
    property real t: prompt ? 1 : 0
    property var held: null
    property real hue: 0
    property real sat: 0
    property real val: 1
    readonly property color picked: Qt.hsva(hue, sat, val, 1)
    readonly property bool isPath: held !== null && held.kind === "path"
    property var folders: []
    property int pick: -1

    onPromptChanged: {
        if (prompt) {
            held = prompt;
            first.text = prompt.value || "";
            second.text = "";
            fileName.text = "";
            if (prompt.kind === "color")
                readHex(first.text);
            if (prompt.kind === "path") {
                const cut = first.text.lastIndexOf("/");
                fileName.text = first.text.slice(cut + 1);
                first.text = first.text.slice(0, cut + 1);
                suggest();
            }
        }
    }

    function suggest() {
        folders = Sys.completeFolder(first.text.trim());
        pick = -1;
    }

    function step(d) {
        const n = folders.length;
        if (n)
            pick = (pick + 1 + d + n + 1) % (n + 1) - 1;
    }

    function complete(i) {
        if (!folders.length) {
            fileName.forceActiveFocus();
            return;
        }
        first.text = folders[i >= 0 ? i : 0] + "/";
        first.forceActiveFocus();
        suggest();
    }

    function folder() {
        const t = first.text.trim();
        if (pick >= 0)
            return folders[pick];
        if (/^[~\/.]/.test(t))
            return t;
        if (folders.length)
            return folders[0];
        return t ? "~/" + t : "~";
    }

    function readHex(text) {
        if (!/^#?[0-9a-f]{6}$/i.test(text))
            return;
        const c = Qt.color(text[0] === "#" ? text : "#" + text);
        if (c.hsvSaturation > 0 && c.hsvValue > 0)
            hue = c.hsvHue;
        sat = c.hsvSaturation;
        val = c.hsvValue;
    }

    function writeHex() {
        first.text = picked.toString();
    }

    visible: t > 0
    opacity: t
    transform: Translate {
        y: Math.round((1 - card.t) * -Motion.shift)
    }
    height: column.implicitHeight + 28
    radius: Theme.radius
    color: Theme.bgDim
    border.width: 1
    border.color: held && held.kind === "yesno" ? Theme.warning : Theme.border

    Behavior on t {
        NumberAnimation {
            duration: card.prompt ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    function focusInput() {
        first.forceActiveFocus();
        first.selectAll();
    }

    function submit() {
        const p = held;
        if (!p)
            return;
        if (p.kind === "login") {
            if (first.activeFocus) {
                second.forceActiveFocus();
                return;
            }
            win.finishPrompt({
                user: first.text,
                password: second.text
            }, true);
        } else if (p.kind === "color")
            win.finishPrompt(picked.toString(), true);
        else if (p.kind === "path")
            win.finishPrompt(folder().replace(/\/+$/, "") + "/" + fileName.text, true);
        else
            win.finishPrompt(first.text, true);
    }

    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: column

        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10

        Text {
            width: parent.width
            text: card.held ? card.held.title : ""
            color: Theme.fg
            font.family: Theme.sans
            font.pixelSize: Theme.size
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            visible: text !== ""
            width: parent.width
            text: card.held && card.held.text ? card.held.text : ""
            color: Theme.fgDim
            font.family: Theme.sans
            font.pixelSize: Theme.sizeSmall
            wrapMode: Text.Wrap
            maximumLineCount: 8
            elide: Text.ElideRight
        }

        Row {
            visible: card.held && card.held.kind === "color"
            width: parent.width
            height: 180
            spacing: 10

            Rectangle {
                width: parent.width - hueStrip.width - parent.spacing
                height: parent.height
                color: Qt.hsva(card.hue, 1, 1, 1)

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0
                            color: "#ffffffff"
                        }
                        GradientStop {
                            position: 1
                            color: "#00ffffff"
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: "#00000000"
                        }
                        GradientStop {
                            position: 1
                            color: "#ff000000"
                        }
                    }
                }

                Rectangle {
                    x: card.sat * parent.width - width / 2
                    y: (1 - card.val) * parent.height - height / 2
                    width: 14
                    height: 14
                    radius: 7
                    color: card.picked
                    border.width: 2
                    border.color: card.val > 0.5 && card.sat < 0.5 ? "#000000" : "#ffffff"
                }

                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    function pick(m) {
                        card.sat = Math.max(0, Math.min(1, m.x / width));
                        card.val = 1 - Math.max(0, Math.min(1, m.y / height));
                        card.writeHex();
                    }
                    onPressed: m => pick(m)
                    onPositionChanged: m => pick(m)
                }
            }

            Rectangle {
                id: hueStrip
                width: 24
                height: parent.height
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: "#ff0000"
                    }
                    GradientStop {
                        position: 1 / 6
                        color: "#ffff00"
                    }
                    GradientStop {
                        position: 2 / 6
                        color: "#00ff00"
                    }
                    GradientStop {
                        position: 3 / 6
                        color: "#00ffff"
                    }
                    GradientStop {
                        position: 4 / 6
                        color: "#0000ff"
                    }
                    GradientStop {
                        position: 5 / 6
                        color: "#ff00ff"
                    }
                    GradientStop {
                        position: 1
                        color: "#ff0000"
                    }
                }

                Rectangle {
                    x: -3
                    y: card.hue * parent.height - height / 2
                    width: parent.width + 6
                    height: 6
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.fg
                }

                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    function pick(m) {
                        card.hue = Math.max(0, Math.min(1, m.y / height));
                        card.writeHex();
                    }
                    onPressed: m => pick(m)
                    onPositionChanged: m => pick(m)
                }
            }
        }

        Rectangle {
            visible: card.held && card.held.kind !== "yesno"
            width: parent.width
            height: Theme.size + 16
            radius: Theme.radius - 4
            color: Theme.bg
            border.width: 1
            border.color: first.activeFocus ? Theme.accent : Theme.border

            Rectangle {
                id: swatch
                visible: card.held && card.held.kind === "color"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 6
                width: parent.height - 12
                height: width
                radius: Theme.radius - 6
                color: card.picked
                border.width: 1
                border.color: Theme.border
            }

            TextInput {
                id: first
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: swatch.visible ? swatch.width + 16 : card.isPath ? fileName.width + 21 : 10
                onTextEdited: {
                    if (card.held && card.held.kind === "color")
                        card.readHex(text);
                    else if (card.isPath)
                        card.suggest();
                }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.fg
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                font.family: Theme.mono
                font.pixelSize: Theme.sizeSmall
                echoMode: card.held && card.held.kind === "password" ? TextInput.Password : TextInput.Normal
                Keys.onReturnPressed: card.submit()
                Keys.onEnterPressed: card.submit()
                Keys.onEscapePressed: card.win.finishPrompt("", false)
                Keys.onTabPressed: {
                    if (card.isPath)
                        card.complete(card.pick);
                    else if (card.held && card.held.kind === "login")
                        second.forceActiveFocus();
                }
                Keys.onUpPressed: e => {
                    if (card.isPath)
                        card.step(-1);
                    else
                        e.accepted = false;
                }
                Keys.onDownPressed: e => {
                    if (card.isPath)
                        card.step(1);
                    else
                        e.accepted = false;
                }
            }

            Rectangle {
                visible: card.isPath
                x: fileName.x - 11
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: parent.height - 12
                color: Theme.border
            }

            TextInput {
                id: fileName
                visible: card.isPath
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(Theme.size * 3, Math.min(implicitWidth, parent.width * 0.45))
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.fg
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                font.family: Theme.mono
                font.pixelSize: Theme.sizeSmall
                Keys.onReturnPressed: card.submit()
                Keys.onEnterPressed: card.submit()
                Keys.onEscapePressed: card.win.finishPrompt("", false)
                Keys.onBacktabPressed: first.forceActiveFocus()
            }
        }

        Column {
            visible: card.isPath && card.folders.length > 0
            width: parent.width

            Repeater {
                model: card.isPath ? card.folders : []

                Rectangle {
                    id: folderRow

                    required property string modelData
                    required property int index
                    readonly property bool active: index === card.pick

                    width: parent.width
                    height: Theme.size + 12
                    radius: Theme.radius - 4
                    color: active ? Theme.bgAlt : folderMouse.containsMouse ? Theme.raw(Theme.bgAlt, 0.5) : "transparent"

                    Text {
                        id: folderName
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * 0.45)
                        text: folderRow.modelData.slice(folderRow.modelData.lastIndexOf("/") + 1) || folderRow.modelData
                        elide: Text.ElideRight
                        color: folderRow.active ? Theme.fg : Theme.fgDim
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeSmall
                    }

                    Text {
                        anchors.left: folderName.right
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: folderRow.modelData
                        elide: Text.ElideLeft
                        color: Theme.fgMuted
                        font.family: Theme.mono
                        font.pixelSize: Theme.sizeTiny
                    }

                    MouseArea {
                        id: folderMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: card.complete(folderRow.index)
                    }
                }
            }
        }

        Rectangle {
            visible: card.held && card.held.kind === "login"
            width: parent.width
            height: Theme.size + 16
            radius: Theme.radius - 4
            color: Theme.bg
            border.width: 1
            border.color: second.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: second
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.sizeSmall
                echoMode: TextInput.Password
                Keys.onReturnPressed: card.submit()
                Keys.onEnterPressed: card.submit()
                Keys.onEscapePressed: card.win.finishPrompt("", false)
                Keys.onBacktabPressed: first.forceActiveFocus()
            }
        }

        Flow {
            width: parent.width
            spacing: 8

            Repeater {
                model: !card.held ? [] : card.held.kind === "yesno" ? (card.held.alert ? [["return", "ok", "yes"]] : card.held.permission ? [["y", "yes", "yes"], ["n", "no", "no"], ["A", "always", "always"], ["N", "never", "never"]] : [["y", "yes", "yes"], ["n", "no", "no"]]) : card.isPath ? [["return", "save", ""], ["tab", "open folder", "tab"], ["escape", "cancel", null]] : [["return", "ok", ""], ["escape", "cancel", null]]

                Rectangle {
                    id: choice

                    required property var modelData

                    width: choiceText.implicitWidth + 20
                    height: choiceText.implicitHeight + 10
                    radius: Theme.radius - 4
                    color: choiceMouse.containsMouse ? Theme.bgAlt : Theme.raw(Theme.bgAlt, 0.5)

                    Text {
                        id: choiceText
                        anchors.centerIn: parent
                        textFormat: Text.StyledText
                        text: "<font color='" + Theme.accent + "'>" + choice.modelData[0] + "</font>  " + choice.modelData[1]
                        color: Theme.fgDim
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeTiny
                    }

                    MouseArea {
                        id: choiceMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            const v = choice.modelData[2];
                            if (v === null)
                                card.win.finishPrompt("", false);
                            else if (v === "tab")
                                card.complete(card.pick);
                            else if (card.held.kind === "yesno")
                                card.win.finishPrompt(v, true);
                            else
                                card.submit();
                        }
                    }
                }
            }
        }
    }
}
