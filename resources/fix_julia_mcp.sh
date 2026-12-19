#!/usr/bin/env bash
# Add explicit Julia MCP session deletion and purge residual registries.
# The upstream restart only removes the live session and leaves lock and log
# entries behind, so list_sessions cannot be fully cleaned through the API.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
[ -n "${HOME:-}" ] || fail "HOME is not set"

SERVER="${HOME}/.local/share/julia-mcp/server.py"
[ -f "$SERVER" ] || fail "julia-mcp server.py not found at $SERVER"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching julia-mcp session lifecycle."
"${VIRTUAL_ENV}/bin/python3" - "$SERVER" <<'PY'
"""Add a full session purge and a julia_delete_session MCP tool."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "fix_julia_mcp.sh: explicit session deletion"
count = text.count(marker)
if count == 2:
    print("OK: julia-mcp session deletion patch already present")
    raise SystemExit(0)
if count:
    raise SystemExit(
        f"FAIL: julia-mcp session deletion marker count is {count}, expected 2"
    )


def replace_once(source, old, new, label):
    """Replace one exact anchor or fail with a clear diagnostic."""
    found = source.count(old)
    if found == 0:
        raise SystemExit(f"FAIL: {label}: patch anchor not found; upstream changed")
    if found != 1:
        raise SystemExit(f"FAIL: {label}: patch anchor is not unique ({found})")
    print(f"OK: {label}")
    return source.replace(old, new, 1)


restart_old = '''    async def restart(self, env_path: str | None) -> bool:
        """Kill the session for `env_path`, returning True if one was found."""
        key = self._key(env_path)
        if key in self._sessions:
            await self._sessions[key].kill()
            del self._sessions[key]
            return True
        return False
'''
restart_new = '''    async def _purge(self, key: str) -> bool:
        """Remove every registry entry for `key`, returning True if a session existed.
        # fix_julia_mcp.sh: explicit session deletion
        """
        session = self._sessions.pop(key, None)
        self._create_locks.pop(key, None)
        log_file = self._log_files.pop(key, None)
        if log_file is not None:
            try:
                log_file.close()
            except Exception:
                pass
        if session is None:
            return False
        await session.kill()
        return True

    async def restart(self, env_path: str | None) -> bool:
        """Kill and fully unregister the session for `env_path`."""
        return await self._purge(self._key(env_path))

    async def delete_session(self, env_path: str | None) -> bool:
        """Delete a Julia session entirely, including lock and log registrations.
        # fix_julia_mcp.sh: explicit session deletion
        """
        return await self._purge(self._key(env_path))
'''
text = replace_once(text, restart_old, restart_new, "julia-mcp SessionManager purge")
tool_old = """@mcp.tool()
async def julia_list_sessions() -> str:
"""
tool_new = '''@mcp.tool()
async def julia_delete_session(env_path: str | None = None) -> str:
    """Delete a Julia session entirely. Omit env_path for the temporary session."""
    label = env_path if env_path is not None else "temporary"
    if await manager.delete_session(env_path):
        return f"Deleted Julia session (env_path={label})."
    return f"No active Julia session for env_path={label} — nothing to delete."


@mcp.tool()
async def julia_list_sessions() -> str:
'''
text = replace_once(text, tool_old, tool_new, "julia_delete_session tool")
path.write_text(text, encoding="utf-8")
updated = path.read_text(encoding="utf-8")
if updated.count(marker) != 2:
    raise SystemExit("FAIL: julia-mcp session deletion patch did not land twice")
print("OK: julia-mcp exposes julia_delete_session")
PY

grep -Fq 'fix_julia_mcp.sh: explicit session deletion' "$SERVER" \
  || fail "julia-mcp session deletion patch did not land"
[ "$(grep -c 'fix_julia_mcp.sh: explicit session deletion' "$SERVER")" -eq 2 ] \
  || fail "julia-mcp session deletion marker count is not two"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching julia-mcp session lifecycle."
