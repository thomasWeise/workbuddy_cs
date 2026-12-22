#!/bin/bash -
# Patch maven_decoder_mcp for recursive artifact listing and robust Java method parsing.
# Both replacements are span-exact between unique anchors and fail if anchors drift.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
TARGET="$VENV_SITE/maven_decoder_mcp/maven_decoder_server.py"
MARKER="WORKBUDDY_MAVEN_DECODER_FIX"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching maven_decoder_mcp in $TARGET."
[ -f "$TARGET" ] || fail "maven_decoder_server.py not found at $TARGET"

"${VIRTUAL_ENV}/bin/python3" - "$TARGET" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, LN002, TRY003
# pylint: disable=line-too-long
"""Patch H3 and H5 in maven_decoder_server.py using exact span anchors."""

import pathlib
import sys

MARKER = "WORKBUDDY_MAVEN_DECODER_FIX"
LIST_START = "    async def _list_artifacts(self,"
LIST_END = "    def _path_to_group_id(self, path: Path) -> str:"
LIST_OLD_BODY = "group_dirs = [p for p in self.maven_home.iterdir() if p.is_dir()]"
METHODS_START = "    def _extract_methods_from_source(self, source_code: str,"
METHODS_END = "    async def _extract_source_code_internal(self, jar_path: Path, class_name: str) -> Optional[str]:"
METHODS_OLD_BODY = "method_pattern_regex = re.compile("

LIST_REPLACEMENT = '''    async def _list_artifacts(self, group_id: Optional[str] = None,
                              artifact_id: Optional[str] = None,
                              version: Optional[str] = None,
                              limit: int = 50,
                              page: int = 1,
                              items_per_page: int = 20) -> List[TextContent]:
        """List Maven artifacts with optional filtering."""
        # WORKBUDDY_MAVEN_DECODER_FIX: walk jars recursively to support multi-segment groups.
        try:
            artifacts_by_key: Dict[tuple, Dict[str, Any]] = {}
            for jar_path in sorted(self.maven_home.rglob("*.jar")):
                version_dir = jar_path.parent
                artifact_dir = version_dir.parent
                group_path = version_dir.parent.parent
                if not group_path.is_relative_to(self.maven_home) or group_path == self.maven_home:
                    continue
                candidate_group = self._path_to_group_id(group_path)
                candidate_artifact = artifact_dir.name
                candidate_version = version_dir.name
                if group_id and group_id not in candidate_group:
                    continue
                if artifact_id and artifact_id not in candidate_artifact:
                    continue
                if version and version not in candidate_version:
                    continue
                key = (candidate_group, candidate_artifact, candidate_version)
                entry = artifacts_by_key.get(key)
                if entry is None:
                    entry = {
                        "group_id": candidate_group,
                        "artifact_id": candidate_artifact,
                        "version": candidate_version,
                        "jar_files": [],
                        "path": str(version_dir),
                    }
                    artifacts_by_key[key] = entry
                entry["jar_files"].append(jar_path.name)
            result = {
                "total_found": len(artifacts_by_key),
                "artifacts": list(artifacts_by_key.values())[:limit],
            }
            logger.info(f"Found {len(artifacts_by_key)} artifacts matching criteria")
            return [TextContent(type="text", text=json.dumps(result, indent=2))]
        except Exception as e:
            return [TextContent(type="text", text=f"Error listing artifacts: {str(e)}")]

'''

METHODS_REPLACEMENT = '''    def _extract_methods_from_source(self, source_code: str,
                                     method_pattern: Optional[str] = None,
                                     max_methods: int = 10) -> List[Dict[str, Any]]:
        """Extract method information from Java source code."""
        # WORKBUDDY_MAVEN_DECODER_FIX: accept multiple modifiers and balance braces from signature.
        method_re = re.compile(
            r"^\\s*((?:(?:public|private|protected|static|final|abstract|synchronized|native|default)\\s+)*)"
            r"(?:<[^>]+>\\s+)?"
            r"([A-Za-z_]\\w*(?:<[^>]*>)?(?:\\[\\])?)\\s+"
            r"([A-Za-z_]\\w*)\\s*\\([^)]*\\)\\s*(?:throws\\s+[\\w.,\\s]+)?\\{"
        )
        methods: List[Dict[str, Any]] = []
        lines = source_code.split("\\n")
        index = 0
        while index < len(lines):
            line = lines[index]
            stripped = line.strip()
            if not stripped or stripped.startswith(("//", "/*", "*", "@")):
                index += 1
                continue
            match = method_re.match(line)
            if not match:
                index += 1
                continue
            modifiers = match.group(1).strip()
            return_type = match.group(2)
            name = match.group(3)
            if method_pattern and not re.search(method_pattern, name):
                index += 1
                continue
            body_lines = [line]
            brace_count = line.count("{") - line.count("}")
            cursor = index + 1
            while brace_count > 0 and cursor < len(lines):
                body_lines.append(lines[cursor])
                brace_count += lines[cursor].count("{") - lines[cursor].count("}")
                cursor += 1
            methods.append({
                "name": name,
                "return_type": return_type,
                "modifiers": modifiers,
                "signature": stripped,
                "start_line": index + 1,
                "end_line": cursor,
                "body": "\\n".join(body_lines),
            })
            index = cursor
            if len(methods) >= max_methods:
                break
        return methods

'''


