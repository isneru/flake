import QtQuick
import QtWebEngine
import Vela.Core

WebEngineView {
    id: view

    required property var page
    readonly property string home: "start://page/"

    function follow(target, how) {
        const win = page.win;
        if (!target.startsWith(home)) {
            win.commands.open(target, how);
            return;
        }
        const [what, at] = target.slice(home.length + 3).split("/");
        if (what === "search")
            win.commands.run("cmd-set-text -s :open", 0);
        else if (what === "deadlines")
            Agenda.open();
        else if (what === "reopen")
            win.browser.reopen(win, parseInt(at));
    }

    profile: page.isPrivate ? Core.privateProfile : Core.profile
    url: Start.url(page.isPrivate)
    backgroundColor: Theme.bg
    settings.focusOnNavigationEnabled: false
    settings.playbackRequiresUserGesture: false

    onNavigationRequested: request => {
        const target = request.url.toString();
        if (!request.isMainFrame || target.startsWith(home + "?"))
            return;
        request.reject();
        Qt.callLater(view.follow, target, "here");
    }
    onNewWindowRequested: request => Qt.callLater(view.follow, request.requestedUrl.toString(), request.destination === WebEngineNewWindowRequest.InNewBackgroundTab ? "tab-bg" : "tab")
    onContextMenuRequested: request => {
        request.accepted = true;
        page.win.contextMenu(page, request);
    }
    onRenderProcessTerminated: (status, code) => {
        if (status !== WebEngineView.NormalTerminationStatus)
            page.win.message("error", "The start page crashed (" + code + "), press r to reload");
    }

    Connections {
        target: Start
        function onChanged() {
            view.reload();
        }
    }
}
