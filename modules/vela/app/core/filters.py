import json
import re

ENV = {
    "env_chromium": True,
    "cap_user_stylesheet": True,
    "ext_ublock": True,
}
_TRAILING_ESCAPES = re.compile(r"\\+$")
_ODD_ESCAPE = re.compile(r"(?:^|[^\\])(?:\\\\)*\\$")
_SCRIPTLET = re.compile(
    r"^(?P<domains>[^#]*)#(?P<exception>@?)#\+js\((?P<body>.*)\)\s*$"
)
_IMPORT = re.compile(
    r"^import\s+(?:(?P<clause>[^'\"]*?)\s+from\s+)?['\"](?P<path>[^'\"]+)['\"];?[ \t]*$",
    re.MULTILINE,
)
_EXPORT = re.compile(
    r"^export\s+(?=(?:async\s+)?function\*?\s+(?P<fn>[\w$]+)|class\s+(?P<cls>[\w$]+)|(?:const|let|var)\s+(?P<var>[\w$]+))",
    re.MULTILINE,
)
_EXPORT_LIST = re.compile(r"^export\s*\{(?P<names>[^}]*)\};?[ \t]*$", re.MULTILINE)
_NAME = re.compile(r"[^/]+$")


def _condition(expr):
    """Evaluate a uBO `!#if` expression for Chromium."""
    expr = expr.strip()
    for op, join in (("||", any), ("&&", all)):
        parts = _split_top(expr, op)
        if len(parts) > 1:
            return join(_condition(p) for p in parts)
    if expr.startswith("!"):
        return not _condition(expr[1:])
    if expr.startswith("(") and expr.endswith(")"):
        return _condition(expr[1:-1])
    return ENV.get(expr, False)


def _split_top(expr, op):
    parts, depth, start, i = [], 0, 0, 0
    while i < len(expr):
        c = expr[i]
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif depth == 0 and expr.startswith(op, i):
            parts.append(expr[start:i])
            i += len(op)
            start = i
            continue
        i += 1
    parts.append(expr[start:])
    return parts


def preprocess(text):
    """Return (lines kept for Chromium, names of `!#include` files)."""
    kept, includes, stack = [], [], []
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("!#if "):
            stack.append(_condition(stripped[5:]))
            continue
        if stripped == "!#else":
            if stack:
                stack[-1] = not stack[-1]
            continue
        if stripped == "!#endif":
            if stack:
                stack.pop()
            continue
        if not all(stack):
            continue
        if stripped.startswith("!#include "):
            includes.append(stripped[10:].strip())
            continue
        kept.append(line)
    return kept, includes


def _normalize(s, char):
    out = ""
    while (pos := s.rfind(char)) != -1:
        out = s[pos:] + out
        s = s[:pos]
        m = _TRAILING_ESCAPES.search(s)
        if m is None:
            continue
        tail = m.group(0)[:-1] if len(m.group(0)) & 1 else m.group(0)
        out = tail + out
        s = s[: -len(m.group(0))]
    return s + out if out else s


def _next_separator(pattern, start, char):
    pos = start
    while True:
        i = pattern.find(char, pos)
        if i == -1:
            return len(pattern)
        if not _ODD_ESCAPE.search(pattern[:i]):
            return i
        pos = i + 1


def split_args(pattern):
    """Split a `+js(...)` body the way uBO's ArglistParser does."""
    args, beg, n = [], 0, len(pattern)
    while True:
        qb = beg + len(pattern[beg:]) - len(pattern[beg:].lstrip())
        quote = pattern[qb] if qb < n else ""
        if quote and quote in "\"'`":
            end = _next_separator(pattern, qb + 1, quote)
            if end != n:
                after = end + 1
                sep = after + len(pattern[after:]) - len(pattern[after:].lstrip())
                if sep == n or pattern[sep] == ",":
                    args.append(_normalize(pattern[qb + 1 : end], quote))
                    if sep == n:
                        return args
                    beg = sep + 1
                    continue
        end = _next_separator(pattern, qb, ",")
        args.append(_normalize(pattern[qb:end].rstrip(), ","))
        if end >= n:
            return args
        beg = end + 1


def scriptlet_rules(lines, trusted):
    """Yield (exception, includes, excludes, args) for every `+js()` line."""
    for line in lines:
        if "+js(" not in line or line.startswith("!"):
            continue
        m = _SCRIPTLET.match(line.strip())
        if m is None:
            continue
        domains = [d.strip() for d in m.group("domains").split(",") if d.strip()]
        if any(d.startswith("/") or d.lstrip("~").startswith("/") for d in domains):
            continue
        includes = [d for d in domains if not d.startswith("~")]
        excludes = [d[1:] for d in domains if d.startswith("~")]
        body = m.group("body").strip()
        args = split_args(body) if body else []
        yield bool(m.group("exception")), includes, excludes, args, trusted


def _module_name(path):
    return _NAME.search(path).group(0)


