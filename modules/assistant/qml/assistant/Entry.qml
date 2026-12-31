import QtQuick
import Quickshell.Wayland
import "root:/singletons"
import "root:/store"
import "root:/ui"

// The microphone, the video, and where he writes instead of talking. It only holds the keyboard while he writes, because what
// Claude types on the screen goes to whoever has it.
Item {
    id: root

    required property Backend voice
    property bool asked: false
    readonly property bool active: input.activeFocus
    readonly property bool ready: voice.live && !["", "preparar", "fazer"].includes(voice.phase)
    readonly property int keyboard: !ready || leaving.running ? WlrKeyboardFocus.None : asked ? WlrKeyboardFocus.Exclusive : over.hovered || active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitHeight: (voice.writes ? box.height : 34) + 10
    onActiveChanged: {
        voice.writing(active);
        if (!active)
            asked = false;
    }

    function begin(): void {
        if (voice.phase === "fazer")
            voice.hush();
        voice.writes = true;
        input.forceActiveFocus();
        // The click gave the card the keyboard, unless Claude was acting.
        asked = !active;
    }

    function leave(): void {
        asked = false;
        input.focus = false;
        leaving.restart();
    }

    function send(): void {
        const text = input.text.trim();
        if (!text)
            return;
        leaving.text = text;
        input.clear();
        leave();
    }

    // The question goes with a capture of the screen, so his window needs the keyboard back first.
    Timer {
        id: leaving

        property string text: ""

        interval: 150
        onTriggered: {
            if (text)
                root.voice.tell(text);
            text = "";
        }
    }

    HoverHandler {
        id: over
        parent: root.voice.writes ? box : write
        cursorShape: root.voice.writes ? Qt.IBeamCursor : Qt.PointingHandCursor
    }

    TextButton {
        id: mute
        y: root.height - 10 - height
        width: 112
        glyph: root.voice.muted ? "mic" : "mic-off"
        text: root.voice.muted ? "Unmute" : "Mute"
        tint: root.voice.muted ? Theme.warning : Style.text
        onActivated: root.voice.mute()
    }

    TextButton {
        id: write
        visible: !root.voice.writes
        x: mute.width + 8
        width: 112
        filled: true
        glyph: "pencil"
        text: "Write"
        onActivated: root.begin()
    }

    TextButton {
        id: film
        x: root.width - width
        y: mute.y
        width: 112
        glyph: root.voice.filming ? "square" : "video"
        text: root.voice.filming ? "Stop" : "Record"
        tint: root.voice.filming ? Theme.error : Style.text
        onActivated: root.voice.film()
    }

    Rectangle {
        id: box
        visible: root.voice.writes
        x: mute.width + 8
        width: film.x - 8 - x
        height: Math.min(input.implicitHeight, 96) + 16
        radius: Mode.roundRow
        color: root.active ? Style.picked : Style.well

        Flickable {
            id: view
            anchors.fill: parent
            anchors.margins: 8
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            clip: true
            contentHeight: input.height
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            TextEdit {
                id: input
                width: view.width
                height: Math.max(implicitHeight, view.height)
                readOnly: !root.ready
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                font.family: Style.family
                font.pixelSize: Style.body
                color: Style.text
                selectionColor: Theme.accent
                selectedTextColor: Style.onAccent
                onCursorRectangleChanged: {
                    const at = cursorRectangle;
                    view.contentY = Math.max(0, Math.min(view.contentY, at.y), at.y + at.height - view.height);
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.voice.writes = false;
                        root.leave();
                    } else if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !(event.modifiers & Qt.ShiftModifier))
                        root.send();
                    else
                        return;
                    event.accepted = true;
                }

                Text {
                    visible: !input.text
                    width: Math.min(implicitWidth, parent.width)
                    text: "Write a message"
                    font: input.font
                    color: Style.faint
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.voice.phase === "fazer"
            onClicked: root.begin()
        }
    }
}
