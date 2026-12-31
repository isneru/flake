#!/usr/bin/env python3
import json
import os
import re
import sys
import time
from pathlib import Path

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

TEL = "org.pipewire.Telephony"
TEL_PATH = "/org/pipewire/Telephony"
AG = "org.pipewire.Telephony.AudioGateway1"
CALL = "org.pipewire.Telephony.Call1"
OBJECTS = "org.freedesktop.DBus.ObjectManager"
PROPS = "org.freedesktop.DBus.Properties"
OBEX = "org.bluez.obex"
HANDSFREE_AG = "0000111f-0000-1000-8000-00805f9b34fb"
CACHE = (
    Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    / "phone-contacts.json"
)
CONTACTS_AGE = 7 * 24 * 3600
ON_CALL = Path(os.environ["XDG_RUNTIME_DIR"]) / "phone-call/state"


def on_call(active):
    ON_CALL.parent.mkdir(exist_ok=True)
    with ON_CALL.open("w") as handle:
        handle.write(str(int(active)))


def contacts_due():
    try:
        return time.time() - CACHE.stat().st_mtime > CONTACTS_AGE
    except OSError:
        return True


def emit(**message):
    print(json.dumps(message), flush=True)


def log(*words):
    print(*words, file=sys.stderr, flush=True)


def digits(number):
    return re.sub(r"[^0-9+*#]", "", str(number))


def parse_vcards(text):
    """The {name, number, kind} entries of a vCard file, one per phone number."""
    text = re.sub(r"\r?\n[ \t]", "", text)
    found = {}
    name, numbers = "", []
    for line in text.splitlines():
        head, _, value = line.partition(":")
        key, *params = head.upper().split(";")
        key = key.rpartition(".")[2]
        if key == "BEGIN":
            name, numbers = "", []
        elif key == "FN":
            name = re.sub(r"\\(.)", r"\1", value).strip()
        elif key == "TEL" and digits(value):
            kinds = re.findall(r"CELL|HOME|WORK", ";".join(params))
            kind = {"CELL": "mobile"}.get(kinds[0], kinds[0].lower()) if kinds else ""
            numbers.append((digits(value), kind))
        elif key == "END" and name:
            for number, kind in numbers:
                found.setdefault(
                    (name, number), {"name": name, "number": number, "kind": kind}
                )
    return sorted(found.values(), key=lambda c: c["name"].casefold())


