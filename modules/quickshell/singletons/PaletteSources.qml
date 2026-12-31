pragma Singleton
import QtQuick
import Quickshell
import "root:/singletons"
import "root:/menus" as M

Singleton {
    id: root

    property int rev: 0

    readonly property var groups: [weatherMenu, trayMenu, netMenu, calendarMenu, captureMenu, recordMenu, replayMenu, reposMenu, timerMenu, clipboardMenu, notesMenu, savedNetworksMenu, windowsMenu, displaysMenu, audioMenu, musicMenu, calcMenu, bluetoothMenu, sendAndShelfMenu, shareMenu, callMenu, phoneMenu, monitorMenu, rebuildMenu, inputMenu, wifiMenu, nightMenu, powerMenu, fansMenu, controlMenu, themeMenu, wallpaperMenu, appsMenu]

    M.WeatherMenu {
        id: weatherMenu
    }
    M.TrayMenu {
        id: trayMenu
    }
    M.NetMenu {
        id: netMenu
    }
    M.CalendarMenu {
        id: calendarMenu
    }
    M.CaptureMenu {
        id: captureMenu
    }
    M.RecordMenu {
        id: recordMenu
    }
    M.ReplayMenu {
        id: replayMenu
    }
    M.ReposMenu {
        id: reposMenu
    }
    M.TimerMenu {
        id: timerMenu
    }
    M.ClipboardMenu {
        id: clipboardMenu
    }
    M.NotesMenu {
        id: notesMenu
    }
    M.SavedNetworksMenu {
        id: savedNetworksMenu
    }
    M.WindowsMenu {
        id: windowsMenu
    }
    M.DisplaysMenu {
        id: displaysMenu
    }
    M.AudioMenu {
        id: audioMenu
    }
    M.MusicMenu {
        id: musicMenu
    }
    M.CalcMenu {
        id: calcMenu
    }
    M.BluetoothMenu {
        id: bluetoothMenu
    }
    M.SendAndShelfMenu {
        id: sendAndShelfMenu
    }
    M.ShareMenu {
        id: shareMenu
    }
    M.CallMenu {
        id: callMenu
    }
    M.PhoneMenu {
        id: phoneMenu
    }
    M.MonitorMenu {
        id: monitorMenu
    }
    M.RebuildMenu {
        id: rebuildMenu
    }
    M.InputMenu {
        id: inputMenu
    }
    M.WifiMenu {
        id: wifiMenu
    }
    M.NightMenu {
        id: nightMenu
    }
    M.PowerMenu {
        id: powerMenu
    }
    M.FansMenu {
        id: fansMenu
    }
    M.ControlMenu {
        id: controlMenu
    }
    M.ThemeMenu {
        id: themeMenu
    }
    M.WallpaperMenu {
        id: wallpaperMenu
    }
    M.AppsMenu {
        id: appsMenu
    }

    function of(key) {
        return root.groups.find(g => g.levels.includes(key)) ?? null;
    }

    function handles(key) {
        return root.of(key) !== null;
    }

    function show() {
        for (const g of root.groups)
            if (g.show)
                g.show();
    }

    function hide() {
        for (const g of root.groups)
            if (g.hide)
                g.hide();
    }

    function url(path) {
        return !path || path.startsWith("https://") ? path : "file://" + path;
    }

    function info(label) {
        return [{ key: "info", label: label, info: true }];
    }

    function rows(lv) {
        root.rev;
        return root.of(lv.key)?.rows(lv) ?? [];
    }

    function typed(lv, q) {
        const g = root.of(lv.key);
        return q.trim() && g?.typed ? g.typed(lv, q) : [];
    }

    function header(lv) {
        const g = root.of(lv.key);
        return g?.header ? g.header(lv) : [];
    }

    function emptyText(lv) {
        const g = root.of(lv.key);
        return g?.emptyText ? g.emptyText(lv) : null;
    }

    function placeholder(lv) {
        const g = root.of(lv.key);
        return g?.placeholder ? g.placeholder(lv) : "";
    }

    function enter(lv) {
        const g = root.of(lv.key);
        if (g?.enter)
            g.enter(lv);
    }

    function leave(lv) {
        const g = root.of(lv.key);
        if (g?.leave)
            g.leave(lv);
    }

    function query(lv, text) {
        const g = root.of(lv.key);
        if (g?.query)
            g.query(lv, text);
    }

    function headAct(lv, c) {
        const g = root.of(lv.key);
        if (g?.headAct)
            g.headAct(lv, c);
    }

    function setSeg(lv, c, i) {
        if (c.key === "profile")
            root.of("power").setProfile(i);
        else
            root.of(lv.key)?.setSeg?.(lv, c, i);
    }

    function adjust(lv, it, d) {
        const g = root.of(lv.key);
        return g?.adjust ? g.adjust(lv, it, d) : false;
    }

    function run(lv, it, fresh) {
        const g = root.of(lv.key);
        if (g?.run)
            g.run(lv, it, fresh);
    }

    function submit(lv, text) {
        const t = text.trim();
        const g = root.groups.find(x => (x.targets ?? []).includes(lv.target));
        if (t && g)
            g.submit(lv, t);
    }

    function busy(label, sub) {
        BareState.showOsd("busy", { label: label, sub: sub });
    }

    function settleSoon() {
        idle.restart();
    }

    Timer {
        id: idle
        interval: 400
        onTriggered: {
            root.rev++;
            if (BareState.osdKind === "busy")
                BareState.close();
        }
    }
}
