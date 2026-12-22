import QtQuick
import "root:/singletons"
import "root:/store"

Column {
    id: root

    property string label: ""
    property string value: ""
    property string placeholder: ""
    property bool readOnly: false
    property int size: Style.body
    readonly property alias text: input.text
    signal edited(string text)
    signal committed(string text)
    signal stepped(int n)
    signal accepted

    function reset(): void {
        input.text = root.value;
    }

    function focusInput(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    onValueChanged: root.reset()
    Component.onCompleted: root.reset()

    spacing: 4

    Text {
        visible: root.label
        text: root.label
        font.family: Style.family
        font.pixelSize: Style.tiny
        font.weight: Font.Medium
        color: Style.muted
    }

    Rectangle {
        width: root.width
        height: Math.max(34, input.implicitHeight + 14)
        radius: Style.r(10)
        color: input.activeFocus ? Style.picked : Style.well

        Behavior on color {
            ColorAnimation {
                duration: 140
            }
        }

        WheelHandler {
            enabled: !root.readOnly
            onWheel: event => root.stepped(event.angleDelta.y > 0 ? 1 : -1)
        }

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            readOnly: root.readOnly
            clip: true
            font.family: Style.family
            font.pixelSize: root.size
            color: Style.text
            selectionColor: Theme.accent
            selectedTextColor: Style.onAccent
            onTextEdited: root.edited(text)
            onEditingFinished: root.committed(text)
            Keys.onUpPressed: root.stepped(1)
            Keys.onDownPressed: root.stepped(-1)
            Keys.onReturnPressed: {
                root.committed(text);
                root.accepted();
            }
            Keys.onEnterPressed: {
                root.committed(text);
                root.accepted();
            }

            Text {
                anchors.fill: parent
                visible: !input.text
                text: root.placeholder
                font: input.font
                color: Style.faint
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