class Calls:
    def __init__(self):
        self.session = dbus.SessionBus()
        self.system = dbus.SystemBus()
        self.gateway = None
        self.address = ""
        self.calls = {}
        self.names = {}
        self.pull = None

    def start(self):
        self.load()
        for signal in ("InterfacesAdded", "InterfacesRemoved"):
            self.session.add_signal_receiver(
                lambda *_: self.refresh(), signal, OBJECTS, TEL
            )
        self.session.add_signal_receiver(
            lambda *_: self.refresh(), "PropertiesChanged", PROPS, TEL
        )
        self.session.add_signal_receiver(
            self.transfer_changed,
            "PropertiesChanged",
            PROPS,
            OBEX,
            path_keyword="path",
        )
        self.session.watch_name_owner(TEL, lambda _: self.refresh())
        GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, self.command)

    def managed(self, path):
        remote = dbus.Interface(self.session.get_object(TEL, path), OBJECTS)
        return remote.GetManagedObjects()

    def refresh(self):
        gateway, address, calls = None, "", {}
        try:
            for path, interfaces in self.managed(TEL_PATH).items():
                if AG in interfaces:
                    gateway, address = path, str(interfaces[AG]["Address"])
                    calls = {
                        p: i[CALL] for p, i in self.managed(path).items() if CALL in i
                    }
                    break
        except dbus.DBusException as error:
            log("telephony:", error.get_dbus_name())
        on_call(
            any(
                c.get("State") in ("active", "held", "dialing", "alerting")
                for c in calls.values()
            )
        )
        fresh = address and address != self.address
        self.gateway, self.address, self.calls = gateway, address, calls
        emit(connected=bool(gateway), address=address, calls=self.describe())
        if fresh and contacts_due():
            GLib.timeout_add_seconds(3, self.fetch)

    def describe(self):
        out = []
        for path, props in self.calls.items():
            number = str(props.get("LineIdentification", ""))
            known = self.names.get(digits(number)[-9:], "") if number else ""
            out.append(
                {
                    "id": str(path),
                    "number": number,
                    "name": known or str(props.get("Name", "")),
                    "state": str(props.get("State", "")),
                }
            )
        return out

    def load(self):
        try:
            contacts = json.loads(CACHE.read_text())
        except (OSError, ValueError):
            contacts = []
        self.names = {c["number"][-9:]: c["name"] for c in contacts}
        emit(contacts=contacts)

    def fetch(self):
        if self.address and not self.pull:
            client = dbus.Interface(
                self.session.get_object(OBEX, "/org/bluez/obex"),
                "org.bluez.obex.Client1",
            )
            self.pull = {}
            client.CreateSession(
                self.address,
                {"Target": "pbap"},
                reply_handler=self.opened,
                error_handler=self.fetch_failed,
                timeout=120,
            )
        return False

    def opened(self, path):
        self.pull["session"] = path
        book = dbus.Interface(
            self.session.get_object(OBEX, path), "org.bluez.obex.PhonebookAccess1"
        )
        try:
            book.Select("int", "pb")
            wanted = {
                "Format": "vcard30",
                "Fields": dbus.Array(["FN", "TEL"], signature="s"),
            }
            transfer, props = book.PullAll("", wanted)
        except dbus.DBusException as error:
            return self.fetch_failed(error)
        self.pull["transfer"] = transfer
        self.pull["file"] = str(props["Filename"])

    def transfer_changed(self, _interface, changed, _invalidated, path=None):
        if not self.pull or path != self.pull.get("transfer"):
            return
        status = changed.get("Status")
        if status == "complete":
            source = Path(self.pull["file"])
            contacts = parse_vcards(source.read_text(errors="replace"))
            source.unlink()
            self.close()
            fd = os.open(CACHE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "w") as handle:
                json.dump(contacts, handle)
            log("contacts:", len(contacts))
            self.load()
            self.refresh()
        elif status == "error":
            self.fetch_failed("transfer failed")

    def fetch_failed(self, error):
        log("contacts:", error)
        self.close()

    def close(self):
        session = (self.pull or {}).get("session")
        self.pull = None
        if session:
            dbus.Interface(
                self.session.get_object(OBEX, "/org/bluez/obex"),
                "org.bluez.obex.Client1",
            ).RemoveSession(session, ignore_reply=True)

    def command(self, source, condition):
        line = source.readline()
        if not line:
            loop.quit()
            return False
        verb, _, rest = line.strip().partition(" ")
        action = {
            "answer": self.answer,
            "hangup": self.hangup,
            "dial": self.dial,
            "tone": self.tone,
            "connect": self.connect,
        }.get(verb)
        try:
            if action:
                action(rest)
        except dbus.DBusException as error:
            log(verb, error)
            emit(error=f"{verb} failed: {error.get_dbus_message()}")
        return True

    def ag(self):
        if not self.gateway:
            raise dbus.DBusException("the phone is not connected")
        return dbus.Interface(self.session.get_object(TEL, self.gateway), AG)

    def answer(self, path):
        if self.calls.get(path, {}).get("State") == "waiting":
            self.ag().HoldAndAnswer()
        else:
            dbus.Interface(self.session.get_object(TEL, path), CALL).Answer()

    def hangup(self, path):
        dbus.Interface(self.session.get_object(TEL, path), CALL).Hangup()

    def dial(self, number):
        if digits(number):
            self.ag().Dial(digits(number))

    def tone(self, key):
        self.ag().SendTones(digits(key))

    def connect(self, _):
        root = dbus.Interface(self.system.get_object("org.bluez", "/"), OBJECTS)
        objects = root.GetManagedObjects()
        for path, interfaces in objects.items():
            if "org.bluez.Adapter1" in interfaces:
                dbus.Interface(self.system.get_object("org.bluez", path), PROPS).Set(
                    "org.bluez.Adapter1", "Powered", True
                )
        for path, interfaces in objects.items():
            device = interfaces.get("org.bluez.Device1", {})
            if device.get("Bonded") and HANDSFREE_AG in device.get("UUIDs", []):
                dbus.Interface(
                    self.system.get_object("org.bluez", path), "org.bluez.Device1"
                ).Connect(
                    reply_handler=lambda: None,
                    error_handler=lambda error: emit(
                        error="the phone did not connect, check its Bluetooth is on"
                    ),
                    timeout=30,
                )
                return
        emit(error="no paired phone")


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
loop = GLib.MainLoop()
Calls().start()
try:
    loop.run()
finally:
    on_call(False)
