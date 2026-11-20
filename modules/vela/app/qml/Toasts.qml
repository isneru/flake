import QtQuick
import Vela.Core

Column {
    id: toasts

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

    Repeater {
        model: toasts.items

        Rectangle {
            id: toast

            required property int key
            required property string kind
            required property string text
            property real t: 0

            width: Math.min(body.implicitWidth + 28, toasts.width)
            height: body.implicitHeight + 16
            radius: Theme.radius - 2
            color: Theme.bgDim
            border.width: 1
            border.color: kind === "error" ? Theme.error : kind === "warning" ? Theme.warning : Theme.border
            opacity: t
            transform: Translate {
                x: Math.round((1 - toast.t) * -Motion.shift)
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
                onTriggered: toasts.drop(toast.key)
            }

            Text {
                id: body
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, toasts.width - 28)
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
                onClicked: toasts.drop(toast.key)
            }
        }
    }
}
