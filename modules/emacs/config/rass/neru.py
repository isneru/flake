import asyncio

from rassumfrassum.frassum import DirectResponse, LspLogic

PLAIN_SCRIPT = {"javascript", "typescript"}


def markdown(contents):
    if isinstance(contents, list):
        return "\n\n".join(filter(None, map(markdown, contents)))
    if isinstance(contents, str):
        return contents
    if isinstance(contents, dict) and "language" in contents:
        return f"```{contents['language']}\n{contents.get('value', '')}\n```"
    if isinstance(contents, dict):
        return contents.get("value", "")
    return ""


class NeruLogic(LspLogic):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.tasks = set()
        self.languages = {}

    async def on_client_notification(self, method, params):
        if method == "textDocument/didOpen":
            doc = params["textDocument"]
            self.languages[doc["uri"]] = doc["languageId"]
        if method == "textDocument/didClose":
            self.languages.pop(params["textDocument"]["uri"], None)
        await super().on_client_notification(method, params)

    async def on_client_request(self, method, params, servers):
        if method == "textDocument/hover":
            return [s for s in servers if s.caps.get("hoverProvider")]
        chosen = await super().on_client_request(method, params, servers)
        uri = params.get("textDocument", {}).get("uri") if params else None
        if (
            method == "textDocument/completion"
            and self.languages.get(uri) in PLAIN_SCRIPT
        ):
            return [s for s in chosen if not s.name.startswith("emmet")]
        if method == "textDocument/completion" and self.languages.get(uri) == "nix":
            return [s for s in chosen if s.name.startswith("nixd")]
        if method == "textDocument/codeAction" and self.languages.get(uri) == "nix":
            return [s for s in chosen if not s.name.startswith("nixd")]
        return chosen

    def process_responses(self, method, items):
        if method == "initialize":
            result, is_error = super().process_responses(method, items)
            caps = result.get("capabilities", {}) if isinstance(result, dict) else {}
            sync = caps.get("textDocumentSync")
            if sync == 1:
                caps["textDocumentSync"] = 2
            elif isinstance(sync, dict) and sync.get("change") == 1:
                sync["change"] = 2
            return result, is_error
        if method != "textDocument/hover":
            return super().process_responses(method, items)
        parts = [
            markdown(item.payload.get("contents"))
            for item in items
            if not item.is_error and isinstance(item.payload, dict)
        ]
        text = "\n\n---\n\n".join(p for p in parts if p.strip())
        if not text:
            return None, False
        return {"contents": {"kind": "markdown", "value": text}}, False

    async def forward(self, vue, ts, request_id, command, payload):
        is_error, result = await self.request_server(
            ts,
            "workspace/executeCommand",
            {"command": "typescript.tsserverRequest", "arguments": [command, payload]},
        )
        body = result.get("body") if not is_error and isinstance(result, dict) else None
        await self.notify_server(vue, "tsserver/response", [[request_id, body]])

    async def on_server_request(self, method, params, source):
        entries = [
            *params.get("registrations", []),
            *params.get("unregisterations", []),
        ]
        if any(str(e.get("id")).startswith("nib-watch-config") for e in entries):
            return DirectResponse(payload=None)
        return await super().on_server_request(method, params, source)

    async def on_server_notification(self, method, params, source):
        if method == "textDocument/publishDiagnostics" and source.name.startswith(
            "nixd"
        ):
            params["diagnostics"] = []
        ts = next(
            (s for s in self.servers.values() if s.name.startswith("vtsls")), None
        )
        if method != "tsserver/request" or ts is None:
            await super().on_server_notification(method, params, source)
            return
        for request_id, command, payload in params:
            task = asyncio.create_task(
                self.forward(source, ts, request_id, command, payload)
            )
            self.tasks.add(task)
            task.add_done_callback(self.tasks.discard)


def logic_class():
    return NeruLogic
