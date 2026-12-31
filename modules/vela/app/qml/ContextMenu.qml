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
        const view = p.front;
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
            act("Open in new tab", () => win.commands.open(link, "tab", {
                    related: true
                }));
            act("Open in background tab", () => win.commands.open(link, "tab-bg", {
                    related: true
                }));
            act("Open in split view", () => win.splitOpen(link));
            act("Open in new window", () => win.commands.open(link, "window"));
            act("Open in private window", () => win.commands.open(link, "private"));
            act("Copy link", () => Sys.copy(link, false));
            act("Save link", () => view.triggerWebAction(A.DownloadLinkToDisk));
            act("Play in mpv", () => win.commands.run("spawn --userscript qute-mpv", 0, {
                    hintUrl: link
                }));
            sep();
        }
        if (media) {
            const kind = request.mediaType === ContextMenuRequest.MediaTypeImage ? "image" : request.mediaType === ContextMenuRequest.MediaTypeVideo ? "video" : "media";
            act("Open " + kind + " in new tab", () => win.commands.open(media, "tab", {
                    related: true
                }));
            if (kind === "image") {
                act("Copy image", () => view.triggerWebAction(A.CopyImageToClipboard));
                act("Save image", () => view.triggerWebAction(A.DownloadImageToDisk));
            } else {
                act("Save " + kind, () => view.triggerWebAction(A.DownloadMediaToDisk));
                act("Play in mpv", () => win.commands.run("spawn --userscript qute-mpv", 0, {
                        hintUrl: p.url
                    }));
            }
            act("Copy " + kind + " address", () => Sys.copy(media, false));
            sep();
        }
        if (request.isContentEditable) {
            act("Undo", () => view.triggerWebAction(A.Undo));
            act("Redo", () => view.triggerWebAction(A.Redo));
            act("Cut", () => view.triggerWebAction(A.Cut));
            act("Copy", () => view.triggerWebAction(A.Copy));
            act("Paste", () => view.triggerWebAction(A.Paste));
            act("Paste as plain text", () => view.triggerWebAction(A.PasteAndMatchStyle));
            act("Select all", () => view.triggerWebAction(A.SelectAll));
            sep();
        } else if (sel) {
            const short = sel.length > 30 ? sel.slice(0, 29) + "…" : sel;
            act("Copy", () => view.triggerWebAction(A.Copy));
            act("Search for “" + short.replace(/\s+/g, " ") + "”", () => win.commands.open(win.commands.searchUrl + encodeURIComponent(sel), "tab", {
                    related: true
                }));
            sep();
        }
        if (!link && !media && !sel && !request.isContentEditable) {
            if (p.canBack)
                act("Back", () => view.goBack());
            if (p.canForward)
                act("Forward", () => view.goForward());
            act("Reload", () => view.reload());
            if (p.blank) {
                act("Edit start page", () => Sys.edit(Start.index));
                act("Inspect", () => win.browser.devtools(view));
                place(e, request);
                return;
            }
            act(Store.bookmarks[p.url] !== undefined ? "Remove bookmark" : "Bookmark", () => win.commands.run("bookmark-add", 0));
            act("Reader", () => win.reader(p));
            act("Save page", () => view.triggerWebAction(A.SavePage));
            act(p.light ? "Darken this site" : "Keep this site light", () => win.commands.run("darkmode-site", 0));
            if (p.host)
                act("Site settings", () => win.toggleSite());
            act("View source", () => win.commands.run("view-source", 0));
            sep();
        }
        act("Inspect", () => {
            win.browser.devtools(view);
            view.triggerWebAction(A.InspectElement);
        });
        place(e, request);
    }

    function place(e, request) {
        entries = e;
        const w = 260;
        const h = list.implicitHeight + 12;
        card.x = Math.max(4, Math.min(width - w - 4, request.position.x * (page.blank ? 1 : page.zoom) + page.x));
        card.y = Math.max(4, Math.min(height - h - 4, request.position.y * (page.blank ? 1 : page.zoom)));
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
        border.color: Theme.edge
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
