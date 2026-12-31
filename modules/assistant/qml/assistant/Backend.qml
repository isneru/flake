import QtQuick
import Quickshell.Io

Item {
    id: root

    property string phase: ""
    property string error: ""
    readonly property ListModel talk: ListModel {}
    property bool hearing: false
    property var figures: ({})
    property var waiting: []
    property int peek: 0
    property int latest: 0
    property real context: 0
    property real pace: 0
    property var past: []
    property var use: ({})
    property int seconds: 0
    readonly property string clock: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    property real level: 0
    property real loud: 0
    property bool muted: false
    property bool paused: false
    property bool writes: false
    property bool quiet: false
    property bool filming: false
    property string monitor: ""
    property size seen: Qt.size(1568, 980)
    readonly property bool live: engine.running

    signal step(var line)
    signal shape(int n, var op)
    signal timed(int n, real dur)
    signal touched(real x, real y)
    signal shown(real x, real y)
    signal cut
    signal moved

    function open(): void {
        error = "";
        context = 0;
        seconds = 0;
        muted = false;
        phase = "preparar";
        engine.running = true;
    }

    function mute(): void {
        muted = !muted;
        level = 0;
        engine.write(JSON.stringify({ cmd: "mudo", v: muted }) + "\n");
    }

    function silence(): void {
        quiet = !quiet;
        loud = 0;
        engine.write(JSON.stringify({ cmd: "silencio", v: quiet }) + "\n");
    }

    function faster(): void {
        const paces = [0.75, 0.85, 1];
        engine.write(JSON.stringify({ cmd: "ritmo", v: paces[(paces.indexOf(pace) + 1) % paces.length] }) + "\n");
    }

    function resume(id: string): void {
        past = [];
        engine.write(JSON.stringify({ cmd: "retoma", id }) + "\n");
    }

    function shorten(): void {
        engine.write(JSON.stringify({ cmd: "resume" }) + "\n");
    }

    function room(x: real, y: real, w: real, h: real): void {
        if (engine.running)
            engine.write(JSON.stringify({ cmd: "cartao", p: [x, y, w, h] }) + "\n");
    }

    function hear(text: string, final: bool, time: string): void {
        if (hearing && !text)
            talk.remove(0);
        else if (hearing)
            talk.setProperty(0, "now", text);
        else if (text)
            talk.insert(0, { who: "Diogo", before: "", now: text, figure: 0, time: time || Qt.formatTime(new Date(), "HH:mm") });
        hearing = !final && text !== "";
        if (final && text)
            waiting = [];
    }

    // What he is still saying stays last, under whatever Claude adds meanwhile.
    function add(text: string, time: string): void {
        const at = hearing ? 1 : 0;
        const last = talk.count > at ? talk.get(at) : null;
        if (last?.who === "Claude" && !last.figure)
            talk.set(at, { before: (last.before + " " + last.now).trim(), now: text });
        else
            talk.insert(at, { who: "Claude", before: "", now: text, figure: 0, time: time || Qt.formatTime(new Date(), "HH:mm") });
    }

    function hang(id: int): void {
        talk.insert(hearing ? 1 : 0, { who: "Claude", before: "", now: "", figure: id, time: "" });
    }

    function film(): void {
        engine.write(JSON.stringify({ cmd: "grava", v: !filming }) + "\n");
    }

    function tell(text: string): void {
        engine.write(JSON.stringify({ cmd: "escreve", texto: text }) + "\n");
    }

    function writing(on: bool): void {
        if (engine.running)
            engine.write(JSON.stringify({ cmd: "aEscrever", v: on }) + "\n");
    }

    function hush(): void {
        engine.write(JSON.stringify({ cmd: "cala" }) + "\n");
        cut();
    }

    function take(got: var): void {
        switch (got.t) {
        case "nivel":
            level = got.v;
            break;
        case "voz":
            loud = got.v;
            break;
        case "estado":
            paused = got.pausa ?? false;
            phase = got.estado;
            if (got.estado === "pensar")
                error = "";
            if (got.estado === "pensar" || got.estado === "fazer")
                cut();
            break;
        case "passo":
            phase = "falar";
            latest = got.n;
            add(got.diz, "");
            waiting.filter(f => f.n <= got.n).forEach(f => hang(f.id));
            waiting = waiting.filter(f => f.n > got.n);
            step(got);
            break;
        case "forma":
            shape(got.n, got.forma);
            break;
        case "duracao":
            timed(got.n, got.dur);
            break;
        case "toca":
            touched(got.x, got.y);
            break;
        case "ecra":
            monitor = got.monitor;
            seen = Qt.size(got.largura, got.altura);
            break;
        case "mostra":
            shown(got.x, got.y);
            break;
        case "contexto":
            context = got.v;
            break;
        case "uso":
            use = got;
            break;
        case "conversas":
            past = got.lista;
            break;
        case "ritmo":
            pace = got.v;
            break;
        case "mudo":
            muted = got.v;
            writes = false;
            level = 0;
            break;
        case "silencio":
            quiet = got.v;
            break;
        case "grava":
            filming = got.v;
            break;
        case "mudou":
            moved();
            break;
        case "ouvido":
            hear(got.texto, got.final, "");
            break;
        case "figura":
            {
                const known = figures[got.id] !== undefined;
                figures = Object.assign({}, figures, { [got.id]: got.formas });
                if (known)
                    break;
                if (got.n <= latest)
                    hang(got.id);
                else
                    waiting = waiting.concat([{ id: got.id, n: got.n }]);
                break;
            }
        case "historia":
            talk.clear();
            hearing = false;
            peek = 0;
            waiting = [];
            figures = got.figuras.reduce((all, f) => Object.assign(all, { [f.id]: f.formas }), {});
            got.falas.forEach(f => f.figura ? figures[f.figura] && hang(f.figura) : f.quem === "Diogo" ? hear(f.texto, true, f.hora || " ") : add(f.texto, f.hora || " "));
            break;
        case "erro":
            error = got.texto;
            break;
        }
    }

    Timer {
        running: engine.running
        interval: 1000
        repeat: true
        onTriggered: root.seconds++
    }

    Process {
        id: engine
        command: ["assistant-engine"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.take(JSON.parse(line))
        }
        onExited: code => {
            if (!root.error)
                root.error = "The assistant stopped (code " + code + ").";
        }
    }
}
