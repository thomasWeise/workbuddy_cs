#!/usr/bin/env bash

# Specific tests for the Maven decoder MCP server.
# The shipped configuration disables this server; this check runs only if a
# user enables it.
mcp_specific_maven_decoder_mcp() {
  local name="$1" config="$2"
  if [ -f "${HOME}/.m2/settings.xml" ]; then
    log "  $name: Maven settings present at ${HOME}/.m2/settings.xml"
  else
    skip "$name: Maven settings not present; skipping Maven-specific check"
  fi

  # The decoder cache must resolve to the same real directory as ~/.m2.
  "${VIRTUAL_ENV}/bin/python3" - "$config" <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access
import json
import os
import sys
from pathlib import Path

config = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
env = config.get("env")
if not isinstance(env, dict):
    raise SystemExit("FAIL: Maven MCP environment block not found")
expected = str(Path(os.environ["HOME"]) / ".m2" / "repository")
if env.get("MAVEN_REPOSITORY") != expected:
    raise SystemExit("FAIL: MAVEN_REPOSITORY is not unified")
if env.get("MAVEN_DECODER_CACHE_DIR") != expected:
    raise SystemExit("FAIL: MAVEN_DECODER_CACHE_DIR is not unified")
print("OK: Maven MCP roots are unified")
PY

  if mcp_has_tool "$config" search_maven_central; then
    log "TEST: $name specific search_maven_central via python"
    mcp_call python "$config" tool search_maven_central \
      '{"query":"xmlpull","limit":3}' || return 1
    mcp_result_contains 'xmlpull' || return 1
    mcp_result_contains 'central.sonatype.com' || return 1
    mcp_result_not_contains 'Read timed out' || return 1
  fi

  if mcp_has_tool "$config" extract_class_info; then
    log "TEST: $name specific extract_class_info via python"
    mcp_call python "$config" tool extract_class_info '{"class_pattern":".*"}' || return 1
    mcp_result_not_contains 'nothing to repeat' || return 1
  elif mcp_has_tool "$config" decode_pom; then
    log "TEST: $name specific decode_pom via python"
    mcp_call python "$config" tool decode_pom '{}' || return 1
  else
    skip "$name: no known Maven-specific tool advertised; using generic checks"
  fi

  if mcp_has_tool "$config" list_artifacts; then
    local fixture="${HOME}/.m2/repository/org/wb/selftest/multi/1.0"
    mkdir -p "$fixture"
    : > "$fixture/multi-1.0.jar"
    log "TEST: $name specific list_artifacts with multi-segment group"
    mcp_call python "$config" tool list_artifacts \
      '{"group_id":"org.wb.selftest","limit":5}' || {
      rm -rf "${HOME}/.m2/repository/org/wb/selftest"
      return 1
    }
    mcp_result_contains 'org.wb.selftest' || {
      rm -rf "${HOME}/.m2/repository/org/wb/selftest"
      return 1
    }
    rm -rf "${HOME}/.m2/repository/org/wb/selftest"
  fi
}

