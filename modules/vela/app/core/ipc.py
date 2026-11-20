import json
import os

from PyQt6.QtCore import QObject, pyqtProperty, pyqtSignal
from PyQt6.QtNetwork import QLocalServer, QLocalSocket

from . import paths

SOCKET = str(paths.RUNTIME / "ipc")


def forward(args):
    """Send args to a running instance; True when one took them."""
    sock = QLocalSocket()
    sock.connectToServer(SOCKET)
    if not sock.waitForConnected(500):
        return False
    payload = {
        "args": args,
        "target_arg": None,
        "protocol_version": 1,
        "cwd": os.getcwd(),
    }
    sock.write((json.dumps(payload) + "\n").encode())
    sock.flush()
    sock.waitForBytesWritten(1000)
    sock.disconnectFromServer()
    return True


class Ipc(QObject):
    received = pyqtSignal("QStringList")

    def __init__(self, parent=None):
        super().__init__(parent)
        QLocalServer.removeServer(SOCKET)
        self._server = QLocalServer(self)
        self._server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        self._server.listen(SOCKET)
        self._server.newConnection.connect(self._accept)

    @pyqtProperty(str, constant=True)
    def socket(self):
        return SOCKET

    def _accept(self):
        while self._server.hasPendingConnections():
            conn = self._server.nextPendingConnection()
            buf = bytearray()

            def ready(c=conn, b=buf):
                b.extend(bytes(c.readAll()))
                while b"\n" in b:
                    line, _, rest = bytes(b).partition(b"\n")
                    b[:] = rest
                    self._handle(line)

            conn.readyRead.connect(ready)
            conn.disconnected.connect(conn.deleteLater)

    def _handle(self, line):
        try:
            args = json.loads(line).get("args", [])
        except (ValueError, AttributeError):
            return
        if isinstance(args, list):
            self.received.emit([str(a) for a in args])

    def close(self):
        self._server.close()
