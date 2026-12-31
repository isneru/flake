import QtQuick
import QtWebEngine
import Vela.Core

Item {
    id: page

    required property string uid
    required property var win
    property bool isPrivate: false
    property string startUrl: ""
    property bool lazy: false
    property bool current: false
    property bool shown: current
    property bool keepRendering: false
    property bool activated: false
    property string pinnedTitle: ""
    property string restoredTitle: ""

    readonly property bool wanted: !lazy || activated
    readonly property WebEngineView view: loader.item
    readonly property bool hasView: view !== null
    readonly property WebEngineView front: blank && startLoader.item ? startLoader.item : view
    readonly property string url: view && view.url.toString() !== "about:blank" ? view.url.toString() : (navigated ? "" : startUrl)
    readonly property string host: {
        const m = /^[a-z][a-z0-9+.-]*:\/\/([^/?#:]+)/i.exec(url);
        return m ? m[1].toLowerCase() : "";
    }
    readonly property bool blank: url === "" && !navigated && !requested
    readonly property string title: {
        if (view && view.title && view.title !== view.url.toString())
            return view.title;
        if (restoredTitle)
            return restoredTitle;
        if (blank)
            return "New tab";
        return url.replace(/^https?:\/\//, "") || "Loading";
    }
    readonly property string favicon: view ? String(view.icon) : ""
    readonly property bool loading: view ? view.loading : false
    readonly property int progress: view ? view.loadProgress : 0
    readonly property bool audible: view ? view.recentlyAudible : false
    readonly property bool muted: view ? view.audioMuted : false
    readonly property bool canBack: view ? view.canGoBack : false
    readonly property bool canForward: view ? view.canGoForward : false
    readonly property bool light: host !== "" && Store.lightSites.indexOf(host) >= 0
    readonly property bool secure: url.startsWith("https://") || url.startsWith("vela:")

    property bool navigated: false
    property bool requested: false
    property var ownZoom: null
    readonly property string zoomKey: host || url.split(":")[0]
    readonly property real zoom: ownZoom ?? Store.zooms[zoomKey] ?? 1
    property int scrollPerc: 0
    property var match: null
    property string search: ""
    property bool searchBack: false
    property string hovered: ""
    property string error: ""
    property real loginAt: -1e9
    property var jsCache: ({})

    property bool typed: false
    property bool capturing: false
    property var shot: null
    readonly property bool asleep: view ? view.lifecycleState !== WebEngineView.LifecycleState.Active : !blank

    signal changed

    onTitleChanged: changed()
    onUrlChanged: changed()
    onFaviconChanged: changed()
    onLoadingChanged: changed()
    onProgressChanged: changed()
    onAudibleChanged: changed()
    onMutedChanged: changed()
    onAsleepChanged: changed()

    onShownChanged: {
        if (shown) {
            activated = true;
            shutter.restart();
        }
    }
    Component.onCompleted: {
        if (shown)
            activated = true;
    }

    Timer {
        id: shutter
        interval: 900
        onTriggered: page.capture()
    }

    Timer {
        interval: 30 * 60 * 1000
        repeat: true
        running: !page.shown && page.hasView
        onTriggered: page.sleep()
    }

    function capture() {
        if (!shown || !view || !navigated || loading || error !== "" || width < 1)
            return;
        const at = url;
        view.grabToImage(result => {
            if (url !== at)
                return;
            shot = result;
            if (!isPrivate)
                result.saveToFile(Thumbs.path(at));
        }, Qt.size(640, Math.round(640 * height / width)));
    }

    function thumb() {
        return shot ? shot.url : isPrivate ? "" : Thumbs.find(url);
    }

    function sleep() {
        const S = WebEngineView.LifecycleState;
        if (keepRendering || loading || audible || capturing || view.devToolsView || win.tabValue(uid, "pinned"))
            return;
        if (view.lifecycleState === S.Discarded || view.recommendedState === S.Active)
            return;
        view.lifecycleState = typed ? S.Frozen : view.recommendedState;
    }

    function setZoom(value) {
        if (isPrivate)
            ownZoom = value;
        else
            Store.setZoom(zoomKey, value);
    }

    function js(name) {
        if (!(name in jsCache))
            jsCache[name] = Sys.js(name).trim().replace(/;$/, "");
        return jsCache[name];
    }

    function call(name, args, cb) {
        if (!front) {
            if (cb)
                cb(null);
            return;
        }
        const code = "(" + js(name) + ")(" + (args || []).map(a => JSON.stringify(a)).join(",") + ")";
        front.runJavaScript(code, 1, r => {
            if (cb)
                cb(r);
        });
    }

    function run(code, world, cb) {
        if (!front)
            return;
        front.runJavaScript(code, world, r => {
            if (cb)
                cb(r);
        });
    }

    function ensure() {
        activated = true;
        return view;
    }

    function load(target) {
        restoredTitle = "";
        if (target === "") {
            navigated = false;
            requested = false;
            if (view)
                view.url = "about:blank";
            startUrl = "";
            return;
        }
        startUrl = target;
        if (ensure())
            view.url = target;
    }

    function find(text, backward) {
        if (!view)
            return;
        search = text;
        searchBack = backward;
        if (text === "") {
            view.findText("");
            match = null;
            return;
        }
        view.findText(text, backward ? WebEngineView.FindBackward : 0);
    }

    function findNext(reverse) {
        if (!view || search === "")
            return;
        const back = searchBack !== reverse;
        view.findText(search, back ? WebEngineView.FindBackward : 0);
    }

    function updateScroll() {
        if (!view)
            return;
        const max = view.contentsSize.height - view.height / view.zoomFactor;
        scrollPerc = max > 1 ? Math.round(100 * Math.min(Math.max(view.scrollPosition.y / max, 0), 1)) : 0;
    }

    function afterLoad() {
        if (url.startsWith("http") || url.startsWith("file:"))
            Store.visit(url, view.title);
        if (light)
            call("light", [true]);
        if (!Blocker.isAllowed(host))
            cosmetic();
        autologin();
    }

    function cosmetic() {
        const res = Blocker.cosmetic(url);
        let css = "";
        if (res.hide && res.hide.length)
            css = res.hide.join(",\n") + " { display: none !important; }\n";
        const inject = sheet => {
            if (!sheet)
                return;
            run("(function (css) { let s = document.getElementById('vela-cosmetic'); if (!s) { s = document.createElement('style'); s.id = 'vela-cosmetic'; (document.head || document.documentElement).appendChild(s); } s.textContent += css; })(" + JSON.stringify(sheet) + ")", 1);
        };
        inject(css);
        if (!res.generic)
            return;
        run("(function () { const c = new Set(), i = new Set(); for (const el of document.querySelectorAll('[class],[id]')) { if (el.id) i.add(el.id); for (const k of el.classList) c.add(k); if (c.size + i.size > 4000) break; } return [Array.from(c), Array.from(i)]; })()", 1, r => {
            if (!r)
                return;
            const sel = Blocker.hidden(page.url, r[0], r[1]);
            if (sel.length)
                inject(sel.join(",\n") + " { display: none !important; }\n");
        });
    }

    readonly property var loginForms: ({
            "moodle.isep.ipp.pt": ["form[action$='login/index.php'] input[name=username]", "form[action$='login/index.php'] input[name=password]", "form[action$='login/index.php'] input[type=submit]"],
            "portal.isep.ipp.pt": ["#ContentPlaceHolderMain_txtLoginISEP", "#ContentPlaceHolderMain_txtPasswordISEP", "#ContentPlaceHolderMain_btLoginISEP"]
        })
    property int loginRequest: -1

    function autologin() {
        const form = loginForms[host];
        if (!form || !url.startsWith("https://"))
            return;
        if (Date.now() - loginAt < 60000)
            return;
        run("!!document.querySelector(" + JSON.stringify(form[1]) + ")", 1, found => {
            if (!found)
                return;
            loginAt = Date.now();
            loginRequest = Sys.lookupCredentials();
        });
    }

    Connections {
        target: Sys
        function onCredentials(rid, user, password) {
            if (rid !== page.loginRequest)
                return;
            page.loginRequest = -1;
            if (!user) {
                page.win.message("error", "ISEP autologin: no credentials in the keyring, run system-manager isep login");
                return;
            }
            const form = page.loginForms[page.host];
            if (!form)
                return;
            page.run("(function (sel, u, p) { const [user, pass, submit] = sel.map(s => document.querySelector(s)); if (!user || !pass || !submit) return; user.value = u; pass.value = p; submit.click(); })(" + JSON.stringify(form) + "," + JSON.stringify(user) + "," + JSON.stringify(password) + ")", 1);
        }
    }

    onLightChanged: {
        if (view)
            call("light", [light]);
    }

    Loader {
        id: loader
        anchors.fill: parent
        active: page.wanted
        visible: !page.blank
        sourceComponent: WebEngineView {
            id: web

            profile: page.isPrivate ? Core.privateProfile : Core.profile
            zoomFactor: page.zoom
            backgroundColor: page.light ? "#ffffff" : Theme.bg
            focus: page.current

            settings.forceDarkMode: Theme.dark && !page.light
            settings.javascriptCanOpenWindows: true
            settings.javascriptCanAccessClipboard: true
            settings.javascriptCanPaste: true
            settings.playbackRequiresUserGesture: false
            settings.pdfViewerEnabled: true
            settings.fullScreenSupportEnabled: true
            settings.screenCaptureEnabled: true
            settings.webRTCPublicInterfacesOnly: false
            settings.dnsPrefetchEnabled: false
            settings.scrollAnimatorEnabled: false
            settings.focusOnNavigationEnabled: true
            settings.localContentCanAccessFileUrls: true
            settings.localContentCanAccessRemoteUrls: false
            settings.allowWindowActivationFromJavaScript: false
            settings.readingFromCanvasEnabled: true
            settings.webGLEnabled: true
            settings.accelerated2dCanvasEnabled: true
            settings.showScrollBars: true
            settings.backForwardCacheEnabled: true

            Component.onCompleted: {
                if (page.startUrl !== "")
                    url = page.startUrl;
            }

            onUrlChanged: {
                if (url.toString() !== "about:blank" && url.toString() !== "") {
                    page.navigated = true;
                    page.restoredTitle = "";
                }
            }
            onTitleChanged: {
                if (url.toString().startsWith("http"))
                    Store.retitle(url.toString(), title);
            }
            onLoadingChanged: info => {
                if (info.status === WebEngineLoadingInfo.LoadStartedStatus) {
                    page.match = null;
                    page.error = "";
                    page.typed = false;
                    page.capturing = false;
                    page.shot = null;
                    page.win.pageLoadStarted(page);
                } else if (info.status === WebEngineLoadingInfo.LoadSucceededStatus) {
                    page.afterLoad();
                    shutter.restart();
                } else if (info.status === WebEngineLoadingInfo.LoadFailedStatus) {
                    page.error = info.errorString;
                }
            }
            onScrollPositionChanged: {
                page.updateScroll();
                shutter.restart();
            }
            onContentsSizeChanged: page.updateScroll()
            onLinkHovered: hoveredUrl => page.hovered = hoveredUrl.toString()
            onNewWindowRequested: request => page.win.newWindowRequested(page, request)
            onFullScreenRequested: request => {
                request.accept();
                page.win.setFullscreen(request.toggleOn);
            }
            onFindTextFinished: result => {
                page.match = page.search !== "" ? [result.activeMatch, result.numberOfMatches] : null;
                if (page.search !== "" && result.numberOfMatches === 0)
                    page.win.message("warning", "Text not found: " + page.search);
            }
            onContextMenuRequested: request => {
                request.accepted = true;
                page.win.contextMenu(page, request);
            }
            onJavaScriptDialogRequested: request => {
                request.accepted = true;
                page.win.jsDialog(page, request);
            }
            onFileDialogRequested: request => {
                if (request.mode !== FileDialogRequest.FileModeSave)
                    return;
                request.accepted = true;
                page.win.saveDialog(page, request);
            }
            onColorDialogRequested: request => {
                request.accepted = true;
                page.win.colorDialog(page, request);
            }
            onAuthenticationDialogRequested: request => {
                request.accepted = true;
                page.win.authDialog(page, request);
            }
            onCertificateError: error => page.win.certificateError(page, error)
            onPermissionRequested: permission => page.win.permission(page, permission)
            onDesktopMediaRequested: request => page.win.desktopMedia(page, request)
            onTooltipRequested: request => {
                request.accepted = true;
                page.win.tooltip(page, request);
            }
            onRenderProcessTerminated: (status, code) => {
                if (status !== WebEngineView.NormalTerminationStatus)
                    page.win.message("error", "The page crashed (" + code + "), press r to reload");
            }
            onWindowCloseRequested: page.win.closeTab(page.uid)
            onPrintRequested: page.win.commands.run("print", 0)
            onPdfPrintingFinished: (path, ok) => page.win.message(ok ? "info" : "error", ok ? "Saved " + path : "Printing failed")
        }
    }

    onBlankChanged: {
        if (!blank)
            linger.restart();
    }

    Timer {
        id: linger
        interval: 2000
    }

    Loader {
        id: startLoader
        anchors.fill: parent
        active: page.blank || linger.running
        visible: page.blank
        sourceComponent: StartWeb {
            page: startLoader.parent
        }
    }

    function claudeCall(method, params, ok, fail) {
        if (!claudeLoader.item) {
            fail("this tab has no page loaded yet");
            return;
        }
        claudeLoader.item.call(method, params, ok, fail);
    }

    function claudeMessages(clear) {
        return claudeLoader.item ? claudeLoader.item.messages(clear) : [];
    }

    function claudeDetach() {
        if (claudeLoader.item)
            claudeLoader.item.detach();
    }

    Loader {
        id: claudeLoader
        active: page.keepRendering && page.view !== null
        sourceComponent: ClaudeChannel {
            target: page.view
        }
    }
}
