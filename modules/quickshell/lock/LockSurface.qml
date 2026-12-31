import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Wayland
import "root:/singletons"
import "root:/bare"

Item {
    id: root

    property var screen: null
    property string pending: ""
    property real shown: Lock.rise ? 0 : 1

    readonly property string hintText: "PAM is not answering — recover from a TTY with Ctrl+Alt+F2"

    function submit(password) {
        if (face.busy || Lock.leaving)
            return;
        root.pending = password;
        face.clearField();
        face.status = "";
        face.busy = true;
        if (!pam.start()) {
            face.busy = false;
            root.pending = "";
            face.status = "auth unavailable";
            face.hint = root.hintText;
        }
    }

    function lift() {
        if (root.shown === 0 && Lock.locked && !Lock.leaving && !rise.running)
            rise.start();
    }

    function agenda() {
        const e = Agenda.ongoing ?? Agenda.nextEvent;
        if (!e)
            return "";
        const where = e.location && !e.title.includes(e.location) ? ` @ ${e.location}` : "";
        if (Agenda.ongoing)
            return `${e.title}${where} (until ${Agenda.hhmm(e.end)})`;
        if (Agenda.sameDay(new Date(e.start), new Date(Agenda.now)))
            return `${Agenda.hhmm(e.start)} ${e.title}${where} (${Agenda.untilText(e)})`;
        return `${Agenda.untilText(e)} ${e.title}${where}`;
    }

    function batteryTime() {
        const b = BareState.battery;
        if (b?.state === UPowerDeviceState.Charging) {
            const t = BareState.mins(b.timeToFull);
            return t ? t + " to full" : "";
        }
        if (b?.state === UPowerDeviceState.Discharging) {
            const t = BareState.mins(b.timeToEmpty);
            return t ? t + " left" : "";
        }
        return "";
    }

    function weather() {
        if (!Weather.ready)
            return "";
        const d = Weather.daily[0];
        return `${Weather.temp} ${Weather.info.label.toLowerCase()}` + (d ? `, ${Math.round(d.min)}° to ${Math.round(d.max)}°` : "");
    }

    PamContext {
        id: pam
        config: "quickshell"
        configDirectory: "/etc/pam.d"

        onPamMessage: {
            if (pam.responseRequired)
                pam.respond(root.pending);
        }

        onCompleted: result => {
            root.pending = "";
            if (result === PamResult.Success) {
                face.status = "";
                Lock.release();
                return;
            }
            face.busy = false;
            face.status = result === PamResult.MaxTries ? "too many attempts" : "wrong password";
            face.focusField();
        }

        onError: {
            face.busy = false;
            root.pending = "";
            face.status = "authentication error";
            face.hint = root.hintText;
            face.focusField();
        }
    }

    Image {
        id: paper
        anchors.fill: parent
        visible: !Lock.copy
        source: Lock.wallpaper ? "file://" + Lock.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        onStatusChanged: if (status === Image.Ready) root.lift()
    }

    ScreencopyView {
        id: copy
        anchors.fill: parent
        captureSource: Lock.copy ? root.screen : null
        onHasContentChanged: if (hasContent) root.lift()
    }

    Timer {
        interval: 200
        running: root.shown === 0
        onTriggered: root.lift()
    }

    SequentialAnimation {
        id: rise
        PropertyAction { target: face; property: "drift"; value: 90 }
        NumberAnimation { target: root; property: "shown"; to: 0.05; duration: 180; easing.type: Easing.OutSine }
        ParallelAnimation {
            NumberAnimation { target: root; property: "shown"; to: 1; duration: 320; easing.type: Easing.InCubic }
            NumberAnimation { target: face; property: "drift"; to: 0; duration: 320; easing.type: Easing.InCubic }
        }
        NumberAnimation { target: face; property: "drift"; to: -14; duration: 70; easing.type: Easing.OutQuad }
        NumberAnimation { target: face; property: "drift"; to: 4; duration: 160; easing.type: Easing.InOutSine }
        NumberAnimation { target: face; property: "drift"; to: 0; duration: 120; easing.type: Easing.InOutSine }
    }

    SequentialAnimation {
        id: fall
        NumberAnimation { target: face; property: "drift"; to: -18; duration: 130; easing.type: Easing.OutQuad }
        ParallelAnimation {
            NumberAnimation { target: root; property: "shown"; to: 0; duration: 300; easing.type: Easing.InCubic }
            NumberAnimation { target: face; property: "drift"; to: 120; duration: 300; easing.type: Easing.InCubic }
        }
        NumberAnimation { target: root; property: "shown"; to: 0.025; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shown"; to: 0; duration: 110; easing.type: Easing.InQuad }
    }

    Connections {
        target: Lock
        function onLeavingChanged() {
            if (!Lock.leaving)
                return;
            rise.stop();
            fall.start();
        }
    }

    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.round(parent.height * root.shown)
        clip: true

        MultiEffect {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.height
            visible: !Mode.solid
            source: Lock.copy ? copy : paper
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 64
        }

        BareFace {
            id: face
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.height

            user: Quickshell.env("USER") || "user"
            wallpaper: Lock.wallpaper
            battery: BareState.battery ? Math.round(BareState.battery.percentage * 100) : -1
            charging: BareState.battery?.state === UPowerDeviceState.Charging
            networkLabel: BareState.networkName

            since: Qt.formatDateTime(new Date(Lock.lockedAt), "HH:mm")
            batteryTime: root.batteryTime()
            eventLabel: Agenda.ongoing ? "now" : "next"
            event: root.agenda()
            track: BareState.bareTitle(BareState.mediaPlayer?.trackTitle ?? "", BareState.mediaPlayer?.trackArtist ?? "")
            artist: BareState.mediaPlayer?.trackArtist ?? ""
            artUrl: BareState.mediaPlayer?.trackArtUrl ?? ""
            playing: BareState.mediaPlayer?.isPlaying ?? false
            weather: root.weather()

            bg: Theme.bg
            bgDim: Theme.bgDim
            bgAlt: Theme.bgAlt
            fgDim: Theme.fgDim
            borderColor: Theme.edge
            fg: Theme.fg
            fgMuted: Theme.fgMuted
            accent: Theme.accent
            red: Theme.ansiRed
            green: Theme.ansiGreen
            yellow: Theme.ansiYellow
            cyan: Theme.ansiCyan
            blue: Theme.ansiBlue
            magenta: Theme.ansiMagenta
            mono: Theme.themeMono
            size: Theme.themeSize
            small: Mode.barFont
            solid: Mode.solid
            backdrop: Mode.solid

            capsLock: BareState.capsLock
            onTyped: BareState.checkCaps()
            onStatusChanged: if (status) wave.reject()

            decor: Portal {
                id: wave
                anchors.fill: parent
                running: root.shown > 0
                ink: Theme.alpha(Theme.accent, 0.5)
                paper: "transparent"
                lead: face.margin
                soft: 200
                length: face.length
                busy: face.busy
            }
            onSubmitted: password => root.submit(password)
            onMediaRequested: action => {
                const p = action === "toggle" ? BareState.mediaToggle : BareState.mediaPlayer;
                if (action === "toggle" && p?.canTogglePlaying)
                    p.togglePlaying();
                else if (action === "previous" && p?.canGoPrevious)
                    p.previous();
                else if (action === "next" && p?.canGoNext)
                    p.next();
                face.focusField();
            }
            Component.onCompleted: {
                focusField();
                BareState.checkCaps();
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.border
            visible: root.shown > 0 && root.shown < 1
        }
    }

    Rectangle {
        id: veil
        readonly property bool ready: (paper.status === Image.Ready || paper.status === Image.Error || !Lock.wallpaper) && (UPower.displayDevice?.ready ?? false)
        property bool lifted: Lock.copy
        anchors.fill: parent
        color: "black"
        opacity: veil.lifted ? 0 : 1
        visible: opacity > 0
        onReadyChanged: if (ready) veil.lifted = true
        Component.onCompleted: if (ready) veil.lifted = true

        Behavior on opacity {
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        Timer {
            interval: 800
            running: !veil.lifted
            onTriggered: veil.lifted = true
        }
    }
}