# This regression can run even when the server is disabled in the MCP config.
# It exercises the two patched code paths directly and never uses the network.
mcp_specific_maven_decoder_fix() {
  local name="${1:-maven-decoder-mcp}"
  if [ "${MAVEN_DECODER_FIX_TESTED:-0}" = "1" ]; then
    return 0
  fi
  export MAVEN_DECODER_FIX_TESTED=1

  log "TEST: $name patch regressions for H3 and H5"
  "${VIRTUAL_ENV}/bin/python3" - <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: D100, D103, E402, E501, LN001, LN002, PT018, TRY003
# pylint: disable=line-too-long,missing-module-docstring,missing-function-docstring
# pylint: disable=redefined-outer-name,invalid-name,no-member,no-value-for-parameter
# pylint: disable=protected-access,wrong-import-position
"""Verify the Maven decoder H3 and H5 patches directly."""

import asyncio
import json
import tempfile
from pathlib import Path

import maven_decoder_mcp.maven_decoder_server as module

source_path = Path(module.__file__)
source = source_path.read_text(encoding="utf-8")
marker = "WORKBUDDY_MAVEN_DECODER_FIX"
if source.count(marker) != 2:
    raise SystemExit(f"FAIL: expected two {marker} markers in {source_path}")

java_source = """public class Greeter {
    public static void greet() { System.out.println("hi"); }
    public static void main(String[] args) {
        greet();
    }
    private synchronized int add(int a, int b) {
        return a + b;
    }
}
"""

with tempfile.TemporaryDirectory(prefix="maven-decoder-verify-") as tmp:
    root = Path(tmp)
    version_dir = root / "org" / "wb" / "selftest" / "demo" / "1.0"
    version_dir.mkdir(parents=True)
    (version_dir / "demo-1.0.jar").write_bytes(b"")
    (version_dir / "demo-1.0-sources.jar").write_bytes(b"")
    server = object.__new__(module.MavenDecoderServer)
    server.maven_home = root
    payload = json.loads(
        asyncio.run(server._list_artifacts(group_id="org.wb.selftest"))[0].text
    )
    if payload["total_found"] != 1:
        raise SystemExit(f"FAIL: H3 total_found wrong: {payload!r}")
    item = payload["artifacts"][0]
    expected = ("org.wb.selftest", "demo", "1.0")
    actual = (item["group_id"], item["artifact_id"], item["version"])
    if actual != expected:
        raise SystemExit(f"FAIL: H3 coordinates wrong: {actual!r}")
    if len(item["jar_files"]) != 2:
        raise SystemExit(f"FAIL: H3 jar aggregation wrong: {item!r}")

methods = server._extract_methods_from_source(java_source)
by_name = {method["name"]: method for method in methods}
if set(by_name) != {"greet", "main", "add"}:
    raise SystemExit(f"FAIL: H5 method set wrong: {list(by_name)!r}")
greet = by_name["greet"]
if greet["modifiers"] != "public static" or greet["return_type"] != "void":
    raise SystemExit(f"FAIL: H5 modifiers wrong: {greet!r}")
if greet["start_line"] != 2 or greet["end_line"] != 2:
    raise SystemExit(f"FAIL: H5 greet span wrong: {greet!r}")
if "System.out.println(\"hi\");" not in greet["body"]:
    raise SystemExit(f"FAIL: H5 greet body wrong: {greet!r}")
main = by_name["main"]
if main["end_line"] != 5 or "greet();" not in main["body"]:
    raise SystemExit(f"FAIL: H5 multiline body wrong: {main!r}")
add = by_name["add"]
if add["modifiers"] != "private synchronized" or add["return_type"] != "int":
    raise SystemExit(f"FAIL: H5 multiple modifiers wrong: {add!r}")
filtered = server._extract_methods_from_source(java_source, method_pattern="^add$")
if [method["name"] for method in filtered] != ["add"]:
    raise SystemExit(f"FAIL: H5 method_pattern wrong: {filtered!r}")
javap_source = """public interface javax.inject.Provider<T extends java.lang.Object>
{
  public abstract T get();
    descriptor: ()Ljava/lang/Object;
  public static java.lang.String clean(java.lang.String);
    descriptor: (Ljava/lang/String;)Ljava/lang/String;
}
"""
javap_by_name = {
    method["name"]: method
    for method in server._extract_methods_from_source(javap_source)
}
if set(javap_by_name) != {"get", "clean"}:
    raise SystemExit(f"FAIL: H5 javap/interface methods wrong: {list(javap_by_name)!r}")
if javap_by_name["get"]["modifiers"] != "public abstract":
    raise SystemExit(f"FAIL: H5 abstract modifiers wrong: {javap_by_name['get']!r}")
if javap_by_name["get"]["start_line"] != javap_by_name["get"]["end_line"]:
    raise SystemExit(f"FAIL: H5 declaration span wrong: {javap_by_name['get']!r}")
if javap_by_name["clean"]["return_type"] != "java.lang.String":
    raise SystemExit(f"FAIL: H5 qualified return type wrong: {javap_by_name['clean']!r}")
print("OK: Maven decoder H3 and H5 regressions passed")
PY
}
