pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var codes: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
    readonly property var names: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var weekdays: ["MO", "TU", "WE", "TH", "FR"]
    readonly property var keys: ["daily", "weekly", "monthly", "yearly", "weekdays"]

    function ordinal(n: int): string {
        return n === -1 ? "last" : ["", "first", "second", "third", "fourth", "fifth"][n] ?? `${n}th`;
    }

    function nthOf(s: double): int {
        const d = new Date(s);
        const n = Math.ceil(d.getDate() / 7);
        return n === 5 ? -1 : n;
    }

    function isLast(s: double): bool {
        const d = new Date(s);
        const next = new Date(s);
        next.setDate(d.getDate() + 7);
        return next.getMonth() !== d.getMonth();
    }

    function dayName(code: string): string {
        return root.names[root.codes.indexOf(code.slice(-2))];
    }

    function parse(line: string): var {
        const rule = {
            freq: "WEEKLY",
            interval: 1,
            byday: [],
            monthday: 0,
            count: 0,
            until: "",
            extra: []
        };
        for (const part of line.replace(/^RRULE:/, "").split(";").filter(p => p)) {
            const [k, v] = part.split("=");
            if (k === "FREQ")
                rule.freq = v;
            else if (k === "INTERVAL")
                rule.interval = Number(v) || 1;
            else if (k === "BYDAY")
                rule.byday = v.split(",");
            else if (k === "BYMONTHDAY")
                rule.monthday = Number(v);
            else if (k === "COUNT")
                rule.count = Number(v);
            else if (k === "UNTIL")
                rule.until = v;
            else
                rule.extra.push(part);
        }
        return rule;
    }

    function build(r): string {
        const parts = [`FREQ=${r.freq}`];
        if (r.interval > 1)
            parts.push(`INTERVAL=${r.interval}`);
        if (r.byday.length)
            parts.push(`BYDAY=${r.byday.join(",")}`);
        if (r.monthday)
            parts.push(`BYMONTHDAY=${r.monthday}`);
        if (r.count)
            parts.push(`COUNT=${r.count}`);
        else if (r.until)
            parts.push(`UNTIL=${r.until}`);
        return "RRULE:" + parts.concat(r.extra ?? []).join(";");
    }

    function preset(key: string, s: double): var {
        const code = root.codes[new Date(s).getDay()];
        const rule = {
            freq: "WEEKLY",
            interval: 1,
            byday: [],
            monthday: 0,
            count: 0,
            until: "",
            extra: []
        };
        switch (key) {
        case "daily":
            rule.freq = "DAILY";
            break;
        case "weekly":
            rule.byday = [code];
            break;
        case "monthly":
            rule.freq = "MONTHLY";
            rule.byday = [`${root.nthOf(s)}${code}`];
            break;
        case "yearly":
            rule.freq = "YEARLY";
            break;
        case "weekdays":
            rule.byday = root.weekdays.slice();
            break;
        }
        return rule;
    }

    function same(a, b): bool {
        return a.freq === b.freq && a.interval === b.interval && a.byday.slice().sort().join() === b.byday.slice().sort().join() && a.monthday === b.monthday && a.count === b.count && a.until === b.until;
    }

    function match(line: string, s: double): string {
        const rule = root.parse(line);
        return root.keys.find(k => root.same(rule, root.preset(k, s))) ?? "custom";
    }

    function untilMs(stamp: string): double {
        const m = stamp.match(/^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})Z)?$/);
        if (!m)
            return NaN;
        if (!m[4])
            return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTime();
        return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
    }

    function untilStamp(day: double, allDay: bool): string {
        if (allDay)
            return Qt.formatDateTime(new Date(day), "yyyyMMdd");
        const d = new Date(day);
        d.setHours(23, 59, 59, 0);
        return d.toISOString().replace(/[-:]/g, "").replace(/\.\d+Z$/, "Z");
    }

    function label(key: string, s: double): string {
        const d = new Date(s);
        switch (key) {
        case "":
            return "Does not repeat";
        case "daily":
            return "Daily";
        case "weekly":
            return `Weekly on ${root.names[d.getDay()]}`;
        case "monthly":
            return `Monthly on the ${root.ordinal(root.nthOf(s))} ${root.names[d.getDay()]}`;
        case "yearly":
            return `Annually on ${Qt.formatDateTime(d, "MMMM d")}`;
        case "weekdays":
            return "Every weekday (Monday to Friday)";
        }
        return "Custom...";
    }

    function describe(r, s: double): string {
        const n = r.interval > 1 ? r.interval : 0;
        const d = new Date(s);
        let text = "";
        if (r.freq === "DAILY") {
            text = n ? `Every ${n} days` : "Daily";
        } else if (r.freq === "WEEKLY") {
            const days = r.byday.length ? r.byday : [root.codes[d.getDay()]];
            const sorted = root.codes.slice(1).concat(["SU"]).filter(c => days.includes(c));
            if (!n && sorted.join() === root.weekdays.join())
                text = "Every weekday (Monday to Friday)";
            else {
                const on = sorted.length === 1 ? root.dayName(sorted[0]) : sorted.map(c => root.dayName(c).slice(0, 3)).join(", ");
                text = n ? `Every ${n} weeks on ${on}` : `Weekly on ${on}`;
            }
        } else if (r.freq === "MONTHLY") {
            const pos = r.byday.length ? r.byday[0].match(/^(-?\d+)?([A-Z]{2})$/) : null;
            const on = pos ? `the ${root.ordinal(Number(pos[1] || 1))} ${root.dayName(pos[2])}` : `day ${r.monthday || d.getDate()}`;
            text = n ? `Every ${n} months on ${on}` : `Monthly on ${on}`;
        } else {
            const on = Qt.formatDateTime(d, "MMMM d");
            text = n ? `Every ${n} years on ${on}` : `Annually on ${on}`;
        }
        if (r.count)
            text += `, ${r.count} times`;
        else if (r.until && !isNaN(root.untilMs(r.until)))
            text += `, until ${Qt.formatDateTime(new Date(root.untilMs(r.until)), "d MMM yyyy")}`;
        return text;
    }
}
