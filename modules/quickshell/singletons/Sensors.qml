pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int cpu: 0
    property int ram: 0
    property int disk: 0
    property int temp: 0
    property real netDown: 0
    property real netUp: 0
    property var procs: []
    property var history: []

    property string uptime: "—"
    property string hyprland: ""
    property string kernel: ""

    property int watchers: 0
    property int deskWatchers: 0
    property int cpuTemp: 0
    property var igpu: ({ cur: 0, max: 0 })
    property string dgpu: ""
    property string dgpuPath: ""
    property var dgpuStats: null
    property var disks: []
    property int procWatchers: 0

    property var _prevCpu: null
    property var _prevNet: null
    property real _prevT: 0

    onWatchersChanged: {
        if (watchers > 0)
            return;
        history = [];
        _prevCpu = null;
        _prevNet = null;
    }

    Timer {
        interval: 1000
        running: root.watchers > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            memFile.reload();
            netFile.reload();
            thermFile.reload();
            upFile.reload();
            root.history = root.history.slice(-59).concat([{ cpu: root.cpu, ram: root.ram, down: root.netDown, up: root.netUp }]);
            if (root.procWatchers > 0)
                topProc.running = true;
        }
    }

    FileView {
        id: upFile
        path: "/proc/uptime"
        onLoaded: {
            const s = parseFloat(text().split(" ")[0]);
            const h = Math.floor(s / 3600);
            const m = Math.floor(s % 3600 / 60);
            root.uptime = h > 0 ? h + "h " + m + "m" : m + "m";
        }
    }

    Process {
        running: true
        command: Wm.canvas ? ["sh", "-c", "driftwm --version | cut -d' ' -f2"] : ["sh", "-c", "hyprctl version -j | sed -n 's/.*\"version\": *\"\\([^\"]*\\)\".*/\\1/p'"]
        stdout: StdioCollector {
            onStreamFinished: root.hyprland = text.trim()
        }
    }
    Process {
        running: true
        command: ["uname", "-r"]
        stdout: StdioCollector {
            onStreamFinished: root.kernel = text.trim()
        }
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            const l = text().split("\n")[0].split(/\s+/).slice(1).map(Number);
            const idle = l[3] + l[4];
            const total = l.reduce((a, b) => a + b, 0);
            if (root._prevCpu) {
                const dt = total - root._prevCpu.total;
                const di = idle - root._prevCpu.idle;
                if (dt > 0)
                    root.cpu = Math.round(100 * (1 - di / dt));
            }
            root._prevCpu = { total: total, idle: idle };
        }
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            const m = {};
            for (const line of text().split("\n")) {
                const p = line.split(":");
                if (p.length === 2)
                    m[p[0]] = parseInt(p[1]);
            }
            if (m.MemTotal)
                root.ram = Math.round(100 * (1 - m.MemAvailable / m.MemTotal));
        }
    }

    FileView {
        id: netFile
        path: "/proc/net/dev"
        onLoaded: {
            let rx = 0, tx = 0;
            for (const line of text().split("\n")) {
                const p = line.trim().split(/\s+/);
                if (p.length < 10 || p[0].startsWith("lo"))
                    continue;
                rx += parseInt(p[1]) || 0;
                tx += parseInt(p[9]) || 0;
            }
            const now = Date.now() / 1000;
            if (root._prevNet) {
                const dt = Math.max(0.2, now - root._prevT);
                root.netDown = Math.max(0, (rx - root._prevNet.rx) / dt / 1048576);
                root.netUp = Math.max(0, (tx - root._prevNet.tx) / dt / 1048576);
            }
            root._prevNet = { rx: rx, tx: tx };
            root._prevT = now;
        }
    }

    FileView {
        id: thermFile
        path: "/sys/class/thermal/thermal_zone0/temp"
        onLoaded: root.temp = Math.round(parseInt(text()) / 1000)
    }

    Process {
        id: topProc
        command: ["ps", "-eo", "pid=,ppid=,pcpu=,rss=,args="]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = text.split("\n").map(l => l.trim().match(/^(\d+)\s+(\d+)\s+([\d.]+)\s+(\d+)\s+(.*)$/)).filter(m => m)
                    .map(m => ({ pid: +m[1], ppid: +m[2], cpu: +m[3], rss: +m[4], args: m[5].split(/\s+/) }));
                const byPid = {};
                for (const r of rows)
                    byPid[r.pid] = r;
                const apps = {};
                for (const r of rows) {
                    if (r.args[0] === "ps")
                        continue;
                    const name = root.procName(r, byPid);
                    const a = apps[name] || (apps[name] = { name: name, cpu: 0, rss: 0 });
                    a.cpu += r.cpu;
                    a.rss += r.rss;
                }
                root.procs = Object.values(apps).sort((a, b) => b.cpu - a.cpu).slice(0, 5)
                    .map(a => ({ name: a.name, cpu: a.cpu.toFixed(1), mem: Math.round(a.rss / 1024) }));
            }
        }
    }

    function exeName(args) {
        const base = a => (a ?? "").split("/").pop();
        let name = base(args[0]);
        if (/^(python3?(\.\d+)?|bash|sh|node|perl)$/.test(name) && args[1] && !args[1].startsWith("-"))
            name = base(args[1]).replace(/\.(py|sh|js|pl)$/, "");
        return name.replace(/^\./, "").replace(/-wrapped$/, "");
    }

    function procName(r, byPid) {
        let top = r;
        for (let i = 0; i < 8; i++) {
            const parent = byPid[top.ppid];
            const name = root.exeName(top.args);
            if (!parent || !(name === "QtWebEngineProcess" || root.exeName(parent.args) === name))
                break;
            top = parent;
        }
        return Menu.short(Apps.classFor(top.pid)) || root.exeName(top.args);
    }

    Process {
        id: dfProc
        running: true
        command: ["sh", "-c", "df --output=pcent / | tail -1 | tr -dc '0-9'"]
        stdout: StdioCollector {
            onStreamFinished: root.disk = parseInt(text) || 0
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: dfProc.running = true
    }

    Timer {
        interval: 2000
        running: root.deskWatchers > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: deskProc.running = true
    }

    Process {
        id: deskProc
        command: ["sh", "-c", 'for h in /sys/class/hwmon/hwmon*; do [ "$(cat "$h/name" 2>/dev/null)" = coretemp ] && echo "cputemp $(cat "$h/temp1_input")"; done; '
            + 'for g in /sys/bus/pci/devices/*; do [ "$(cat "$g/vendor")" = 0x10de ] && case "$(cat "$g/class")" in 0x03*) echo "dgpu $(cat "$g/power/runtime_status") $g" ;; esac; done; '
            + 'for c in /sys/class/drm/card*/gt_act_freq_mhz; do [ -e "$c" ] && echo "igpu $(cat "$c") $(cat "${c%/*}/gt_max_freq_mhz")" && break; done; '
            + 'df -B1 --output=target,size,used -x tmpfs -x devtmpfs -x efivarfs -x overlay 2>/dev/null | tail -n +2 | grep -v " */boot" | sed "s/^/disk /"']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                const get = k => lines.find(l => l.startsWith(k + " "))?.slice(k.length + 1) ?? "";
                root.cpuTemp = Math.round(parseInt(get("cputemp")) / 1000) || 0;
                const g = get("igpu").split(" ");
                root.igpu = { cur: parseInt(g[0]) || 0, max: parseInt(g[1]) || 0 };
                const d = get("dgpu").split(" ");
                root.dgpu = d[0] ?? "";
                root.dgpuPath = d[1] ?? "";
                root.disks = lines.filter(l => l.startsWith("disk ")).map(l => {
                    const f = l.slice(5).trim().split(/\s+/);
                    return { mount: f[0], size: parseFloat(f[1]), used: parseFloat(f[2]) };
                });
                if (root.dgpu !== "active")
                    root.dgpuStats = null;
            }
        }
    }

    Timer {
        interval: 10000
        running: root.deskWatchers > 0 && root.dgpu === "active"
        repeat: true
        triggeredOnStart: true
        onTriggered: nvidiaProc.running = true
    }

    Process {
        id: nvidiaProc
        command: ["sh", "-c", '[ "$(cat "$1/power/runtime_status")" = active ] && exec nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits', "sh", root.dgpuPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(/,\s*/);
                root.dgpuStats = f.length === 2 && root.dgpu === "active" ? { util: parseInt(f[0]), temp: parseInt(f[1]) } : null;
            }
        }
    }
}
