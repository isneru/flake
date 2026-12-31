import QtQuick
import Vela.Core

Column {
    id: notices

    required property var browser
    property ListModel items: ListModel {}
    property int seq: 0

    spacing: 6

    function push(kind, text) {
        if (!text)
            return;
        if (items.count && items.get(items.count - 1).text === text)
            return;
        items.append({
            key: ++seq,
            kind: kind,
            text: text
        });
        while (items.count > 5)
            items.remove(0);
    }

    function clear() {
        items.clear();
    }

    function drop(key) {
        for (let i = 0; i < items.count; i++) {
            if (items.get(i).key === key) {
                items.remove(i);
                return;
            }
        }
    }

    move: Transition {
        NumberAnimation {
            property: "y"
            duration: Motion.glide
            easing.type: Motion.curve
        }
    }

    component Action: Rectangle {
        id: action

        property string label
        signal activated

        width: actionText.implicitWidth + 20
        height: actionText.implicitHeight + 10
        radius: Theme.radius - 4
        color: actionMouse.containsMouse ? Theme.bgAlt : Theme.raw(Theme.bgAlt, 0.5)

        Text {
            id: actionText
            anchors.centerIn: parent
            text: action.label
            color: actionMouse.containsMouse ? Theme.fg : Theme.fgDim
            font.family: Theme.sans
            font.pixelSize: Theme.sizeTiny
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: action.activated()
        }
    }

    Repeater {
        model: notices.browser.downloads

        Rectangle {
            id: download

            required property int key
            required property string name
            required property real received
            required property real total
            required property int state
            required property string path
            required property string reason
            property real t: 0

            readonly property bool running: state === 1 || state === 0
            readonly property real ratio: total > 0 ? Math.min(received / total, 1) : 0
            readonly property string folder: path.slice(0, path.lastIndexOf("/"))
            readonly property var actions: running ? ["cancel"] : state === 2 ? ["open", "folder"] : state === 4 ? ["retry", "dismiss"] : ["dismiss"]

            anchors.horizontalCenter: parent.horizontalCenter
            width: notices.width
            height: Math.max(labels.implicitHeight, buttons.implicitHeight) + 20
            radius: Theme.radius
            color: Theme.bgDim
            border.width: 1
            border.color: state === 4 ? Theme.error : state === 2 ? Theme.success : Theme.edge
            clip: true
            opacity: t
            transform: Translate {
                y: Math.round((1 - download.t) * -Motion.shift)
            }

            Component.onCompleted: t = 1

            Behavior on t {
                NumberAnimation {
                    duration: Motion.enter
                    easing.type: Motion.curve
                }
            }

            Behavior on border.color {
                ColorAnimation {
                    duration: Motion.morph
                }
            }

            function act(label) {
                if (label === "open")
                    Sys.open(path);
                else if (label === "folder")
                    Sys.open(folder);
                else if (label === "cancel")
                    notices.browser.downloadAction("cancel", key);
                else if (label === "retry")
                    notices.browser.downloadAction("retry", key);
                else
                    notices.browser.downloadAction("remove", key);
            }

            Column {
                id: labels
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32 - buttons.width - 12
                spacing: 2

                Text {
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: download.name
                    color: Theme.fg
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeSmall
                }

                Text {
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: download.state === 2 ? "Saved in " + download.folder.replace(Sys.home, "~") : download.state === 3 ? "Cancelled" : download.state === 4 ? "Failed" + (download.reason ? ": " + download.reason : "") : download.total > 0 ? Math.floor(download.ratio * 100) + "%  " + notices.browser.fmtBytes(download.received) + " of " + notices.browser.fmtBytes(download.total) : notices.browser.fmtBytes(download.received)
                    color: download.state === 4 ? Theme.error : download.state === 2 ? Theme.named : download.state === 3 ? Theme.warning : Theme.number
                    font.family: Theme.mono
                    font.pixelSize: Theme.sizeTiny
                }
            }

            Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: download.actions

                    Action {
                        required property string modelData
                        label: modelData[0].toUpperCase() + modelData.slice(1)
                        onActivated: download.act(modelData)
                    }
                }
            }

            Item {
                visible: download.running
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 2
                width: parent.width * download.ratio
                clip: true
                Behavior on width {
                    NumberAnimation {
                        duration: Motion.glide
                    }
                }

                Rectangle {
                    y: parent.height - download.height
                    width: download.width
                    height: download.height
                    radius: download.radius
                    color: Theme.accent
                }
            }
        }
    }

    Repeater {
        model: notices.items

        Rectangle {
            id: toast

            required property int key
            required property string kind
            required property string text
            property real t: 0

            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(body.implicitWidth + 32, notices.width)
            height: body.implicitHeight + 16
            radius: Theme.radius
            color: Theme.bgDim
            border.width: 1
            border.color: kind === "error" ? Theme.error : kind === "warning" ? Theme.warning : Theme.edge
            opacity: t
            transform: Translate {
                y: Math.round((1 - toast.t) * -Motion.shift)
            }

            Component.onCompleted: t = 1

            Behavior on t {
                NumberAnimation {
                    duration: Motion.enter
                    easing.type: Motion.curve
                }
            }

            Timer {
                running: true
                interval: toast.kind === "error" ? 8000 : toast.kind === "warning" ? 5000 : 3000
                onTriggered: notices.drop(toast.key)
            }

            Text {
                id: body
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, notices.width - 32)
                text: toast.text
                color: toast.kind === "error" ? Theme.error : toast.kind === "warning" ? Theme.warning : Theme.fg
                font.family: Theme.sans
                font.pixelSize: Theme.sizeSmall
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
            }

            MouseArea {
                anchors.fill: parent
                onClicked: notices.drop(toast.key)
            }
        }
    }
}
