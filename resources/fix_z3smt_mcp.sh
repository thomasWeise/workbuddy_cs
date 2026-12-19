#!/usr/bin/env bash
# Version-agnostic, idempotent patches for z3smt-mcp: MCP SDK compatibility,
# logic-program fixes, and exposure of the delete_session tool.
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
except ImportError:
    supports_callbacks = False

server_path = pathlib.Path(sys.argv[1])
translator_path = pathlib.Path(sys.argv[2])

s = server_path.read_text(encoding="utf-8")

old = """    server = Server("z3smt-mcp", lifespan=server_lifespan)

    @server.list_tools()
    async def list_tools() -> list[Tool]:
        return TOOLS

    @server.call_tool()
    async def call_tool(name: str, arguments: dict[str, Any]) -> list[TextContent]:
        result = await handle_tool_call(name, arguments)
        return [TextContent(type="text", text=result)]

    return server"""

new = """    async def list_tools(ctx, params):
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
    )"""

if not supports_callbacks:
    raise SystemExit(
        "FAIL: installed MCP SDK has no on_list_tools callback support; upgrade or remove this fix"
    )
elif new in s:
    print("OK: z3smt create_server() already adapted to MCP 2.x")
elif old not in s:
    raise SystemExit(
        "FAIL: z3smt create_server() pattern not found; upstream changed, remove/review this fix"
    )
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

# --- expose the upstream delete_session helper as an MCP tool ----------------
if "def delete_session(" not in s2:
    raise SystemExit(
        "FAIL: z3smt delete_session helper missing; upstream changed, review this fix"
    )

if 'name="delete_session"' in s2:
    print("OK: z3smt delete_session tool already present")
else:
    s2 = replace_once(
        s2,
        '''    Tool(
        name="list_sessions",
        description="""List all active solver sessions.""",
        inputSchema={
            "type": "object",
            "properties": {}
        }
    ),
]''',
        '''    Tool(
        name="list_sessions",
        description="""List all active solver sessions.""",
        inputSchema={
            "type": "object",
            "properties": {}
        }
    ),
    Tool(
        name="delete_session",
        description="""Delete a solver session entirely, removing it from the session registry.

The session_id must be supplied explicitly; the default session is never deleted implicitly.
Returns a clear error if the named session does not exist.
""",
        inputSchema={
            "type": "object",
            "properties": {
                "session_id": {
                    "type": "string",
                    "description": "Session identifier to delete (required; no implicit default)"
                }
            },
            "required": ["session_id"]
        }
    ),
]''',
        "z3smt TOOLS delete_session entry",
    )
    s2 = replace_once(
        s2,
        """        elif name == "session_reset":
            session_id = arguments.get("session_id", "default")
            clear_session(session_id)
            return f"Reset session '{session_id}'"

        elif name == "list_sessions":""",
        """        elif name == "session_reset":
            session_id = arguments.get("session_id", "default")
            clear_session(session_id)
            return f"Reset session '{session_id}'"

        elif name == "delete_session":
            session_id = arguments.get("session_id")
            if not session_id:
                return "Error: 'session_id' is required for delete_session; the default session is never deleted implicitly"
            if delete_session(session_id):
                return f"Deleted session '{session_id}'"
            return f"Error: session '{session_id}' does not exist"

        elif name == "list_sessions":""",
        "z3smt handle_tool_call delete_session branch",
    )
    server_path.write_text(s2, encoding="utf-8")

assert "DeclareSort" in sv
assert "self.declared_unknown_sorts" in sv
assert "Object = EnumSort([obj1, obj2])" in s2
assert 'name="delete_session"' in s2
assert 'elif name == "delete_session":' in s2

print("OK: z3smt-mcp conditional patch completed")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching z3smt-mcp comparison rendering."
"${VIRTUAL_ENV}/bin/python3" - "$SERVER" <<'PY'
"""Render Z3's canonical Not(a <= b) comparisons as conventional a > b."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "fix_z3smt_mcp.sh: render Not(a<=b) as a>b"
if text.count(marker) == 1:
    print("OK: z3smt comparison rendering patch already present")
    raise SystemExit(0)
if text.count(marker):
    raise SystemExit("FAIL: z3smt comparison rendering marker is ambiguous")


def replace_once(source, old, new, label):
    """Replace one exact anchor or fail with a clear diagnostic."""
    count = source.count(old)
    if count == 0:
        raise SystemExit(f"FAIL: {label}: patch anchor not found; upstream changed")
    if count != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({count})")
    print(f"OK: {label}")
    return source.replace(old, new, 1)


text = replace_once(
    text,
    """import asyncio
import json
from typing import Any, Optional
""",
    """import asyncio
import json
import re
from typing import Any, Optional
""",
    "z3smt server.py re import",
)
helper = '''# fix_z3smt_mcp.sh: Z3 canonicalises `a > b` to `Not(a <= b)`; restore conventional spelling.
_NOT_LE_RE = re.compile(r"Not\\(\\s*([^()]+?)\\s*<=\\s*([^()]+?)\\s*\\)")
_NOT_GE_RE = re.compile(r"Not\\(\\s*([^()]+?)\\s*>=\\s*([^()]+?)\\s*\\)")


def _restore_numeric_comparisons(text: str) -> str:
    """Rewrite parenthesis-free Z3 comparison atoms back to > / < form."""
    return _NOT_GE_RE.sub(r"\\1 < \\2", _NOT_LE_RE.sub(r"\\1 > \\2", text))


'''
text = replace_once(
    text,
    """def create_variable_declarations(variables: dict[str, str]) -> str:
""",
    helper
    + """def create_variable_declarations(variables: dict[str, str]) -> str:
""",
    "z3smt comparison rendering helper",
)
text = replace_once(
    text,
    """            code = "\\n".join(code_lines)
            result = solve_z3_python(code)
            return result
""",
    """            code = "\\n".join(code_lines)
            result = solve_z3_python(code)
            return _restore_numeric_comparisons(result)  # fix_z3smt_mcp.sh: render Not(a<=b) as a>b
""",
    "z3smt simplify rendering call",
)
path.write_text(text, encoding="utf-8")
if path.read_text(encoding="utf-8").count(marker) != 1:
    raise SystemExit("FAIL: z3smt comparison rendering patch did not land exactly once")
print("OK: z3smt comparisons render as > and <")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching z3smt-mcp."
