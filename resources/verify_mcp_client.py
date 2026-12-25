#!/usr/bin/env python3
"""Dependency-free MCP stdio client used by verify_mcp_servers.sh."""
import argparse
import json
import os
import select
import subprocess
import sys
import threading
import time

parser = argparse.ArgumentParser()
parser.add_argument("config")
parser.add_argument("--tool")
parser.add_argument("--prompt")
parser.add_argument("--resource")
parser.add_argument("--args", default="{}")
parser.add_argument("--tool-sequence", default=None)
parser.add_argument("--list-tools", action="store_true")
options = parser.parse_args()
CONFIG = options.config
SINGLE = bool(options.tool or options.prompt or options.resource or options.tool_sequence)
TIMEOUT = float(os.environ.get("MCP_VERIFY_TIMEOUT", "20"))
RESULT_LIMIT = int(os.environ.get("MCP_VERIFY_RESULT_LIMIT", "8000"))
STDERR_LIMIT = int(os.environ.get("MCP_VERIFY_STDERR_LIMIT", "40000"))
VERSIONS = ["2026-07-28", "2025-06-18", "2024-11-05"]
LAST_CALL_ERROR = ""
try:
    SINGLE_ARGS = json.loads(options.args)
    if not isinstance(SINGLE_ARGS, dict):
        raise ValueError("--args must be a JSON object")
except Exception as exc:
    print(json.dumps({
        "client": "python", "server": "unknown", "ok": False,
        "failures": [{"stage": "arguments", "message": str(exc)}],
        "toolErrors": [], "counts": {}, "notes": [], "resultText": "",
    }))
    sys.exit(0)

try:
    SEQUENCE = json.loads(options.tool_sequence) if options.tool_sequence else []
    if not isinstance(SEQUENCE, list) or not all(
        isinstance(item, dict) and isinstance(item.get("tool"), str)
        and isinstance(item.get("args", {}), dict)
        for item in SEQUENCE
    ):
        raise ValueError("--tool-sequence must be a JSON list of {tool, args} objects")
except Exception as exc:
    print(json.dumps({
        "client": "python", "server": "unknown", "ok": False,
        "failures": [{"stage": "arguments", "message": str(exc)}],
        "toolErrors": [], "counts": {}, "notes": [], "resultText": "",
    }))
    sys.exit(0)

with open(CONFIG, encoding="utf-8") as handle:
    cfg = json.load(handle)

server = cfg.get("serverName", "unknown")
command = cfg["command"]
args = cfg.get("args", [])
env = dict(os.environ)
env.update(cfg.get("env", {}))

failures = []
tool_errors = []
counts = {"tools": 0, "resources": 0, "prompts": 0}
notes = []
_buffer = bytearray()
_stderr = []


def note(message):
    text = str(message).replace("\n", " ")[:400]
    print(f"python-client {server}: {text}", file=sys.stderr, flush=True)
    if len(notes) < 50:
        notes.append(text)


try:
    verifier_cwd = os.getcwd()
    cwd_writable = os.access(verifier_cwd, os.W_OK)
    note(f"verifier cwd: {verifier_cwd} (writable={cwd_writable})")
except Exception as exc:
    note(f"verifier cwd unavailable: {exc}")


def read_line(deadline):
    while b"\n" not in _buffer:
        remaining = deadline - time.time()
        if remaining <= 0:
            raise TimeoutError("timed out waiting for a server line")
        ready, _, _ = select.select([proc.stdout.fileno()], [], [], remaining)
        if not ready:
            continue
        chunk = os.read(proc.stdout.fileno(), 65536)
        if not chunk:
            raise EOFError("server closed stdout")
        _buffer.extend(chunk)
    line, _, rest = _buffer.partition(b"\n")
    _buffer[:] = rest
    return line.decode("utf-8", "replace")


try:
    proc = subprocess.Popen(
        [command] + args,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=env,
        text=False,
    )
except Exception as exc:
    print(json.dumps({
        "client": "python", "server": server, "ok": False,
        "failures": [{"stage": "spawn", "message": str(exc)}],
        "toolErrors": tool_errors, "counts": counts, "notes": notes,
    }))
    sys.exit(0)


def drain_stderr():
    try:
        _stderr.append(proc.stderr.read().decode("utf-8", "replace"))
    except Exception:
        pass


threading.Thread(target=drain_stderr, daemon=True).start()
_next_id = 0


def write_message(message):
    try:
        proc.stdin.write((json.dumps(message, separators=(",", ":")) + "\n").encode("utf-8"))
        proc.stdin.flush()
    except Exception as exc:
        raise RuntimeError(f"cannot write to server stdin: {exc}")


