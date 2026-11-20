import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["calc"]
    property var calcLog: []
    property var calcVars: []
    property string calcLast: ""
    property string calcLive: ""
    property string calcLiveFor: ""

    function rows(lv) {
        return root.calcLog.map((c, i) => ({ key: "log:" + i, label: c.text }));
    }

    function typed(lv, q) {
        const text = q.trim();
        return [{ key: "eval", label: root.calcLiveFor === text && root.calcLive ? text + " = " + root.calcLive : text + " = ?", pin: true }];
    }

    function header(lv) {
        return [{ type: "text", label: "name = expr stores a variable, _ is the last result" }];
    }

    function emptyText(lv) {
        return "type an expression";
    }

    function query(lv, text) {
        root.live(text);
    }

    function run(lv, it) {
        if (it.key === "eval")
            return root.keep(PaletteState.query.trim());
        PaletteState.close();
        Quickshell.execDetached(["wl-copy", root.calcLog[parseInt(it.key.slice(4))]?.result ?? ""]);
    }

    function keep(text) {
        if (!text || calcKeep.running)
            return;
        let expr = text.replace(/\b_\b/g, "ans");
        let name = "";
        const m = /^\s*([A-Za-z][A-Za-z0-9_]*)\s*:?=\s*([^=].*)$/.exec(expr);
        if (m) {
            name = m[1];
            expr = m[2];
        }
        calcKeep.text = text;
        calcKeep.name = name;
        calcKeep.command = root.qalc(expr);
        calcKeep.running = true;
    }

    function qalc(expr) {
        const lines = root.calcVars.concat(root.calcLast ? ["ans := " + root.calcLast] : [], [expr]);
        return ["sh", "-c", 'printf "%s\\n" "$@" | qalc -t -f - 2>/dev/null | sed "/^$/d" | tail -n 1', "sh"].concat(lines);
    }

    function live(text) {
        const t = text.trim();
        if (!t)
            return;
        const m = /^\s*([A-Za-z][A-Za-z0-9_]*)\s*:?=\s*([^=].*)$/.exec(t.replace(/\b_\b/g, "ans"));
        const cmd = root.qalc(m ? m[2] : t.replace(/\b_\b/g, "ans"));
        calcPeek.running = false;
        calcPeek.command = ["sh", "-c", 'printf "%s\\n" "$1"; shift; exec "$@"', "sh", t].concat(cmd);
        calcPeek.running = true;
    }

    Process {
        id: calcPeek
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                if (nl < 0)
                    return;
                root.calcLive = text.slice(nl + 1).trim();
                root.calcLiveFor = text.slice(0, nl);
            }
        }
    }

    Process {
        id: calcKeep
        property string text
        property string name
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim();
                if (result) {
                    root.calcLast = result;
                    if (calcKeep.name)
                        root.calcVars = root.calcVars.concat([calcKeep.name + " := " + result]);
                }
                root.calcLog = [{ text: (calcKeep.name || calcKeep.text) + " = " + (result || "?"), result: result }].concat(root.calcLog);
                PaletteState.query = "";
            }
        }
    }
}