def replace_span_once(text: str, start: str, end: str, replacement: str, label: str) -> str:
    """Replace the region between two unique anchors and abort on anchor drift."""
    start_count = text.count(start)
    if start_count != 1:
        raise SystemExit(f"FAIL: {label} start anchor found {start_count} times; expected exactly 1")
    end_count = text.count(end)
    if end_count != 1:
        raise SystemExit(f"FAIL: {label} end anchor found {end_count} times; expected exactly 1")
    head, rest = text.split(start, 1)
    _, tail = rest.split(end, 1)
    return head + replacement + end + tail


path = pathlib.Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
if MARKER in source:
    if source.count(MARKER) != 2 or LIST_OLD_BODY in source or METHODS_OLD_BODY in source:
        raise SystemExit("FAIL: partial or inconsistent maven_decoder fix detected")
    print("OK: maven_decoder fix already present")
    raise SystemExit(0)
source = replace_span_once(source, LIST_START, LIST_END, LIST_REPLACEMENT, "_list_artifacts")
source = replace_span_once(
    source, METHODS_START, METHODS_END, METHODS_REPLACEMENT, "_extract_methods_from_source"
)
path.write_text(source, encoding="utf-8")
print("OK: maven_decoder fix applied")
PY

[ "$(grep -cF "$MARKER" "$TARGET")" -ge 2 ] || fail "maven_decoder patch did not land"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Running maven_decoder functional smoke test."
"${VIRTUAL_ENV}/bin/python3" - "$VENV_SITE" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E402, E501, LN001, LN002, TRY003
# pylint: disable=line-too-long,wrong-import-position
"""Smoke test H3 artifact listing and H5 Java method extraction without network calls."""

import asyncio
import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, sys.argv[1])

from maven_decoder_mcp.maven_decoder_server import MavenDecoderServer

# pylint: disable=protected-access

JAVA_SOURCE = """public class Greeter {
    public static void greet() { System.out.println("hi"); }
    public static void main(String[] a) { greet(); }
    public static void multi() {
        if (true) {
            System.out.println("nested");
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="fix_maven_decoder_") as tmp:
    repo = Path(tmp)
    version_dir = repo / "org" / "slf4j" / "slf4j-api" / "1.7.36"
    version_dir.mkdir(parents=True)
    (version_dir / "slf4j-api-1.7.36.jar").write_bytes(b"")
    (version_dir / "slf4j-api-1.7.36-sources.jar").write_bytes(b"")
    server = object.__new__(MavenDecoderServer)
    server.maven_home = repo
    listed = asyncio.run(server._list_artifacts(group_id="org.slf4j"))
    payload = json.loads(listed[0].text)
    if payload["total_found"] != 1 or len(payload["artifacts"]) != 1:
        raise SystemExit(f"FAIL: deduplicated listing wrong: {payload!r}")
    item = payload["artifacts"][0]
    if (item["group_id"], item["artifact_id"], item["version"]) != (
        "org.slf4j", "slf4j-api", "1.7.36",
    ):
        raise SystemExit(f"FAIL: multi-segment group not reconstructed: {item!r}")
    if len(item["jar_files"]) != 2:
        raise SystemExit(f"FAIL: jar files not aggregated: {item!r}")
    limited = asyncio.run(server._list_artifacts(group_id="org.slf4j", limit=1))
    if len(json.loads(limited[0].text)["artifacts"]) != 1:
        raise SystemExit("FAIL: limit was not honoured")

methods = server._extract_methods_from_source(JAVA_SOURCE)
by_name = {method["name"]: method for method in methods}
if set(by_name) != {"greet", "main", "multi"}:
    raise SystemExit(f"FAIL: unexpected methods extracted: {list(by_name)!r}")
greet = by_name["greet"]
if (greet["start_line"], greet["end_line"]) != (2, 2):
    raise SystemExit(f"FAIL: greet line span wrong: {greet!r}")
if greet["modifiers"] != "public static" or greet["return_type"] != "void":
    raise SystemExit(f"FAIL: greet modifiers or return type wrong: {greet!r}")
if 'System.out.println("hi");' not in greet["body"] or greet["signature"] not in greet["body"]:
    raise SystemExit(f"FAIL: greet body missing signature or statement: {greet!r}")
main = by_name["main"]
if (main["start_line"], main["end_line"]) != (3, 3) or "greet();" not in main["body"]:
    raise SystemExit(f"FAIL: main method wrong: {main!r}")
multi = by_name["multi"]
if (multi["start_line"], multi["end_line"]) != (4, 8):
    raise SystemExit(f"FAIL: multi method line span wrong: {multi!r}")
filtered = server._extract_methods_from_source(JAVA_SOURCE, method_pattern="^main$")
if [method["name"] for method in filtered] != ["main"]:
    raise SystemExit(f"FAIL: method_pattern filter failed: {filtered!r}")
print("OK: maven_decoder H3 and H5 smoke tests passed")
PY

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching maven_decoder_mcp."
