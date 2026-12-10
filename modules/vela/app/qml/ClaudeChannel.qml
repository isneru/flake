import QtQuick
import QtWebEngine

Item {
    id: channel

    required property WebEngineView target
    property int seq: 0
    property var waiting: ({})
    property var queue: []
    property var log: []
    property bool listening: false
    property bool attached: false

    readonly property string hook: `(() => {
  const host = window.DevToolsHost;
  if (!host) return;
  const send = host.sendMessageToEmbedder.bind(host);
  host.sendMessageToEmbedder = () => {};
  const inbox = [];
  let chunks = "";
  const put = m => {
    inbox.push(m);
    if (inbox.length > 3000) inbox.splice(0, inbox.length - 3000);
  };
  Object.defineProperty(window, "DevToolsAPI", {
    value: {
      dispatchMessage: put,
      dispatchMessageChunk: (m, size) => {
        if (size) chunks = "";
        chunks += m;
        try { JSON.parse(chunks); } catch (e) { return; }
        put(chunks);
        chunks = "";
      },
      embedderMessageAck: () => {}
    },
    writable: false,
    configurable: false
  });
  Object.defineProperty(window, "__velaClaude", {
    value: {
      send: list => {
        for (const m of list)
          send(JSON.stringify({ id: 0, method: "dispatchProtocolMessage", params: [m] }));
        return true;
      },
      take: () => inbox.splice(0)
    },
    writable: false,
    configurable: false
  });
})();`

    function call(method, params, ok, fail) {
        queue.push({
            id: ++seq,
            method: method,
            params: params || {},
            ok: ok,
            fail: fail,
            at: Date.now()
        });
        pump.start();
    }

    function detach() {
        pump.stop();
        if (attached && target && target.devToolsView === front)
            target.devToolsView = null;
        attached = false;
    }

    function messages(clear) {
        const out = log.slice();
        if (clear)
            log = [];
        return out;
    }

    function note(line) {
        log.push(line);
        if (log.length > 500)
            log.splice(0, log.length - 500);
    }

    function event(msg) {
        const p = msg.params || {};
        if (msg.method === "Runtime.consoleAPICalled")
            note("[" + p.type + "] " + (p.args || []).map(a => a.value !== undefined ? String(a.value) : (a.description || a.type)).join(" "));
        else if (msg.method === "Runtime.exceptionThrown") {
            const d = p.exceptionDetails || {};
            note("[exception] " + ((d.exception && d.exception.description) || d.text));
        } else if (msg.method === "Log.entryAdded") {
            const e = p.entry || {};
            note(("[" + e.level + "] " + e.text + " " + (e.url || "")).trim());
        }
    }

    function tick() {
        const now = Date.now();
        if (queue.length) {
            const batch = queue;
            queue = [];
            for (const e of batch)
                waiting[e.id] = e;
            const text = JSON.stringify(batch.map(e => JSON.stringify({
                id: e.id,
                method: e.method,
                params: e.params
            })));
            front.runJavaScript("window.__velaClaude ? window.__velaClaude.send(" + text + ") : false", sent => {
                if (sent === true) {
                    if (!listening) {
                        listening = true;
                        call("Runtime.enable", {}, () => {}, () => {});
                        call("Log.enable", {}, () => {}, () => {});
                    }
                    return;
                }
                for (const e of batch) {
                    delete waiting[e.id];
                    if (Date.now() - e.at > 10000)
                        e.fail("the DevTools channel for this tab did not start");
                    else
                        queue.push(e);
                }
                pump.start();
            });
        }
        front.runJavaScript("window.__velaClaude ? window.__velaClaude.take() : []", list => {
            for (const raw of list || []) {
                let msg;
                try {
                    msg = JSON.parse(raw);
                } catch (e) {
                    continue;
                }
                const w = msg.id !== undefined ? waiting[msg.id] : undefined;
                if (w) {
                    delete waiting[msg.id];
                    if (msg.error)
                        w.fail(w.method + ": " + msg.error.message);
                    else
                        w.ok(msg.result);
                } else if (msg.method) {
                    event(msg);
                }
            }
        });
        for (const id in waiting) {
            if (now - waiting[id].at > 30000) {
                const w = waiting[id];
                delete waiting[id];
                w.fail(w.method + " timed out");
            }
        }
        if (!queue.length && Object.keys(waiting).length === 0)
            pump.stop();
    }

    Timer {
        id: pump
        interval: 15
        repeat: true
        onTriggered: channel.tick()
    }

    WebEngineView {
        id: front

        width: 1
        height: 1
        visible: false
        profile: channel.target.profile

        Component.onCompleted: {
            const s = WebEngine.script();
            s.name = "vela:claude-channel";
            s.worldId = WebEngineScript.MainWorld;
            s.injectionPoint = WebEngineScript.DocumentCreation;
            s.runOnSubframes = false;
            s.sourceCode = channel.hook;
            userScripts.insert(s);
            channel.target.devToolsView = front;
            channel.attached = true;
        }
    }

    Component.onDestruction: {
        detach();
        for (const id in waiting)
            waiting[id].fail("the tab left the claude group");
        for (const e of queue)
            e.fail("the tab left the claude group");
    }
}
