import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"

Item {
    id: root

    property string label: ""
    property string value: ""
    property bool suggests: true
    property alias input: field
    readonly property var hits: root.suggests && field.activeFocus ? Mail.suggest(field.text) : []
    property int pick: 0

    signal edited(string text)

    implicitHeight: 40
    z: field.activeFocus ? 10 : 0

    function complete(i: int): void {
        const hit = root.hits[i];
        if (!hit)
            return;
        const parts = field.text.split(/[,;]/);
        parts[parts.length - 1] = " " + hit.addr;
        field.text = parts.map(p => p.trim()).filter(p => p).join(", ") + ", ";
        root.pick = 0;
    }

    onValueChanged: if (!field.activeFocus && field.text !== root.value)
        field.text = root.value

    RowLayout {
        anchors.fill: parent
        spacing: 10

        Text {
            text: root.label
            font.family: Style.family
            font.pixelSize: Style.body
            color: Theme.kind
        }

        TextInput {
            id: field
            Layout.fillWidth: true
            text: root.value
            onTextChanged: {
                root.pick = 0;
                if (activeFocus)
                    root.edited(text);
            }
            font.family: Style.family
            font.pixelSize: Style.body
            color: Style.text
            selectionColor: Theme.accent
            selectedTextColor: Style.onAccent
            clip: true
            verticalAlignment: TextInput.AlignVCenter
            Keys.onPressed: event => {
                if (!root.hits.length)
                    return;
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    root.pick = (root.pick + (event.key === Qt.Key_Down ? 1 : -1) + root.hits.length) % root.hits.length;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.complete(root.pick);
                    event.accepted = true;
                }
            }
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: field.activeFocus ? 2 : 1
        color: field.activeFocus ? Theme.accent : Theme.border
    }

    Rectangle {
        visible: root.hits.length > 0
        x: field.x
        y: parent.height + 2
        width: Math.min(460, parent.width - field.x)
        height: hitList.implicitHeight + 8
        radius: Style.r(10)
        color: Theme.bgAlt
        border.color: Theme.edge
        border.width: 1

        Column {
            id: hitList
            x: 4
            y: 4
            width: parent.width - 8

            Repeater {
                model: root.hits

                delegate: Rectangle {
                    id: hit

                    required property var modelData
                    required property int index

                    width: hitList.width
                    height: 40
                    radius: Style.r(6)
                    color: hit.index === root.pick ? Style.picked : (hitHover.hovered ? Style.hover : Style.clear)

                    HoverHandler {
                        id: hitHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: root.complete(hit.index)
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        width: parent.width - 20

                        Text {
                            width: parent.width
                            text: hit.modelData.name || hit.modelData.addr
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: Style.text
                        }

                        Text {
                            width: parent.width
                            visible: !!hit.modelData.name
                            text: hit.modelData.addr
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            color: Style.muted
                        }
                    }
                }
            }
        }
    }
}
