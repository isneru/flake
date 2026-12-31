import os
from pathlib import Path


def _xdg(var, default):
    return Path(os.environ.get(var) or Path.home() / default)


ROOT = Path(__file__).resolve().parent.parent
QML = ROOT / "qml"
JS = ROOT / "js"

DATA_HOME = _xdg("XDG_DATA_HOME", ".local/share")
STATE_HOME = _xdg("XDG_STATE_HOME", ".local/state")
CONFIG_HOME = _xdg("XDG_CONFIG_HOME", ".config")

DATA = DATA_HOME / "vela"
CACHE = _xdg("XDG_CACHE_HOME", ".cache") / "vela"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "vela"
GREASEMONKEY = DATA / "greasemonkey"
USERSCRIPTS = DATA / "userscripts"
SCRIPTLETS = {
    "MAIN": DATA / "scriptlets-main.js",
    "ISOLATED": DATA / "scriptlets-isolated.js",
}

THEME = DATA_HOME / "theme-engine" / "bare-colors.json"
SHELL_STATE = STATE_HOME / "quickshell"
LOOK = SHELL_STATE / "look"
AGENDA = SHELL_STATE / "agenda.json"
STATUS = SHELL_STATE / "vela.json"
DOWNLOADS = SHELL_STATE / "vela-downloads.json"

QUTE_DATA = DATA_HOME / "qutebrowser"
QUTE_CONFIG = CONFIG_HOME / "qutebrowser"


def ensure():
    for d in (DATA, CACHE, RUNTIME, GREASEMONKEY):
        d.mkdir(parents=True, exist_ok=True)
    RUNTIME.chmod(0o700)