def request(method, params=None, timeout=TIMEOUT, notification=False):
    global _next_id
    msg = {"jsonrpc": "2.0", "method": method}
    if params is not None:
        msg["params"] = params
    if notification:
        write_message(msg)
        return {}
    _next_id += 1
    wanted = _next_id
    msg["id"] = wanted
    write_message(msg)
    deadline = time.time() + timeout
    while time.time() < deadline:
        line = read_line(deadline)
        raw = line.strip()
        if not raw:
            continue
        try:
            answer = json.loads(raw)
        except Exception:
            note(f"non-JSON stdout line: {raw[:200]}")
            continue
        if answer.get("id") == wanted:
            return answer
        if "method" in answer:
            continue
        note(f"unexpected response id {answer.get('id')!r}")
    raise TimeoutError(f"no response to {method}")


def call(method, params=None, timeout=TIMEOUT, fatal=True, stage=None, notification=False):
    global LAST_CALL_ERROR
    label = stage or method
    LAST_CALL_ERROR = ""
    try:
        answer = request(method, params, timeout=timeout, notification=notification)
    except Exception as exc:
        LAST_CALL_ERROR = str(exc)
        if fatal:
            failures.append({"stage": label, "message": str(exc)})
        else:
            note(f"optional {label}: {exc}")
        return None
    if "error" in answer:
        err = answer["error"]
        LAST_CALL_ERROR = json.dumps(err, ensure_ascii=False)[:1000]
        if not fatal and isinstance(err, dict) and err.get("code") == -32601:
            note(f"optional {label} unsupported by server")
            return None
        failures.append({"stage": label, "message": json.dumps(err)[:400]})
        return None
    return answer.get("result", {})


def schema_value(schema, depth=0, name=""):
    if not isinstance(schema, dict) or depth > 4:
        return None
    if "enum" in schema and isinstance(schema["enum"], list) and schema["enum"]:
        return schema["enum"][0]
    kind = schema.get("type")
    if isinstance(kind, list):
        kind = next((k for k in kind if k != "null"), None)
    if kind == "string":
        hint = f"{name} {schema.get('description', '')}".lower()
        if "tex" in hint or "latex" in hint:
            value = os.environ.get("MCP_VERIFY_LATEX_FILE")
            if value:
                return value
        if "image" in hint:
            value = os.environ.get("MCP_VERIFY_IMAGE_VALUE")
            if value:
                return value
        if "repo" in hint:
            value = os.environ.get("MCP_VERIFY_REPO_VALUE")
            if value:
                return value
        if "file" in hint or "path" in hint or "dir" in hint or "uri" in hint:
            for key in ("MCP_VERIFY_FILE_VALUE", "MCP_VERIFY_PATH_VALUE"):
                value = os.environ.get(key)
                if value:
                    return value
        if "format" in schema and "uri" in str(schema["format"]):
            return "file:///tmp/mcp-verify.txt"
        return "test"
    if kind == "integer":
        return 1
    if kind == "number":
        return 1.0
    if kind == "boolean":
        return True
    if kind == "array":
        return []
    if kind == "object":
        result = {}
        required = schema.get("required", [])
        properties = schema.get("properties", {})
        if isinstance(properties, dict):
            for key, value in properties.items():
                if key in required:
                    generated = schema_value(value, depth + 1, key)
                    if generated is not None:
                        result[key] = generated
        return result
    return None


def tool_arguments(tool):
    schema = tool.get("inputSchema", {}) if isinstance(tool, dict) else {}
    return schema_value(schema) or {}


def paginated(method, key, fatal=False):
    items = []
    cursor = None
    for _ in range(10):
        params = {"cursor": cursor} if cursor else {}
        result = call(method, params, fatal=fatal)
        if result is None:
            break
        if isinstance(result, dict):
            items.extend(result.get(key, []) or [])
            cursor = result.get("nextCursor")
        if not cursor:
            break
    return items


def result_text(result):
    if isinstance(result, str):
        return result
    if not isinstance(result, dict):
        return str(result)
    pieces = []
    for item in result.get("content", []) or []:
        if isinstance(item, dict) and "text" in item:
            pieces.append(str(item["text"]))
    if "text" in result:
        pieces.append(str(result["text"]))
    for message in result.get("messages", []) or []:
        content = message.get("content", {}) if isinstance(message, dict) else {}
        if isinstance(content, dict) and "text" in content:
            pieces.append(str(content["text"]))
    if "structuredContent" in result:
        pieces.append(json.dumps(result["structuredContent"], ensure_ascii=False, sort_keys=True))
    if not pieces:
        pieces.append(json.dumps(result, ensure_ascii=False, sort_keys=True))
    return "\n".join(pieces)[:RESULT_LIMIT]


RESULT_TEXT = ""
init_ok = False
for version in VERSIONS:
    result = call(
        "initialize",
        {
            "protocolVersion": version,
            "capabilities": {},
            "clientInfo": {"name": "workbuddy-cs-verifier", "version": "1.0"},
        },
        fatal=False,
        stage="initialize",
    )
    if result is not None:
        init_ok = True
        note(f"initialized with protocol version {version}")
        break

