#!/usr/bin/env bash
# Make mcp-server-git's git_branch tool accept calls without branch_type.
# Upstream declares branch_type as required even though listing local branches
# is the natural default, so agents cannot call git_branch with only repo_path.
# Defaulting branch_type to 'local' keeps tools/list and runtime in agreement.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"

SERVER="$(venv_site)/mcp_server_git/server.py"
[ -f "$SERVER" ] || fail "mcp_server_git/server.py not found at $SERVER"

MARKER='fix_mcp_server_git.sh: branch_type defaults to local'

log "Patching mcp-server-git git_branch default."
if ! grep -Fq "$MARKER" "$SERVER"; then
  /bin/bash "$PATCH_SH" \
    "$SERVER" \
    "${PATCH_DIR}/fix_mcp_server_git/SERVER/fix_mcp_server_git_SERVER_1_branch_type_default_anchor.txt" \
    "${PATCH_DIR}/fix_mcp_server_git/SERVER/fix_mcp_server_git_SERVER_1_branch_type_default_replacement.txt" \
    --include-trailing-newline \
    --marker "$MARKER" \
    --label 'git_branch default branch_type' \
    || fail "patch failed: git_branch default branch_type"
fi

grep -Fq "$MARKER" "$SERVER" \
  || fail "mcp-server-git git_branch patch did not land"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/fix_mcp_server_git.XXXXXX")" || fail "cannot create temp directory"
trap 'rm -rf "$WORK"' EXIT
git -C "$WORK" init -q || fail "could not initialize temporary git repository"
git -C "$WORK" config user.email verifier@example.invalid
git -C "$WORK" config user.name 'MCP Verifier'
printf 'hello\n' > "$WORK/hello.txt"
git -C "$WORK" add hello.txt
git -C "$WORK" commit -q -m 'initial commit'

"${VIRTUAL_ENV}/bin/python3" - "$WORK" <<'PY' || fail "git_branch default smoke test failed"
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
import asyncio
import sys

from mcp.types import CallToolResult, TextContent
from mcp_server_git import server as git_server


async def main() -> None:
    """Check that git_branch has an optional branch_type and lists local branches."""
    srv = git_server.create_server(None)
    tools = await srv.list_tools()
    branch_tool = next(tool for tool in tools if tool.name == "git_branch")
    required = branch_tool.input_schema.get("required", [])
    if "branch_type" in required:
        raise SystemExit(f"FAIL: branch_type is still required: {required}")
    result = await srv.call_tool("git_branch", {"repo_path": sys.argv[1]})
    if not isinstance(result, CallToolResult) or result.is_error:
        raise SystemExit(f"FAIL: git_branch without branch_type failed: {result}")
    text = "\n".join(item.text for item in result.content if isinstance(item, TextContent))
    if "main" not in text and "master" not in text:
        raise SystemExit(f"FAIL: git_branch returned no local branch: {text}")
    print("OK: git_branch defaults branch_type to local")


asyncio.run(main())
PY

log "Done patching mcp-server-git git_branch default."
