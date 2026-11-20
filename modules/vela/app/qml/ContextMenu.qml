import QtQuick
import QtWebEngine
import Vela.Core

Item {
    id: root

    required property var win
    property var entries: []
    property bool shown: false
    property real t: shown ? 1 : 0
    property var page: null

    visible: t > 0
    z: 30

    Behavior on t {
        NumberAnimation {
            duration: root.shown ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    function show(p, request) {
        page = p;
        const view = p.view;
        const A = WebEngineView;
        const link = request.linkUrl.toString();
        const media = request.mediaUrl.toString();
        const sel = request.selectedText;
        const e = [];
        const act = (label, fn) => e.push({
                label: label,
                run: fn
            });
        const sep = () => {
            if (e.length && !e[e.length - 1].sep)
                e.push({
                    sep: true
                });
        };
        if (link) {
            act("open in new tab", () => win.commands.open(link, "tab", {
                    related: true
                }));
            act("open in background tab", () => win.commands.open(link, "tab-bg", {
                    related: true
                }));
            act("open in split view", () => win.splitOpen(link));
            act("open in new window", () => win.commands.open(link, "window"));
            act("open in private window", () => win.commands.open(link, "private"));
            act("copy link", () => Sys.copy(link, false));
            act("save link", () => view.triggerWebAction(A.DownloadLinkToDisk));
            act("play in mpv", () => win.commands.run("spawn --userscript qute-mpv", 0, {
                    hintUrl: link
                }));
            sep();
        }
        if (media) {
            const kind = request.mediaType === ContextMenuRequest.MediaTypeImage ? "image" : request.mediaType === ContextMenuRequest.MediaTypeVideo ? "video" : "media";
            act("open " + kind + " in new tab", () => win.commands.open(media, "tab", {
                    related: true
                }));
            if (kind === "image") {
                act("copy image", () => view.triggerWebAction(A.CopyImageToClipboard));
                act("save image", () => view.triggerWebAction(A.DownloadImageToDisk));
            } else {
                act("save " + kind, () => view.triggerWebAction(A.DownloadMediaToDisk));
                act("play in mpv", () => win.commands.run("spawn --userscript qute-mpv", 0, {
                        hintUrl: p.url
                    }));
            }
            act("copy " + kind + " address", () => Sys.copy(media, false));
            sep();
        }
        if (request.isContentEditable) {
            act("undo", () => view.triggerWebAction(A.Undo));
            act("redo", () => view.triggerWebAction(A.Redo));
            act("cut", () => view.triggerWebAction(A.Cut));
            act("copy", () => view.triggerWebAction(A.Copy));
            act("paste", () => view.triggerWebAction(A.Paste));
            act("paste as plain text", () => view.triggerWebAction(A.PasteAndMatchStyle));
            act("select all", () => view.triggerWebAction(A.SelectAll));
            sep();
        } else if (sel) {
            const short = sel.length > 30 ? sel.slice(0, 29) + "…" : sel;
            act("copy", () => view.triggerWebAction(A.Copy));
            act("search for “" + short.replace(/\s+/g, " ") + "”", () => win.commands.open(win.commands.searchUrl + encodeURIComponent(sel), "tab", {
                    related: true
                }));
            sep();
        }
        if (!link && !media && !sel && !request.isContentEditable) {
            if (p.canBack)
                act("back", () => view.goBack());
            if (p.canForward)
                act("forward", () => view.goForward());
            act("reload", () => view.reload());
            act(Store.bookmarks[p.url] !== undefined ? "remove bookmark" : "bookmark", () => win.commands.run("bookmark-add", 0));
            act("reader", () => win.reader(p));
            act("save page", () => view.triggerWebAction(A.SavePage));
            act(p.light ? "darken this site" : "keep this site light", () => win.commands.run("darkmode-site", 0));
            act("view source", () => win.commands.run("view-source", 0));
            sep();
        }
        act("inspect", () => {
            win.browser.devtools(view);
            view.triggerWebAction(A.InspectElement);
        });
        entries = e;
        const w = 260;
        const h = list.implicitHeight + 12;
        card.x = Math.max(4, Math.min(width - w - 4, request.position.x * p.zoom + p.x));
        card.y = Math.max(4, Math.min(height - h - 4, request.position.y * p.zoom));
        shown = true;
    }

    function hide() {
        shown = false;
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.shown
        acceptedButtons: Qt.AllButtons
        onPressed: root.hide()
        onWheel: root.hide()
    }

    Rectangle {
        id: card

        width: 260
        height: list.implicitHeight + 12
        radius: Theme.radius - 2
        color: Theme.bgDim
        border.width: 1
        border.color: Theme.border
        opacity: root.t
        transform: Translate {
            y: Math.round((1 - root.t) * -Motion.shift / 2)
        }

        Column {
            id: list
            x: 6
            y: 6
            width: parent.width - 12

            Repeater {
                model: root.entries

                Item {
                    id: entry

                    required property var modelData

                    width: list.width
                    height: modelData.sep ? 9 : Theme.sizeSmall + 14

                    Rectangle {
                        visible: entry.modelData.sep === true
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 1
                        color: Theme.border
                    }

                    Rectangle {
                        visible: !entry.modelData.sep
                        anchors.fill: parent
                        radius: Theme.radius - 4
                        color: entryMouse.containsMouse ? Theme.bgAlt : "transparent"

                        Text {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 20
                            elide: Text.ElideRight
                            text: entry.modelData.label || ""
                            color: entryMouse.containsMouse ? Theme.fg : Theme.fgDim
                            font.family: Theme.sans
                            font.pixelSize: Theme.sizeSmall
                        }

                        MouseArea {
                            id: entryMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !entry.modelData.sep
                            onClicked: {
                                root.hide();
                                entry.modelData.run();
                            }
                        }
                    }
                }
            }
        }
    }
}
