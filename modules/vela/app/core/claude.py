import json

from PyQt6.QtCore import QObject, pyqtSignal, pyqtSlot
from PyQt6.QtNetwork import QLocalServer

from . import paths

SOCKET = str(paths.RUNTIME / "claude")


class Claude(QObject):
    request = pyqtSignal(int, "QVariantMap")
    closing = pyqtSignal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._seq = 0
        self._waiting = {}
        self._conns = set()
        QLocalServer.removeServer(SOCKET)
        self._server = QLocalServer(self)
        self._server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        self._server.listen(SOCKET)
        self._server.newConnection.connect(self._accept)

    def _accept(self):
        while self._server.hasPendingConnections():
            conn = self._server.nextPendingConnection()
            self._conns.add(conn)
            buf = bytearray()

            def ready(c=conn, b=buf):
                b.extend(bytes(c.readAll()))
                while b"\n" in b:
                    line, _, rest = bytes(b).partition(b"\n")
                    b[:] = rest
                    self._handle(c, line)

            conn.readyRead.connect(ready)
            conn.disconnected.connect(lambda c=conn: self._drop(c))

    def _handle(self, conn, line):
        try:
            msg = json.loads(line)
            cid = msg["id"]
        except (ValueError, KeyError, TypeError):
            return
        self._seq += 1
        self._waiting[self._seq] = (conn, cid)
        self.request.emit(self._seq, msg)

    def _drop(self, conn):
        self._conns.discard(conn)
        self._waiting = {k: v for k, v in self._waiting.items() if v[0] is not conn}
        conn.deleteLater()

    @pyqtSlot(int, bool, str)
    def respond(self, req, ok, payload):
        conn, cid = self._waiting.pop(req, (None, None))
        if conn is None:
            return
        body = payload if ok else json.dumps(payload)
        key = "result" if ok else "error"
        conn.write(f'{{"id": {json.dumps(cid)}, "{key}": {body}}}\n'.encode())

    def close(self):
        self.closing.emit()
        self._server.close()
