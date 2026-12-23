#!/bin/bash -
# Patch maven_decoder_mcp for recursive artifact listing and robust Java method parsing.
# Both replacements are span-exact between unique anchors and fail if anchors drift.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
TARGET="$VENV_SITE/maven_decoder_mcp/maven_decoder_server.py"
MARKER="WORKBUDDY_MAVEN_DECODER_FIX"

log "Patching maven_decoder_mcp in $TARGET."
[ -f "$TARGET" ] || fail "maven_decoder_server.py not found at $TARGET"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_1_list_artifacts_anchor.regex" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_1_list_artifacts_replacement.regex" \
  --omit-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker '# WORKBUDDY_MAVEN_DECODER_FIX: walk jars recursively to support multi-segment groups.' \
  --label 'list artifacts' \
  || fail "patch failed: list artifacts"

/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_2_extract_methods_anchor.regex" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_2_extract_methods_replacement.regex" \
  --omit-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker 'WORKBUDDY_MAVEN_DECODER_FIX: accept multiple modifiers, qualified' \
  --label 'extract methods' \
  || fail "patch failed: extract methods"

[ "$(grep -cF "$MARKER" "$TARGET")" -ge 2 ] || fail "maven_decoder patch did not land"

log "Patching maven_decoder interface and abstract method declarations in $TARGET."
/bin/bash "$PATCH_SH" \
  "$TARGET" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_3_interface_abstract_regex_anchor.txt" \
  "${PATCH_DIR}/fix_maven_decoder/TARGET/fix_maven_decoder_TARGET_3_interface_abstract_regex_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_MAVEN_DECODER_FIX: accept multiple modifiers, qualified' \
  --label 'interface abstract regex' \
  || fail "patch failed: interface abstract regex"

grep -Fq 'WORKBUDDY_MAVEN_DECODER_FIX: accept multiple modifiers, qualified' "$TARGET" \
  || fail "maven_decoder interface/abstract method patch did not land"

log "Running maven_decoder functional smoke test."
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

JAVAP_SOURCE = """public interface javax.inject.Provider<T extends java.lang.Object>
{
  public abstract T get();
    descriptor: ()Ljava/lang/Object;
  public static java.lang.String clean(java.lang.String);
    descriptor: (Ljava/lang/String;)Ljava/lang/String;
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
        "org.slf4j",
        "slf4j-api",
        "1.7.36",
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
if (
    'System.out.println("hi");' not in greet["body"]
    or greet["signature"] not in greet["body"]
):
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
javap_methods = {
    m["name"]: m for m in server._extract_methods_from_source(JAVAP_SOURCE)
}
if set(javap_methods) != {"get", "clean"}:
    raise SystemExit(f"FAIL: javap/interface methods missing: {list(javap_methods)!r}")
if javap_methods["get"]["modifiers"] != "public abstract":
    raise SystemExit(f"FAIL: abstract modifiers wrong: {javap_methods['get']!r}")
if javap_methods["get"]["start_line"] != javap_methods["get"]["end_line"]:
    raise SystemExit(f"FAIL: declaration line span wrong: {javap_methods['get']!r}")
if javap_methods["clean"]["return_type"] != "java.lang.String":
    raise SystemExit(f"FAIL: qualified return type wrong: {javap_methods['clean']!r}")
print("OK: maven_decoder H3 and H5 smoke tests passed")
PY

log "Done patching maven_decoder_mcp."