def _module(name, text):
    """Wrap one ES module in a function scope; returns (code, imported names)."""
    deps, consts, exports = [], [], []

    def imports(m):
        dep = _module_name(m.group("path"))
        deps.append(dep)
        clause = (m.group("clause") or "").strip()
        source = f'(__modules["{dep}"] || {{}})'
        if clause.startswith("{"):
            names = [n.split() for n in clause.strip("{}").split(",") if n.strip()]
            binds = ", ".join(n[0] if len(n) == 1 else f"{n[0]}: {n[2]}" for n in names)
            consts.append(f"const {{ {binds} }} = {source};")
        elif clause.startswith("* as "):
            consts.append(f"const {clause[5:].strip()} = {source};")
        return ""

    def listed(m):
        for n in m.group("names").split(","):
            parts = n.split()
            if parts:
                exports.append((parts[-1], parts[0]))
        return ""

    def declared(m):
        local = m.group("fn") or m.group("cls") or m.group("var")
        exports.append((local, local))
        return ""

    text = _IMPORT.sub(imports, text)
    text = _EXPORT_LIST.sub(listed, text)
    text = _EXPORT.sub(declared, text)
    body = ", ".join(f"{public}: {local}" for public, local in exports)
    code = (
        f'__modules["{name}"] = (() => {{\n'
        + "\n".join(consts)
        + f"\n{text}\nreturn {{ {body} }};\n}})();"
    )
    return code, deps


def library(sources):
    """Bundle uBO's scriptlet modules in import order; returns (code, registry)."""
    modules = {name: _module(name, text) for name, text in sources.items()}
    order, seen = [], set()

    def visit(name):
        if name in seen or name not in modules:
            return
        seen.add(name)
        for dep in modules[name][1]:
            visit(dep)
        order.append(name)

    for name in sorted(modules):
        visit(name)
    code = "const __modules = {};\n" + "\n".join(modules[n][0] for n in order)
    registry = {}
    found = re.findall(
        r"registerScriptlet\(\s*[\w$]+\s*,\s*\{(.*?)\n\}\);",
        "\n".join(sources.values()),
        re.DOTALL,
    ) + re.findall(
        r"builtinScriptlets\.push\(\{(.*?)\n\}\);",
        "\n".join(sources.values()),
        re.DOTALL,
    )
    for details in found:
        name = re.search(r"name:\s*'([^']+)'", details)
        if not name:
            continue
        aliases = re.search(r"aliases:\s*\[(.*?)\]", details, re.DOTALL)
        world = re.search(r"world:\s*'([A-Z]+)'", details)
        entry = {
            "name": name.group(1),
            "trust": bool(re.search(r"requiresTrust:\s*true", details)),
            "world": world.group(1) if world else "MAIN",
        }
        for token in [
            name.group(1),
            *re.findall(r"'([^']+)'", aliases.group(1) if aliases else ""),
        ]:
            registry[token] = entry
    return code, registry


def _token(name):
    return name if name.endswith(".js") else name + ".js"


def _key(args, registry):
    entry = registry.get(_token(args[0]))
    return json.dumps([entry["name"] if entry else _token(args[0]), *args[1:]])


def compile_tables(rules, registry):
    """Group rules by world into tables the injected matcher reads."""
    tables = {"MAIN": _empty(), "ISOLATED": _empty()}
    disabled = {}
    for exception, includes, excludes, args, trusted in rules:
        if exception:
            key = _key(args, registry) if args else "*"
            for host in includes or ["*"]:
                disabled.setdefault(host, []).append(key)
            continue
        if not args:
            continue
        entry = registry.get(_token(args[0]))
        if entry is None or (entry["trust"] and not trusted):
            continue
        table = tables[entry["world"]]
        index = len(table["calls"])
        table["calls"].append([entry["name"], *args[1:]])
        table["keys"].append(_key(args, registry))
        table["excludes"].append(excludes)
        for host in includes or ["*"]:
            table["hosts"].setdefault(host, []).append(index)
    for table in tables.values():
        table["disabled"] = disabled
    return tables


def _empty():
    return {"calls": [], "keys": [], "excludes": [], "hosts": {}}


_RUNNER = r"""
(function (table) {
    const host = location.hostname;
    if (!host) {
        return;
    }
    const labels = host.split(".");
    const names = new Set();
    for (let i = 0; i < labels.length; i++) {
        const suffix = labels.slice(i).join(".");
        names.add(suffix);
        for (let j = 1; j < labels.length - i; j++) {
            names.add(labels.slice(i, labels.length - j).join(".") + ".*");
        }
    }
    names.add("*");
    const matches = (list) => list.some((d) => names.has(d));
    const off = new Set();
    for (const name of names) {
        for (const key of table.disabled[name] || []) {
            off.add(key);
        }
    }
    if (off.has("*")) {
        return;
    }
    const seen = new Set();
    for (const name of names) {
        for (const index of table.hosts[name] || []) {
            if (seen.has(index)) {
                continue;
            }
            seen.add(index);
            if (off.has(table.keys[index]) || matches(table.excludes[index])) {
                continue;
            }
            const [fn, ...args] = table.calls[index];
            try {
                SCRIPTLETS[fn](...args);
            } catch (e) {}
        }
    }
})
"""


def bundle(code, table):
    """Return injectable source for one world, or "" when it has no rules."""
    if not table["calls"]:
        return ""
    return (
        "(function () {\n'use strict';\nconst scriptletGlobals = {};\n"
        + code
        + "\nconst SCRIPTLETS = {};\n"
        + 'for (const d of __modules["base.js"].registeredScriptlets) {\n'
        + "    SCRIPTLETS[d.name] = d.fn;\n}\n"
        + _RUNNER.strip()
        + "("
        + json.dumps(table, separators=(",", ":"))
        + ");\n})();\n"
    )
