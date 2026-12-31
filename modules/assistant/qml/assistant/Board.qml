import QtQuick

Item {
    id: root

    property bool paused: false
    property size area: Qt.size(1200, 640)
    property bool halo: false
    property bool still: false
    property var shown: []
    property bool ready: false
    property var wants: op => true
    readonly property bool empty: shapes.length === 0
    signal pointed(real x, real y)
    onShownChanged: if (ready)
        hang()
    Component.onCompleted: {
        ready = true;
        hang();
    }
    property var step: null
    property real elapsed: 0
    property int cleared: 0
    property var held: ({})
    property var due: []
    property var shapes: []
    property var boxes: ({})

    function hang(): void {
        shapes.forEach(s => s.destroy());
        shapes = [];
        shown.forEach(draw);
    }

    function begin(next: var): void {
        flush();
        step = next;
        elapsed = 0;
        if (next.limpa)
            clear(next.limpa === true ? null : next.limpa);
        const waiting = held[next.n] ?? [];
        delete held[next.n];
        waiting.forEach(schedule);
    }

    function take(n: int, op: var): void {
        if (!op.t || (op.t !== "liga" && !Array.isArray(op.p)) || !wants(op))
            return;
        if (step && n === step.n)
            schedule(op);
        else if (!step || n > step.n)
            held[n] = (held[n] ?? []).concat([op]);
        else if (n >= cleared)
            draw(op);
    }

    function schedule(op: var): void {
        const word = String(op.em ?? "").toLowerCase().replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        const said = step.diz.toLowerCase();
        const whole = word ? said.search(new RegExp("(^|[^0-9a-zà-ÿ])" + word)) : -1;
        const at = whole >= 0 || !word ? whole : said.search(new RegExp(word));
        const lead = op.onde !== "ecra" ? 0 : op.t === "aponta" ? 0.45 : 0.25;
        due = due.concat({ op, lead, share: Math.max(0, at) / said.length, wait: at < 0 ? 0.12 * due.length : 0 });
    }

    function stretch(n: int, dur: real): void {
        if (step && step.n === n)
            step = Object.assign({}, step, { dur });
    }

    function flush(): void {
        due.forEach(d => draw(d.op));
        due = [];
    }

    function drop(): void {
        due = [];
        held = ({});
    }

    function draw(op: var): void {
        if (op.t === "aponta") {
            point(op.p[0], op.p[1]);
            return;
        }
        const made = stroke.createObject(stage, { op });
        if (made)
            shapes = shapes.concat([made]);
    }

    function point(x: real, y: real): void {
        pointed(x * stage.scale, y * stage.scale);
    }

    function clear(ids: var): void {
        const out = ids ? shapes.filter(s => ids.includes(s.op.id)) : shapes;
        if (!ids)
            cleared = step ? step.n : 0;
        shapes = ids ? shapes.filter(s => !out.includes(s)) : [];
        out.forEach(s => s.erase());
    }

    FrameAnimation {
        running: !root.paused && root.step !== null && root.due.length > 0
        onTriggered: {
            root.elapsed += frameTime;
            const ripe = d => d.share * root.step.dur + d.wait - d.lead <= root.elapsed;
            const now = root.due.filter(ripe);
            if (!now.length)
                return;
            root.due = root.due.filter(d => !ripe(d));
            now.forEach(d => root.draw(d.op));
        }
    }

    Component {
        id: stroke
        Stroke {
            id: made
            area: root.area
            halo: root.halo
            still: root.still
            boxes: root.boxes
            onPlaced: where => root.boxes = Object.assign({}, root.boxes, { [made.op.id]: where })
        }
    }

    Item {
        id: stage
        width: root.area.width
        height: root.area.height
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)
    }
}
