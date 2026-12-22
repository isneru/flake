pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    property var current: null
    property var daily: []
    property var hourly: []
    property var today: []
    property string error: ""
    property double updated: 0

    property var places: []
    property bool searching: false

    property string place: ""
    property real lat: 0
    property real lon: 0

    readonly property bool configured: place !== ""
    readonly property bool ready: current !== null

    readonly property string url: "https://api.open-meteo.com/v1/forecast"
        + "?latitude=" + root.lat
        + "&longitude=" + root.lon
        + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
        + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
        + "&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
        + "&timezone=auto&forecast_days=5"

    readonly property var codes: [
        { from: 0, to: 0, icon: "sun", night: "moon", label: "clear" },
        { from: 1, to: 1, icon: "sun", night: "moon", label: "mainly clear" },
        { from: 2, to: 2, icon: "cloud-sun", night: "cloud-moon", label: "partly cloudy" },
        { from: 3, to: 3, icon: "cloud", label: "overcast" },
        { from: 45, to: 45, icon: "cloud-fog", label: "fog" },
        { from: 48, to: 48, icon: "cloud-fog", label: "fog" },
        { from: 51, to: 57, icon: "cloud-rain", label: "drizzle" },
        { from: 61, to: 67, icon: "cloud-rain", label: "rain" },
        { from: 71, to: 77, icon: "cloud-snow", label: "snow" },
        { from: 80, to: 82, icon: "cloud-rain", label: "showers" },
        { from: 85, to: 86, icon: "cloud-snow", label: "snow showers" },
        { from: 95, to: Infinity, icon: "cloud-lightning", label: "thunderstorm" }
    ]

    function codeInfo(code, day) {
        const c = code === null ? null : codes.find(r => code >= r.from && code <= r.to);
        if (!c)
            return { icon: "cloud", label: "unknown" };
        return { icon: day === 0 && c.night ? c.night : c.icon, label: c.label };
    }

    function hourLabel(t) {
        return Qt.formatDateTime(new Date(t), "HH") + "h";
    }
    function dayLabel(t) {
        return Qt.formatDateTime(new Date(t), "dddd");
    }

    readonly property var info: current ? codeInfo(current.code, current.isDay) : ({ icon: "cloud", label: "" })
    readonly property string temp: current ? Math.round(current.temp) + "°" : ""

    Process {
        id: fetcher
        stdout: StdioCollector { onStreamFinished: root.parse(text) }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) root.error = "could not reach open-meteo"
        }
    }

    function refresh() {
        if (!configured || fetcher.running)
            return;
        error = "";
        fetcher.command = ["curl", "-fsS", "--max-time", "12", url];
        fetcher.running = true;
    }

    function parse(txt) {
        try {
            const j = JSON.parse(txt);
            const c = j.current;
            current = {
                temp: c.temperature_2m,
                feels: c.apparent_temperature,
                humidity: c.relative_humidity_2m,
                wind: c.wind_speed_10m,
                code: c.weather_code,
                isDay: c.is_day
            };

            const d = j.daily;
            daily = d.time.map((t, i) => ({
                date: t,
                code: d.weather_code[i],
                max: d.temperature_2m_max[i],
                min: d.temperature_2m_min[i],
                rain: d.precipitation_probability_max?.[i] ?? 0
            }));

            const h = j.hourly;
            const now = Date.now();
            const day = Qt.formatDateTime(new Date(now), "yyyy-MM-dd");
            today = h.time
                .map((t, i) => ({ time: t, temp: h.temperature_2m[i], rain: h.precipitation_probability?.[i] ?? 0 }))
                .filter(e => e.time.startsWith(day));
            hourly = h.time
                .map((t, i) => ({ time: t, temp: h.temperature_2m[i], code: h.weather_code[i], isDay: h.is_day[i], rain: h.precipitation_probability?.[i] ?? 0 }))
                .filter(e => new Date(e.time).getTime() >= now - 3600000)
                .slice(0, 24);

            updated = Date.now();
            error = "";
        } catch (e) {
            error = "unreadable response";
        }
    }

    Process {
        id: geocoder
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.places = (j.results ?? []).map(r => ({
                        name: r.name,
                        detail: [r.admin1, r.country].filter(x => x).join(", "),
                        lat: r.latitude,
                        lon: r.longitude
                    }));
                } catch (e) {
                    root.places = [];
                }
                root.searching = false;
            }
        }
    }

    function search(q) {
        const query = q.trim();
        if (query.length < 2) {
            places = [];
            searching = false;
            return;
        }
        searching = true;
        geocoder.running = false;
        geocoder.command = ["curl", "-fsS", "--max-time", "10",
            "https://geocoding-api.open-meteo.com/v1/search?count=6&language=en&format=json&name=" + encodeURIComponent(query)];
        geocoder.running = true;
    }

    function pick(p) {
        root.setPlace(p.name + (p.detail ? ", " + p.detail : ""), p.lat, p.lon);
        places = [];
        current = null;
        daily = [];
        hourly = [];
        today = [];
        refresh();
    }

    function forget() {
        root.setPlace("", 0, 0);
        current = null;
        daily = [];
        hourly = [];
        today = [];
        error = "";
    }

    onConfiguredChanged: if (configured) refresh()

    function setPlace(name, la, lo) {
        place = name;
        lat = la;
        lon = lo;
        file.setText(JSON.stringify({ place: name, lat: la, lon: lo }, null, 2));
    }

    FileView {
        id: file
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/weather.json`
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.lat = j.lat ?? 0;
                root.lon = j.lon ?? 0;
                root.place = j.place ?? "";
            } catch (e) {
                root.place = "";
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: root.configured
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
