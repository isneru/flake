from contextlib import suppress

from PyQt6.QtCore import QEvent, QObject, QPointF, Qt, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QMouseEvent

_NAMED = {
    Qt.Key.Key_Escape: "Escape",
    Qt.Key.Key_Return: "Return",
    Qt.Key.Key_Enter: "Return",
    Qt.Key.Key_Tab: "Tab",
    Qt.Key.Key_Backtab: "Tab",
    Qt.Key.Key_Backspace: "Backspace",
    Qt.Key.Key_Delete: "Delete",
    Qt.Key.Key_Up: "Up",
    Qt.Key.Key_Down: "Down",
    Qt.Key.Key_Left: "Left",
    Qt.Key.Key_Right: "Right",
    Qt.Key.Key_Home: "Home",
    Qt.Key.Key_End: "End",
    Qt.Key.Key_PageUp: "PgUp",
    Qt.Key.Key_PageDown: "PgDown",
    Qt.Key.Key_Space: "Space",
    Qt.Key.Key_Insert: "Insert",
}
_NAMED.update({getattr(Qt.Key, f"Key_F{i}"): f"F{i}" for i in range(1, 13)})
_MODIFIERS = {
    Qt.Key.Key_Shift,
    Qt.Key.Key_Control,
    Qt.Key.Key_Alt,
    Qt.Key.Key_Meta,
    Qt.Key.Key_Super_L,
    Qt.Key.Key_Super_R,
    Qt.Key.Key_AltGr,
    Qt.Key.Key_CapsLock,
}
_M = Qt.KeyboardModifier

_CAPTURE = {"normal", "hint", "yesno", "overview", "site"}
_PASS = {"insert": "<Escape>", "passthrough": "<Shift-Escape>"}


def keystring(event):
    key = event.key()
    if key in _MODIFIERS or key == Qt.Key.Key_unknown:
        return ""
    mods = event.modifiers()
    ctrl = bool(mods & _M.ControlModifier)
    alt = bool(mods & _M.AltModifier)
    meta = bool(mods & _M.MetaModifier)
    shift = bool(mods & _M.ShiftModifier) or key == Qt.Key.Key_Backtab
    if key in _NAMED:
        name = _NAMED[key]
        if name == "Space" and not (ctrl or alt or meta or shift):
            return " "
    elif ctrl or alt or meta:
        if Qt.Key.Key_A <= key <= Qt.Key.Key_Z:
            name = chr(key).lower()
        elif 0x20 < key < 0x7F:
            name = chr(key)
            shift = False
        else:
            return ""
    else:
        text = event.text()
        return text if text and text.isprintable() else ""
    parts = [
        p
        for p, on in (("Ctrl", ctrl), ("Alt", alt), ("Meta", meta), ("Shift", shift))
        if on
    ]
    return "<" + "-".join([*parts, name]) + ">"


class Keys(QObject):
    pressed = pyqtSignal(QObject, str)
    clicked = pyqtSignal(QObject)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._windows = set()

    @pyqtSlot(QObject)
    def attach(self, window):
        if window not in self._windows:
            self._windows.add(window)
            window.installEventFilter(self)
            window.destroyed.connect(lambda *_: self._windows.discard(window))

    def eventFilter(self, obj, event):
        kind = event.type()
        if kind == QEvent.Type.MouseButtonRelease:
            self.clicked.emit(obj)
            return False
        if kind == QEvent.Type.Expose:
            if obj.isVisible() and not obj.isExposed():
                with suppress(TypeError):
                    obj.sceneGraphAboutToStop.disconnect()
            return False
        if kind not in (QEvent.Type.KeyPress, QEvent.Type.ShortcutOverride):
            return False
        mode = obj.property("mode") or "normal"
        key = keystring(event)
        if mode in _CAPTURE:
            if kind == QEvent.Type.ShortcutOverride:
                event.accept()
                return True
            if key:
                self.pressed.emit(obj, key)
            return True
        leave = _PASS.get(mode)
        if leave is not None and key == leave:
            if kind == QEvent.Type.KeyPress:
                self.pressed.emit(obj, key)
            else:
                event.accept()
            return True
        return False

    @pyqtSlot(QObject, float, float, int)
    def click(self, window, x, y, button):
        pos = QPointF(x, y)
        glob = window.mapToGlobal(pos)
        btn = Qt.MouseButton.MiddleButton if button == 2 else Qt.MouseButton.LeftButton
        for kind, buttons in (
            (QEvent.Type.MouseMove, Qt.MouseButton.NoButton),
            (QEvent.Type.MouseButtonPress, btn),
            (QEvent.Type.MouseButtonRelease, Qt.MouseButton.NoButton),
        ):
            ev = QMouseEvent(
                kind,
                pos,
                glob,
                Qt.MouseButton.NoButton if kind == QEvent.Type.MouseMove else btn,
                buttons,
                Qt.KeyboardModifier.NoModifier,
            )
            QGuiApplication.sendEvent(window, ev)

    @pyqtSlot(QObject, float, float)
    def hover(self, window, x, y):
        pos = QPointF(x, y)
        ev = QMouseEvent(
            QEvent.Type.MouseMove,
            pos,
            window.mapToGlobal(pos),
            Qt.MouseButton.NoButton,
            Qt.MouseButton.NoButton,
            Qt.KeyboardModifier.NoModifier,
        )
        QGuiApplication.sendEvent(window, ev)
