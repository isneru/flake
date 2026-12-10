import json
import re
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

import tomllib

ROOT = "/data/local/tmp/themepark"
PKG = "com.samsung.android.themedesigner"
VERSION = "1.1.02.2"
KINDS = {
    "panel": (
        "overlay_quickstar",
        "overlay_quickpanel_save.json2",
        [
            (["4-1-2"], "panel"),
            (["4-22-1"], "fg"),
            (["4-4-1"], "bgAlt"),
            (["4-22-20"], "border"),
            (["4-2-3", "4-8-8", "4-14-2"], "accent"),
            (["4-2-1"], "bgDim"),
            (["4-2-4"], "border"),
            (["4-2-2"], "fg"),
            (["4-8-5"], "accent"),
            (["4-2-6"], "bgAlt"),
        ],
    ),
    "keyboard": (
        "overlay_honeyboard",
        "overlay_honeyboard_save.json2",
        [
            (
                ["75-1-1", "75-21-1", "75-11-1", "75-11-7", "75-11-3", "75-13-2"],
                "bgDim",
            ),
            (["75-2-2"], "bgAlt"),
            (["75-2-3"], "border"),
            (["75-3-2", "75-3-4", "75-3-8", "75-3-9", "75-13-12"], "fg"),
            (["75-4-1", "75-4-2"], "fg"),
            (["75-2-4", "75-5-1", "75-4-3", "75-5-5", "75-12-3", "75-17-6"], "accent"),
            (["75-5-3", "75-5-8", "75-5-6", "75-5-7"], "bgDim"),
            (["75-11-2"], "fgDim"),
        ],
    ),
    "volume": (
        "overlay_volumestar",
        "overlay_volumestar_save.json2",
        [
            (["2001-4"], "panel"),
            (["2001-5"], "fg"),
            (["2001-1"], "accent"),
            (["2001-2"], "fg"),
            (["2001-3"], "border"),
            (["2001-6"], "warning"),
        ],
    ),
}
ROLES = {
    0: "accent",
    3: "bgAlt",
    4: "bgAlt",
    5: "bgDim",
    6: "error",
    7: "bgDim",
    10: "fg",
    11: "fg",
    12: "fg",
    14: "accent",
}


def argb(hexes, key):
    v = hexes[key]
    return "#" + (v if len(v) == 8 else "FF" + v)


def palette(hexes):
    swatch = {"a": [0] * 15}
    for i, key in ROLES.items():
        swatch["a"][i] = int(argb(hexes, key)[1:], 16) - (1 << 32)
    return {"a": [0.0, 0.0, 0.0], "b": swatch, "c": 0, "d": [swatch]}


def save(hexes, points):
    items = [
        {"theme": argb(hexes, key), "uid": uid, "opacity": 100}
        for uids, key in points
        for uid in uids
    ]
    fields = {
        "serializerVersion": 4,
        "themeParkVersion": "1.1.02.02",
        "oneUIVersion": 90000,
        "lightMode": False,
        "savedTime": int(time.time() * 1000),
        "CopyRightInfoHolder": {},
        "ThemeManageronWallPaperColor": 0,
        "ThemeManagerappIconAddColor": None,
        "ThemeManagerappIconMultColor": None,
        "ThemeManagerappIconSaturation": 100,
        "ThemeManagerlightTheme": palette(hexes),
        "ThemeManagerdarkTheme": palette(hexes),
        "ThemeManagermode": False,
        "ThemeManageruris": {},
        "TemplateManagerlightOverride": items,
        "TemplateManagerdarkOverride": items,
        "TemplateManageroverride": False,
    }
    return json.dumps({k: json.dumps(v) for k, v in fields.items()})


def colours(path):
    colors = tomllib.loads(path.read_text())["colors"]
    hexes = {k: v.lstrip("#").upper() for k, v in colors.items()}
    hexes["panel"] = "E6" + hexes["bgDim"]
    r, g, b = (int(hexes["bgDim"][i : i + 2], 16) for i in (0, 2, 4))
    return hexes, r * 299 + g * 587 + b * 114 > 128000


def ink(hexes):
    ink, dim, paper = hexes["fg"], hexes["fgDim"], hexes["bgDim"]
    return {**hexes, "panel": "E6" + ink, "bgAlt": dim, "border": ink, "fg": paper}


def adb(*args):
    subprocess.run(["adb", *args], check=True, stdout=subprocess.DEVNULL)


def main():
    themes = Path(sys.argv[1])
    names = sys.argv[2:] or sorted(p.stem for p in themes.glob("*.toml"))
    with tempfile.TemporaryDirectory() as tmp:
        for theme in names:
            hexes, light = colours(themes / f"{theme}.toml")
            name = re.sub(r"[^a-z0-9]", "", theme)
            for kind, (folder, file, points) in KINDS.items():
                target = Path(tmp, folder, "saved", name)
                target.mkdir(parents=True)
                with zipfile.ZipFile(target / "save_data.zip", "w") as z:
                    z.writestr(
                        file,
                        save(
                            ink(hexes) if light and kind == "panel" else hexes, points
                        ),
                    )
        adb("shell", "mkdir", "-p", ROOT)
        adb("push", f"{tmp}/.", ROOT)
        adb("shell", "chmod", "-R", "a+rX", ROOT)
    print(f"pushed {len(names)} themes to {ROOT}")
    info = subprocess.run(
        ["adb", "shell", "dumpsys", "package", PKG],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    version = re.search(r"versionName=(\S+)", info)
    if not version or version.group(1) != VERSION:
        found = version.group(1) if version else "none"
        print(
            f"warning: Theme Park is {found}, the format was read from {VERSION}; "
            "if the phone stops following the theme, check that the format still applies",
            file=sys.stderr,
        )


main()
