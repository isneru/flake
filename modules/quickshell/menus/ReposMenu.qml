import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["repos"]
    readonly property var width: ({ repos: 1200 })
    property var repos: []

    function rows(lv) {
        const names = root.repos.map(r => r.path.split("/").pop());
        const longest = list => Math.max(0, ...list.map(t => t.length));
        const column = (tint, of) => {
            const texts = root.repos.map(of);
            return { tint: tint, chars: longest(texts), texts: texts };
        };
        const columns = [column("named", root.branch), column("warning", r => r.changed ? r.changed + " changed" : ""),
            column("success", r => r.ahead ? r.ahead + " to push" : ""), column("error", r => r.behind ? r.behind + " to pull" : "")].filter(c => c.chars > 0);
        return root.repos.map((r, i) => ({ key: r.path, tint: { right: "number" }, label: names[i], column: longest(names),
            cells: columns.map(c => ({ text: c.texts[i], chars: c.chars, tint: c.tint, count: c.tint !== "named" })),
            detail: r.git ? r.subject || "no commits yet" : "not a git repository", right: root.ago(r.active) }));
    }

    function parse(line) {
        const [path, git, branch, changed, ahead, behind, active, ...subject] = line.split("\t");
        return { path: path, git: git === "1", branch: branch, changed: +changed, ahead: +ahead, behind: +behind, active: +active, subject: subject.join(" ") };
    }

    function ago(sec) {
        if (!sec)
            return "";
        const min = Math.max(0, Date.now() / 60000 - sec / 60);
        const unit = [[525600, "year"], [43200, "month"], [10080, "week"], [1440, "day"], [60, "hour"], [1, "minute"]].find(u => min >= u[0]);
        if (!unit)
            return "just now";
        const n = Math.floor(min / unit[0]);
        return n + " " + unit[1] + (n === 1 ? "" : "s") + " ago";
    }

    function branch(r) {
        if (!r.git)
            return "";
        return r.branch === "(detached)" ? "detached" : r.branch.length > 24 ? r.branch.slice(0, 23) + "…" : r.branch;
    }

    function busy(lv) {
        return reposProc.running;
    }

    function enter(lv) {
        reposProc.running = true;
    }

    function run(lv, it) {
        PaletteState.close();
        Menu.spawn(["emacs", it.key]);
    }

    Process {
        id: reposProc
        command: ["sh", "-c", 'newest() { sort -rn | head -n 1 | cut -d. -f1; }; '
            + 'find -L "$HOME/repos" -maxdepth 1 -mindepth 1 -type d ! -name ".*" 2>/dev/null | sort | while IFS= read -r d; do cd "$d" || continue; '
            + 'if [ ! -e .git ]; then at=$(find . \\( -name node_modules -o -name ".?*" \\) -prune -o -type f -printf "%T@\\n" 2>/dev/null | newest); '
            + 'printf "%s\\t0\\t\\t0\\t0\\t0\\t%s\\t\\n" "$d" "$at"; continue; fi; '
            + 'st=$(git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null | awk \'/^# branch.head/ { b = $3 } /^# branch.ab/ { a = $3 + 0; h = -$4 } !/^#/ { n++ } '
            + 'END { printf "%s\\t%d\\t%d\\t%d", b, n, a, h }\'); '
            + 'at=$({ stat -c %Y "$(git rev-parse --git-path logs/HEAD)"; { git ls-files -moz --exclude-standard; git diff --cached --name-only -z; } | xargs -0r stat -c %Y --; } 2>/dev/null | newest); '
            + 'printf "%s\\t1\\t%s\\t%s\\t%s\\n" "$d" "$st" "$at" "$(git log -1 --format=%s 2>/dev/null)"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const top = PaletteState.level.key === "repos" && PaletteState.sel === 0;
                root.repos = text.split("\n").filter(l => l).map(root.parse).sort((a, b) => b.active - a.active);
                if (top)
                    PaletteState.sel = 0;
            }
        }
    }
}
