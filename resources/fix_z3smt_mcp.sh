#!/usr/bin/env bash
# Version-agnostic, idempotent patch for z3smt-mcp against the installed MCP SDK.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%0Y-%0m-%0d %0R:%0S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$(${VIRTUAL_ENV}/bin/python3 -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

SERVER="$VENV_SITE/z3smt_mcp/server.py"
TRANSLATOR="$VENV_SITE/z3smt_mcp/translator.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching z3smt-mcp for MCP 2.x."

[ -f "$SERVER" ] || exit 0

${VIRTUAL_ENV}/bin/python3 - "$SERVER" "$TRANSLATOR" <<'PY'
import inspect
import pathlib
import sys

try:
    from mcp.server import Server
    supports_callbacks = "on_list_tools" in inspect.signature(Server).parameters
except Exception:
    supports_callbacks = False

server_path = pathlib.Path(sys.argv[1])
translator_path = pathlib.Path(sys.argv[2])

s = server_path.read_text(encoding="utf-8")

old = '''    server = Server("z3smt-mcp", lifespan=server_lifespan)

    @server.list_tools()
    async def list_tools() -> list[Tool]:
        return TOOLS

    @server.call_tool()
    async def call_tool(name: str, arguments: dict[str, Any]) -> list[TextContent]:
        result = await handle_tool_call(name, arguments)
        return [TextContent(type="text", text=result)]

    return server'''

new = '''    async def list_tools(ctx, params):
        del ctx, params
        return ListToolsResult(tools=TOOLS)

    async def call_tool(ctx, params):
        del ctx
        result = await handle_tool_call(params.name, dict(params.arguments or {}))
        return CallToolResult(content=[TextContent(type="text", text=result)])

    return Server(
        "z3smt-mcp",
        lifespan=server_lifespan,
        on_list_tools=list_tools,
        on_call_tool=call_tool,
    )'''

if not supports_callbacks:
    raise SystemExit("FAIL: installed MCP SDK has no on_list_tools callback support; upgrade or remove this fix")
elif old not in s:
    raise SystemExit("FAIL: z3smt create_server() pattern not found; upstream changed, remove/review this fix")
else:
    if "ListToolsResult" not in s:
        s = s.replace(
            "from mcp.types import (\n    Tool,\n    TextContent,\n    CallToolResult,\n)",
            "from mcp.types import (\n    Tool,\n    TextContent,\n    CallToolResult,\n    ListToolsResult,\n)",
            1,
        )
    s = s.replace(old, new, 1)
    server_path.write_text(s, encoding="utf-8")
    print("OK: z3smt create_server() adapted to MCP 2.x")

if translator_path.exists():
    t = translator_path.read_text(encoding="utf-8")
    t = t.replace(
        'r"Distinct\\(\\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]"',
        'r"Distinct\\(\\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]+)"',
    )
    t = t.replace(
        'r"(Exists|ForAll)\\(\\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]"',
        'r"(Exists|ForAll)\\(\\[([a-zA-Z0-9_]+):([a-zA-Z0-9_]+)"',
    )
    translator_path.write_text(t, encoding="utf-8")
    print("OK: z3smt translator regexes checked")

print("OK: z3smt-mcp conditional patch completed")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching z3smt-mcp."