if init_ok:
    call("notifications/initialized", {}, notification=True)
    if options.list_tools:
        tools = paginated("tools/list", "tools")
        counts["tools"] = len(tools)
        RESULT_TEXT = json.dumps(tools)
    elif SINGLE:
        if SEQUENCE:
            sequence_texts = []
            for index, item in enumerate(SEQUENCE, 1):
                tool_name = item["tool"]
                result = call("tools/call", {"name": tool_name, "arguments": item.get("args", {})},
                              fatal=True, stage=f"tool[{index}]:{tool_name}")
                if isinstance(result, dict) and result.get("isError"):
                    failures.append({"stage": f"tool[{index}]:{tool_name}", "message": "tool reported isError"})
                sequence_texts.append(f"[{index}] {tool_name}: {result_text(result)}")
            RESULT_TEXT = "\n".join(sequence_texts)
        else:
            single_result = None
            if options.tool:
                single_result = call("tools/call", {"name": options.tool, "arguments": SINGLE_ARGS},
                                     fatal=True, stage=f"tool:{options.tool}")
                if isinstance(single_result, dict) and single_result.get("isError"):
                    failures.append({"stage": f"tool:{options.tool}", "message": "tool reported isError"})
            elif options.prompt:
                single_result = call("prompts/get", {"name": options.prompt, "arguments": SINGLE_ARGS},
                                     fatal=True, stage=f"prompt:{options.prompt}")
            elif options.resource:
                single_result = call("resources/read", {"uri": options.resource},
                                     fatal=True, stage=f"resource:{options.resource}")
            RESULT_TEXT = result_text(single_result)
    else:
        tools = paginated("tools/list", "tools")
        counts["tools"] = len(tools)
        for tool in tools:
            name = tool.get("name", "<unnamed>") if isinstance(tool, dict) else "<invalid>"
            if "camera" in name.lower():
                note(f"skipping hardware-dependent tool {name}")
                continue
            arguments = tool_arguments(tool)
            result = call("tools/call", {"name": name, "arguments": arguments}, fatal=False, stage=f"tool:{name}")
            if result is None:
                tool_errors.append({
                    "tool": name,
                    "message": LAST_CALL_ERROR or "protocol call returned no result",
                    "args": arguments,
                    "resultText": "",
                })
            elif isinstance(result, dict) and result.get("isError"):
                tool_errors.append({
                    "tool": name,
                    "message": "tool reported isError",
                    "args": arguments,
                    "resultText": result_text(result),
                })

        prompts = paginated("prompts/list", "prompts")
        counts["prompts"] = len(prompts)
        for prompt in prompts:
            name = prompt.get("name", "<unnamed>") if isinstance(prompt, dict) else "<invalid>"
            arguments = {}
            schema = prompt.get("arguments", []) if isinstance(prompt, dict) else []
            if isinstance(schema, list):
                for argument in schema:
                    if isinstance(argument, dict) and argument.get("required"):
                        argument_name = argument.get("name", "arg")
                        generated = schema_value(
                            {"type": "string", "description": argument.get("description", "")},
                            name=argument_name,
                        )
                        arguments[argument_name] = generated if generated is not None else "test"
            call("prompts/get", {"name": name, "arguments": arguments}, fatal=False, stage=f"prompt:{name}")

        resources = paginated("resources/list", "resources")
        counts["resources"] = len(resources)
        for resource in resources:
            uri = resource.get("uri", "") if isinstance(resource, dict) else ""
            if not uri:
                continue
            if uri.startswith("skill://"):
                note(f"skipping network-backed skill resource {uri}")
                continue
            call("resources/read", {"uri": uri}, fatal=False, stage=f"resource:{uri}")
        call("resources/templates/list", {}, fatal=False, stage="resources/templates/list")
else:
    failures.append({"stage": "initialize", "message": "no supported protocol version could be negotiated"})

try:
    proc.stdin.close()
except Exception:
    pass
try:
    proc.terminate()
except Exception:
    pass
try:
    proc.wait(timeout=5)
except Exception:
    try:
        proc.kill()
    except Exception:
        pass

stderr_text = "".join(_stderr).strip()
if stderr_text:
    for line in stderr_text.splitlines()[:500]:
        note(f"server stderr: {line[:500]}")

print(json.dumps({
    "client": "python",
    "server": server,
    "ok": not failures,
    "failures": failures,
    "toolErrors": tool_errors,
    "counts": counts,
    "notes": notes,
    "resultText": RESULT_TEXT,
    "stderrText": stderr_text[-STDERR_LIMIT:],
    "diagnostic": True,
}, separators=(",", ":")))
