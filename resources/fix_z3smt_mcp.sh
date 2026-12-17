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
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

SERVER="$VENV_SITE/z3smt_mcp/server.py"
TRANSLATOR="$VENV_SITE/z3smt_mcp/translator.py"
SOLVER="$VENV_SITE/z3smt_mcp/solver.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching z3smt-mcp for MCP 2.x and logic programs."

[ -f "$SERVER" ] || exit 0
[ -f "$SOLVER" ] || fail "z3smt solver.py not found at $SOLVER"

"${VIRTUAL_ENV}/bin/python3" - "$SERVER" "$TRANSLATOR" "$SOLVER" <<'PY'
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

# --- logic-program fixes: undeclared custom sorts ---------------------------
solver_path = pathlib.Path(sys.argv[3])


def replace_once(text, old, new, label):
    count = text.count(old)
    if count == 0:
        if new in text:
            print(f"OK: {label} already applied")
            return text
        raise SystemExit(f"FAIL: {label}: patch target not found; upstream changed")
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch target is not unique ({count})")
    print(f"OK: {label}")
    return text.replace(old, new, 1)


sv = solver_path.read_text(encoding="utf-8")
sv = replace_once(
    sv,
    "        EnumSort, Datatype,\n",
    "        EnumSort, Datatype, DeclareSort,\n",
    "z3 solver.py import DeclareSort",
)
sv = replace_once(
    sv,
    '        "EnumSort": EnumSort, "Datatype": Datatype,\n',
    '        "EnumSort": EnumSort, "Datatype": Datatype, "DeclareSort": DeclareSort,\n',
    "z3 solver.py exec_globals DeclareSort",
)
sv = replace_once(
    sv,
    "        self.declared_functions: OrderedDict = OrderedDict()\n",
    "        self.declared_functions: OrderedDict = OrderedDict()\n"
    "        self.declared_unknown_sorts: List[str] = []\n",
    "z3 solver.py unknown-sort state",
)
sv = replace_once(
    sv,
    "        self.declared_functions = function_declarations\n\n"
    "    def to_z3_code(self) -> str:\n",
    """        known_sorts = set(enum_sort_declarations) | set(int_sort_declarations)
        known_sorts.update({"bool", "int", "real"})
        unknown_sorts: List[str] = []
        for function_args in function_declarations.values():
            for arg in function_args:
                if arg not in known_sorts and arg not in unknown_sorts:
                    unknown_sorts.append(arg)
        self.declared_unknown_sorts = unknown_sorts

        self.declared_functions = function_declarations

    def to_z3_code(self) -> str:
""",
    "z3 solver.py collect unknown function sorts",
)
sv = replace_once(
    sv,
    """        # Translate functions
        for name, args in self.declared_functions.items():
""",
    """        # Declare custom sorts used by functions but not declared elsewhere.
        for name in self.declared_unknown_sorts:
            declaration_lines.append(
                CodeTranslator.StdCodeLine(
                    f"{name}_sort = DeclareSort('{name}')",
                    CodeTranslator.LineType.DECL,
                )
            )

        # Translate functions
        for name, args in self.declared_functions.items():
""",
    "z3 solver.py emit DeclareSort lines",
)
solver_path.write_text(sv, encoding="utf-8")

s2 = server_path.read_text(encoding="utf-8")
s2 = replace_once(
    s2,
    """# Declarations
Color = EnumSort([red, green, blue])
assign = Function(Object -> Color)
""",
    """# Declarations
Object = EnumSort([obj1, obj2])
Color = EnumSort([red, green, blue])
assign = Function(Object -> Color)
""",
    "z3 server.py documented example",
)
server_path.write_text(s2, encoding="utf-8")

assert "DeclareSort" in sv
assert "self.declared_unknown_sorts" in sv
assert "Object = EnumSort([obj1, obj2])" in s2

print("OK: z3smt-mcp conditional patch completed")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching z3smt-mcp."
