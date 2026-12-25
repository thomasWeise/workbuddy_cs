#!/usr/bin/env bash
# Fail-fast patches for mcp-latex-server: allow several base directories.
# The shared /workspace stays the primary root, while the agent workspace can
# be added through extra entries in LATEX_SERVER_BASE_PATH.
# Relative paths, snapshots and templates keep using the primary root.
# The first argument may override the source package directory during the build.
# Every patch is anchored and idempotent.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/resources/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"
[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
PYTHON="${VIRTUAL_ENV}/bin/python3"
[ -x "$PYTHON" ] || fail "venv python3 not found at $PYTHON"

VENV_SITE="$(venv_site "$PYTHON")"
PKG="${1:-${VENV_SITE}/latex_server/src/mcp_latex_server}"
SERVER_SRC="${PKG}/server.py"
AUTHORING_SRC="${PKG}/authoring.py"
PROJECT_SRC="${PKG}/project.py"
PATCH_ROOT="${PATCH_DIR}/install_latex_mcp"

for source_file in "$SERVER_SRC" "$AUTHORING_SRC" "$PROJECT_SRC"; do
  [ -f "$source_file" ] || fail "mcp_latex_server source file is missing: $source_file"
done

patch_one() {
  local target="$1"
  local directory="$2"
  local stem="$3"
  local marker="$4"
  local label="$5"
  /bin/bash "$PATCH_SH" \
    "$target" \
    "${PATCH_ROOT}/${directory}/${stem}_anchor.txt" \
    "${PATCH_ROOT}/${directory}/${stem}_replacement.txt" \
    --include-trailing-newline \
    --marker "$marker" \
    --label "$label" \
    || fail "patch failed: $label"
}

log "Patching mcp-latex-server for multiple base directories in $PKG."
patch_one "$SERVER_SRC" SERVER_SRC \
  install_latex_mcp_SERVER_SRC_3_base_paths \
  'install_latex_mcp.sh: multiple base directories.' 'base path configuration'
patch_one "$SERVER_SRC" SERVER_SRC \
  install_latex_mcp_SERVER_SRC_4_path_security \
  'def base_for(path: Path) -> Path | None:' 'path security'
patch_one "$SERVER_SRC" SERVER_SRC \
  install_latex_mcp_SERVER_SRC_5_list_relative \
  'candidate.relative_to(base_for(resolved) or BASE_PATH)' 'list relative paths'
patch_one "$SERVER_SRC" SERVER_SRC \
  install_latex_mcp_SERVER_SRC_6_base_log \
  'logger.info("Base directories: %s"' 'base directory log'
patch_one "$AUTHORING_SRC" AUTHORING_SRC \
  install_latex_mcp_AUTHORING_SRC_4_relative \
  'base = server.base_for(path)' 'authoring relative paths'
patch_one "$PROJECT_SRC" PROJECT_SRC \
  install_latex_mcp_PROJECT_SRC_1_relative \
  'base = server.base_for(path) or base' 'project relative paths'

grep -Fq 'BASE_PATHS = tuple(_configured_base_paths())' "$SERVER_SRC" \
  || fail "multi-root configuration patch did not land in server.py"
grep -Fq 'def base_for(path: Path) -> Path | None:' "$SERVER_SRC" \
  || fail "multi-root resolver patch did not land in server.py"

# Exercise the patched package from a clean interpreter with two roots.
"${PYTHON}" - "$PKG" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import os
import pathlib
import sys
import tempfile

package = pathlib.Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory(prefix="latex_mcp_roots_") as tmp:
    outer = pathlib.Path(tmp).resolve()
    primary = outer / "workspace"
    extra = outer / "agent"
    primary.mkdir()
    extra.mkdir()
    os.environ["LATEX_SERVER_BASE_PATH"] = f"{primary}{os.pathsep}{extra}"
    sys.path.insert(0, str(package.parent))
    from mcp_latex_server import server  # type: ignore[import-untyped]

    if tuple(server.BASE_PATHS) != (primary, extra):
        raise SystemExit("FAIL: base paths were not parsed from the environment")
    if server.BASE_PATH != primary:
        raise SystemExit("FAIL: /workspace equivalent is not the primary root")
    inside = primary / "a.tex"
    if server.get_safe_path(str(inside)) != inside:
        raise SystemExit("FAIL: primary root path was rejected")
    agent_file = extra / "b.tex"
    if server.get_safe_path(str(agent_file)) != agent_file:
        raise SystemExit("FAIL: extra root path was rejected")
    if server.base_for(agent_file) != extra:
        raise SystemExit("FAIL: base_for returned the wrong root")
    if server.get_safe_path("c.tex") != primary / "c.tex":
        raise SystemExit("FAIL: relative path did not resolve in the primary root")
    try:
        server.get_safe_path(str(outer / "outside.tex"))
    except server.PathSecurityError:
        pass
    else:
        raise SystemExit("FAIL: path outside all roots was accepted")

    from mcp_latex_server import authoring, project

    if authoring._relative(agent_file) != "b.tex":
        raise SystemExit("FAIL: authoring relative path used the wrong root")
    if project._relative(agent_file, primary) != "b.tex":
        raise SystemExit("FAIL: project relative path used the wrong root")
print("OK: mcp-latex-server multiple base directories verified")
PY

log "Done patching mcp-latex-server base directories."
