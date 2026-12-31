import QtQuick

BareFace {
    id: face

    user: userModel.lastUser
    wallpaper: "/var/lib/sddm-theme/wallpaper.png"
    tag: "login"
    capsLock: keyboard.capsLock

    session: sessionModel.lastIndex
    sessions: {
        const all = [];
        for (let i = 0; i < found.count; i++)
            if (found.objectAt(i))
                all.push(found.objectAt(i));
        const files = all.map(s => s.file.replace(/^.*\//, "").replace(/\.desktop$/, ""));
        return all.map((s, i) => ({ index: s.index, name: files[i].replace(/-uwsm$/, "") }))
            .filter((s, i) => !files.includes(files[i] + "-uwsm") && files[i] !== "steam");
    }

    showPower: true
    canSuspend: sddm.canSuspend
    canReboot: sddm.canReboot
    canPowerOff: sddm.canPowerOff

    bg: config.stringValue("bg") || "#11121a"
    bgDim: config.stringValue("bgDim") || "#0d0e14"
    bgAlt: config.stringValue("bgAlt") || "#1c1d27"
    fgDim: config.stringValue("fgDim") || "#9da2b3"
    borderColor: config.stringValue("border") || "#2a2b3a"
    fg: config.stringValue("fg") || "#c8ccd8"
    fgMuted: config.stringValue("fgMuted") || "#5a5f70"
    accent: config.stringValue("accent") || "#7fa8f5"
    red: config.stringValue("red") || "#ee7268"
    green: config.stringValue("green") || "#4ec79b"
    yellow: config.stringValue("yellow") || "#e0a45e"
    mono: config.stringValue("mono") || "monospace"
    size: parseInt(config.stringValue("size")) || 18
    small: parseInt(config.stringValue("sizeSmall")) || 16

    decor: Ribbons {
        id: wave
        anchors.fill: parent
        ink: face.alpha(face.accent, 0.5)
        full: face.fg
        hot: face.accent
        wrong: config.stringValue("error") || "#ee7268"
        lead: face.margin
        soft: 200
        length: face.length
        busy: face.busy
        fragmentShader: Qt.resolvedUrl("portal.frag.qsb")
    }

    onSubmitted: password => {
        face.status = "";
        face.busy = true;
        sddm.login(userModel.lastUser, password, face.session);
    }

    onSessionRequested: index => {
        face.session = index;
        face.focusField();
    }

    Instantiator {
        id: found
        model: sessionModel
        delegate: QtObject {
            required property int index
            required property string file
        }
    }

    onPowerRequested: action => {
        if (action === "poweroff")
            sddm.powerOff();
        else if (action === "reboot")
            sddm.reboot();
        else if (action === "suspend")
            sddm.suspend();
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            face.busy = false;
            face.clearField();
            wave.reject();
            face.status = "wrong password";
            face.focusField();
        }
    }

    Component.onCompleted: focusField()
}
