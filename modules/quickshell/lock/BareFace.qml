import QtQuick

Rectangle {
    id: root

    signal submitted(string password)
    signal powerRequested(string action)
    signal mediaRequested(string action)
    signal typed

    property string user: ""
    property string wallpaper: ""
    property int battery: -1
    property bool charging: false
    property string networkLabel: ""
    property bool busy: false
    property bool capsLock: false
    property string status: ""
    property string hint: ""
    property string since: ""
    property string batteryTime: ""
    property string eventLabel: "next"
    property string event: ""
    property string track: ""
    property string artist: ""
    property string artUrl: ""
    property bool playing: false
    property string weather: ""

    property string tag: "locked"
    property string verb: "unlock"
    property bool showPower: false
    property bool canSuspend: false
    property bool canReboot: false
    property bool canPowerOff: false

    property color bg: "#11121a"
    property color bgDim: "#0d0e14"
    property color borderColor: "#2a2b3a"
    property color fg: "#c8ccd8"
    property color fgMuted: "#5a5f70"
    property color accent: "#7fa8f5"
    property color red: "#ee7268"
    property color green: "#4ec79b"
    property color yellow: "#e0a45e"
    property string mono: "monospace"
    property int size: 18
    property int small: 16
    property bool solid: false
    property real drift: 0
    property bool backdrop: true
    property alias decor: decorSlot.data

    function focusField(): void {
        field.forceActiveFocus();
    }

    function clearField(): void {
        field.text = "";
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, root.solid ? 1 : a);
    }

    property date now: new Date()
    property int dots: 1

    onBusyChanged: root.dots = 1
    onStatusChanged: if (root.status) shake.restart()

    Timer {
        interval: 300
        running: root.busy
        repeat: true
        onTriggered: root.dots = root.dots % 3 + 1
    }

    TextMetrics {
        id: cell
        font.family: root.mono
        font.pixelSize: root.small
        text: " "
    }

    readonly property color batteryFg: {
        if (root.battery < 0)
            return root.fgMuted;
        if (root.charging)
            return root.green;
        if (root.battery <= 15)
            return root.red;
        if (root.battery <= 30)
            return root.yellow;
        return root.fg;
    }

    color: root.backdrop ? root.bg : "transparent"

    Image {
        anchors.fill: parent
        visible: root.backdrop
        source: root.wallpaper ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.6)
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    readonly property int margin: 72

    Item {
        anchors.fill: parent
        transform: Translate {
            y: root.drift
        }

        Item {
            id: decorSlot
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 168 + root.size + 12
            height: 200
        }

        Row {
            x: root.margin
            y: 92
            spacing: cell.advanceWidth

            Text {
                text: root.tag
                color: root.accent
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Text {
                visible: root.since !== ""
                text: "since " + root.since
                color: root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }
        }

        Row {
            x: root.margin
            y: 116
            spacing: 16

            Text {
                visible: !root.showPower
                text: root.battery < 0 ? "no batt" : `${root.charging ? "+" : ""}${root.battery}%` + (root.batteryTime ? `, ${root.batteryTime}` : "")
                color: root.batteryFg
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Text {
                visible: !root.showPower
                text: root.networkLabel || "offline"
                color: root.networkLabel ? root.fg : root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }

            Repeater {
                model: root.showPower ? [
                    { key: "suspend", on: root.canSuspend },
                    { key: "reboot", on: root.canReboot },
                    { key: "poweroff", on: root.canPowerOff }
                ].filter(a => a.on) : []

                Text {
                    required property var modelData
                    text: `[${modelData.key}]`
                    color: power.containsMouse ? root.accent : root.fg
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering

                    MouseArea {
                        id: power
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.powerRequested(parent.modelData.key)
                    }
                }
            }
        }

        Text {
            x: root.margin
            y: 210
            text: Qt.formatDateTime(root.now, "HH:mm")
            color: root.fg
            font.family: root.mono
            font.pixelSize: root.size * 8
            renderType: Text.NativeRendering
        }

        Text {
            x: root.margin
            y: 420
            text: Qt.formatDateTime(root.now, "dddd d MMMM yyyy")
            color: root.fgMuted
            font.family: root.mono
            font.pixelSize: root.small
            renderType: Text.NativeRendering
        }

        Column {
            x: root.margin
            y: 468
            width: parent.width - 2 * root.margin
            spacing: 6

            Row {
                visible: root.event !== ""

                Text {
                    text: root.eventLabel.padEnd(8)
                    color: root.fgMuted
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }

                Text {
                    width: Math.min(implicitWidth, parent.parent.width - x)
                    text: root.event
                    color: root.fg
                    elide: Text.ElideRight
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }
            }

            Row {
                visible: root.weather !== ""

                Text {
                    text: "weather".padEnd(8)
                    color: root.fgMuted
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }

                Text {
                    text: root.weather
                    color: root.fg
                    font.family: root.mono
                    font.pixelSize: root.small
                    renderType: Text.NativeRendering
                }
            }

            Item {
                visible: root.track !== ""
                width: parent.width
                height: media.height + 18

                Row {
                    id: media
                    y: 18
                    spacing: 16

                    Rectangle {
                        visible: art.status === Image.Ready
                        width: 120
                        height: 120
                        color: "transparent"
                        border.width: 1
                        border.color: root.borderColor

                        Image {
                            id: art
                            anchors.fill: parent
                            anchors.margins: 1
                            source: root.artUrl
                            sourceSize: Qt.size(240, 240)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(560, media.parent.width - x)
                        spacing: 6

                        Text {
                            width: parent.width
                            text: root.track
                            color: root.fg
                            elide: Text.ElideRight
                            font.family: root.mono
                            font.pixelSize: root.size
                            renderType: Text.NativeRendering
                        }

                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: root.artist
                            color: root.fgMuted
                            elide: Text.ElideRight
                            font.family: root.mono
                            font.pixelSize: root.small
                            renderType: Text.NativeRendering
                        }

                        Row {
                            topPadding: 4
                            spacing: 2 * cell.advanceWidth

                            Repeater {
                                model: [
                                    { key: "previous", glyph: "󰒮" },
                                    { key: "toggle", glyph: root.playing ? "󰏤" : "󰐊" },
                                    { key: "next", glyph: "󰒭" }
                                ]

                                Text {
                                    required property var modelData
                                    text: modelData.glyph
                                    color: control.containsMouse ? root.accent : root.fg
                                    font.family: root.mono
                                    font.pixelSize: root.size
                                    renderType: Text.NativeRendering

                                    MouseArea {
                                        id: control
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.mediaRequested(parent.modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 168
            text: root.user + ":"
            color: root.fgMuted
            font.family: root.mono
            font.pixelSize: root.size
            renderType: Text.NativeRendering
        }

        TextMetrics {
            id: star
            font.family: root.mono
            font.pixelSize: root.size
            text: "*"
        }

        Rectangle {
            readonly property int cells: field.length < 13 ? 13 : field.length < 17 ? 17 : 21 + Math.ceil(Math.max(0, field.length - 20) / 4) * 4
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 108
            width: Math.min(Math.ceil(cells * star.advanceWidth) + 16, parent.width - 2 * root.margin)
            height: 44
            Behavior on width {
                NumberAnimation { duration: 140; easing.type: Easing.OutQuint }
            }
            color: root.alpha(root.bgDim, 0.94)
            border.width: 1
            border.color: root.status && field.text === "" ? root.red : field.activeFocus ? root.accent : root.borderColor
            transform: Translate {
                id: nudge
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -10; duration: 40 }
                NumberAnimation { target: nudge; property: "x"; to: 10; duration: 70 }
                NumberAnimation { target: nudge; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 4; duration: 50 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 40 }
            }

            TextInput {
                id: field
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 8
                anchors.verticalCenter: parent.verticalCenter
                enabled: !root.busy
                echoMode: TextInput.Password
                passwordCharacter: "*"
                color: root.fg
                font.family: root.mono
                font.pixelSize: root.size
                renderType: Text.NativeRendering
                onAccepted: if (text !== "") root.submitted(text)
                Keys.onPressed: event => {
                    root.typed();
                    event.accepted = false;
                }
                Keys.onEscapePressed: text = ""
            }
        }

        Row {
            id: statusLine
            readonly property bool idle: !root.status && !root.busy && !root.capsLock
            x: root.margin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64
            spacing: 10

            Rectangle {
                visible: statusLine.idle
                anchors.verticalCenter: parent.verticalCenter
                width: enterKey.implicitWidth + 12
                height: enterKey.implicitHeight
                color: "transparent"
                border.width: 1
                border.color: root.fgMuted

                Text {
                    id: enterKey
                    anchors.centerIn: parent
                    text: "Enter"
                    color: root.fgMuted
                    font.family: root.mono
                    font.pixelSize: Math.round(root.small * 0.85)
                    renderType: Text.NativeRendering
                }
            }

            Text {
                width: Math.min(300, root.width - 2 * root.margin)
                text: root.status || (root.busy ? "checking" + ".".repeat(root.dots) : root.capsLock ? "caps lock is on" : root.verb)
                color: root.status ? root.red : root.capsLock && !root.busy ? root.yellow : root.fgMuted
                font.family: root.mono
                font.pixelSize: root.small
                renderType: Text.NativeRendering
            }
        }

        Text {
            x: root.margin
            anchors.top: statusLine.bottom
            anchors.topMargin: 4
            width: parent.width - 2 * root.margin
            text: root.hint
            visible: text !== ""
            wrapMode: Text.Wrap
            color: root.yellow
            font.family: root.mono
            font.pixelSize: root.small
            renderType: Text.NativeRendering
        }
    }
}
