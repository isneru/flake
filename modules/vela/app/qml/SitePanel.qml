import QtQuick
import Vela.Core

Rectangle {
    id: panel

    required property var win
    property var page: null
    property bool shown: false
    property bool stale: false
    property real t: shown ? 1 : 0

    readonly property string host: page ? page.host : ""
    readonly property string origin: page ? (/^[a-z][a-z0-9+.-]*:\/\/[^\/?#]+/i.exec(page.url) || [""])[0] + "/" : ""
    readonly property bool web: page !== null && /^https?:/.test(page.url)
    property bool ads: true
    property var asked: []

    function open(target) {
        page = target;
        stale = false;
        ads = !Blocker.isAllowed(host);
        asked = Object.keys(Store.permissions[origin] ?? {}).sort();
        shown = true;
    }

    function answer(feature) {
        const v = (Store.permissions[origin] ?? {})[feature];
        return v === undefined ? "Ask" : v ? "Allow" : "Block";
    }

    function choose(feature, value) {
        Store.remember(origin, feature, value === "Ask" ? null : value === "Allow");
    }

    function zoom(name) {
        win.commands.run(name, 0);
    }

    function toggleAds() {
        if (!web)
            return;
        ads = Blocker.toggleHost(host);
        stale = !stale;
    }

    function press(key) {
        const n = parseInt(key);
        if (key === "<Escape>" || key === "q")
            win.setMode("normal");
        else if (key === "+" || key === "-" || key === "=")
            zoom(key === "+" ? "zoom-in" : key === "-" ? "zoom-out" : "zoom");
        else if (key === "d" && Theme.dark)
            Store.toggleLight(host);
        else if (key === "a")
            toggleAds();
        else if (key === "r" && stale) {
            page.view.reload();
            win.setMode("normal");
        } else if (n > 0 && n <= asked.length) {
            const order = ["Ask", "Allow", "Block"];
            choose(asked[n - 1], order[(order.indexOf(answer(asked[n - 1])) + 1) % 3]);
        }
    }

    component Key: Rectangle {
        property string key: ""

        width: Math.max(height, keyText.implicitWidth + 10)
        height: Theme.sizeTiny + 7
        radius: 4
        color: Theme.raw(Theme.fg, 0.09)

        Text {
            id: keyText
            anchors.centerIn: parent
            text: parent.key
            color: Theme.fgDim
            font.family: Theme.mono
            font.pixelSize: Theme.sizeTiny
        }
    }

    component Button: Rectangle {
        id: button

        property string label: ""
        property string key: ""
        property bool on: false
        property color tone: Theme.fg
        signal clicked

        width: inner.width + 20
        height: Theme.sizeSmall + 14
        radius: Theme.radius - 4
        color: on ? Theme.raw(tone, 0.2) : Theme.raw(Theme.bgAlt, buttonMouse.containsMouse ? 1 : 0.6)

        Row {
            id: inner
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: button.label !== ""
                text: button.label
                color: button.on ? button.tone : Theme.fgDim
                font.family: Theme.sans
                font.pixelSize: Theme.sizeTiny
                font.weight: Font.Medium
            }

            Key {
                visible: button.key !== ""
                anchors.verticalCenter: parent.verticalCenter
                key: button.key
            }
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: button.clicked()
        }
    }

    component Line: Item {
        id: line

        property string label: ""
        default property alias controls: side.data

        width: parent.width
        height: Theme.sizeSmall + 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - side.width - 16)
            elide: Text.ElideRight
            text: line.label
            color: Theme.fg
            font.family: Theme.sans
            font.pixelSize: Theme.sizeSmall
        }

        Row {
            id: side
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
        }
    }

    component Toggle: Button {
        label: on ? "On" : "Off"
        tone: Theme.success
    }

    visible: t > 0
    opacity: t
    transform: Translate {
        y: Math.round((1 - panel.t) * -Motion.shift)
    }
    height: body.implicitHeight + 28
    radius: Theme.radius
    color: Theme.bgDim
    border.width: 1
    border.color: Theme.edge

    Behavior on t {
        NumberAnimation {
            duration: panel.shown ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    MouseArea {
        parent: panel.parent
        anchors.fill: parent
        z: -1
        enabled: panel.shown
        visible: panel.shown
        acceptedButtons: Qt.AllButtons
        onPressed: panel.win.setMode("normal")
    }

    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: body

        x: 16
        y: 14
        width: parent.width - 32
        spacing: 8

        Item {
            width: parent.width
            height: Theme.size + 14

            SiteIcon {
                id: icon
                anchors.verticalCenter: parent.verticalCenter
                size: 20
                url: panel.page ? panel.page.url : ""
            }

            Text {
                anchors.left: icon.right
                anchors.leftMargin: 10
                anchors.right: safety.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: panel.host
                color: Theme.fg
                font.family: Theme.sans
                font.pixelSize: Theme.size
                font.weight: Font.Medium
            }

            Text {
                id: safety
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: panel.web
                text: panel.page && panel.page.secure ? "Encrypted" : "Not encrypted"
                color: panel.page && panel.page.secure ? Theme.readable(Theme.success) : Theme.readable(Theme.warning)
                font.family: Theme.sans
                font.pixelSize: Theme.sizeTiny
            }
        }

        Line {
            label: "Zoom"

            Button {
                key: "-"
                onClicked: panel.zoom("zoom-out")
            }

            Text {
                width: 52
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: Math.round((panel.page ? panel.page.zoom : 1) * 100) + "%"
                color: Theme.number
                font.family: Theme.mono
                font.pixelSize: Theme.sizeSmall
            }

            Button {
                key: "+"
                onClicked: panel.zoom("zoom-in")
            }

            Button {
                label: "Reset"
                key: "="
                visible: panel.page !== null && panel.page.zoom !== 1
                onClicked: panel.zoom("zoom")
            }
        }

        Line {
            visible: Theme.dark
            label: "Darken pages"

            Toggle {
                key: "d"
                on: panel.page !== null && !panel.page.light
                onClicked: Store.toggleLight(panel.host)
            }
        }

        Line {
            visible: panel.web
            label: "Block ads"

            Button {
                visible: panel.stale
                label: "Reload to apply"
                key: "r"
                on: true
                tone: Theme.readable(Theme.warning)
                onClicked: panel.press("r")
            }

            Toggle {
                key: "a"
                on: panel.ads
                onClicked: panel.toggleAds()
            }
        }

        Text {
            visible: panel.asked.length > 0
            topPadding: 8
            text: "Permissions"
            color: Theme.kind
            font.family: Theme.sans
            font.pixelSize: Theme.sizeTiny
            font.weight: Font.Medium
        }

        Repeater {
            model: panel.asked

            Line {
                id: permission

                required property string modelData
                required property int index
                readonly property string answer: Store.permissions ? panel.answer(modelData) : ""

                label: (panel.win.permissionNames[modelData] ?? "Other").replace(/^(Your|To) (.)/, (m, a, b) => b.toUpperCase())

                Repeater {
                    model: ["Ask", "Allow", "Block"]

                    Button {
                        required property string modelData

                        label: modelData
                        on: permission.answer === modelData
                        tone: modelData === "Allow" ? Theme.readable(Theme.success) : modelData === "Block" ? Theme.readable(Theme.error) : Theme.fg
                        onClicked: panel.choose(permission.modelData, modelData)
                    }
                }

                Key {
                    anchors.verticalCenter: parent.verticalCenter
                    key: String(permission.index + 1)
                }
            }
        }
    }
}
