import asyncio

from rassumfrassum.frassum import LspLogic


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

    async def on_client_request(self, method, params, servers):
        if method == "textDocument/hover":
            return [s for s in servers if s.caps.get("hoverProvider")]
        return await super().on_client_request(method, params, servers)

    def process_responses(self, method, items):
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

    async def on_server_notification(self, method, params, source):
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
