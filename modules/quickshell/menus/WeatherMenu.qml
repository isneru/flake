import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["weather", "places"]
    readonly property var targets: ["weather"]
    readonly property var width: ({ weather: 1000 })
    readonly property var visual: ({ weather: "WeatherView" })

    function rows(lv) {
        if (lv.key === "weather") {
            const list = [["refresh", "refresh now"],
                ["place", "change the location" + (Weather.place ? ` (${Menu.line(Weather.place)})` : ""), { menu: "input", title: "city", args: { target: "weather" } }]];
            if (Weather.configured)
                list.push(["forget", "forget the location"]);
            return Menu.rows(list);
        }
        if (Weather.searching)
            return PaletteSources.info(`Looking for ${Menu.name(lv.q)}.`);
        if (!Weather.places.length)
            return PaletteSources.info(`Found no place called ${Menu.name(lv.q)}.`);
        return Menu.rows(Weather.places.map((p, i) => [String(i), Menu.line(p.name + (p.detail ? ", " + p.detail : ""))]));
    }

    function run(lv, it) {
        if (lv.key === "places") {
            PaletteState.close();
            const p = Weather.places[parseInt(it.key)];
            if (p)
                Weather.pick(p);
            return;
        }
        if (it.key === "refresh")
            Weather.refresh();
        else if (it.key === "forget")
            Weather.forget();
    }

    function submit(lv, text) {
        Weather.search(text);
        PaletteState.back();
        PaletteState.push({ key: "places", title: "place", q: text });
    }
}
