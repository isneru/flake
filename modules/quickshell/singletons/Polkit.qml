pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit

Singleton {
    id: root

    readonly property var flow: agent.flow
    readonly property bool pending: flow !== null && !flow.isCompleted
    readonly property bool registered: agent.isRegistered

    PolkitAgent {
        id: agent
    }

    FileView {
        id: request
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/polkit-request`
        printErrors: false
    }

    onFlowChanged: if (flow)
        request.setText(JSON.stringify({ message: flow.message, action: flow.actionId }))

    function submit(value) {
        if (pending)
            flow.submit(value);
    }

    function cancel() {
        if (pending)
            flow.cancelAuthenticationRequest();
    }

    function pick(identity) {
        if (pending)
            flow.selectedIdentity = identity;
    }
}
