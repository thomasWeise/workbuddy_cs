#!/usr/bin/env python3
# ruff: noqa: RUF100
# flake8: noqa
# pylint: disable=line-too-long,missing-function-docstring
# pylint: disable=too-many-instance-attributes,consider-using-with
# pylint: disable=broad-exception-caught
"""Exhaustive semantic tests for the Scholar MCP server."""
from __future__ import annotations

import argparse
import json
import os
import select
import subprocess
import sys
import tempfile
import threading
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any

EXPECTED_TOOLS = {
    "scholar_feature_menu",
    "scholar_journal_match",
    "scholar_meta_analysis",
    "scholar_network_plot",
    "scholar_paper_meta",
    "scholar_plot",
    "scholar_pubmed_search",
    "scholar_refs",
    "scholar_sample_size",
    "scholar_stats",
    "scholar_table_one",
}

STATS_RECORDS: list[dict[str, Any]] = [
    {"group": "A", "outcome": 1.0, "x": 1.0, "y": 2.0, "cat": "a", "binary": 0, "duration": 1.0, "event": 1},
    {"group": "A", "outcome": 2.0, "x": 2.0, "y": 3.0, "cat": "b", "binary": 1, "duration": 2.0, "event": 1},
    {"group": "A", "outcome": 3.0, "x": 3.0, "y": 4.0, "cat": "a", "binary": 0, "duration": 3.0, "event": 0},
    {"group": "A", "outcome": 4.0, "x": 4.0, "y": 5.0, "cat": "b", "binary": 1, "duration": 4.0, "event": 1},
    {"group": "B", "outcome": 5.0, "x": 5.0, "y": 4.0, "cat": "a", "binary": 0, "duration": 5.0, "event": 1},
    {"group": "B", "outcome": 6.0, "x": 6.0, "y": 5.0, "cat": "b", "binary": 1, "duration": 6.0, "event": 0},
    {"group": "B", "outcome": 7.0, "x": 7.0, "y": 6.0, "cat": "a", "binary": 0, "duration": 7.0, "event": 1},
    {"group": "B", "outcome": 8.0, "x": 8.0, "y": 7.0, "cat": "b", "binary": 1, "duration": 8.0, "event": 1},
    {"group": "C", "outcome": 9.0, "x": 9.0, "y": 8.0, "cat": "a", "binary": 0, "duration": 9.0, "event": 0},
    {"group": "C", "outcome": 10.0, "x": 10.0, "y": 9.0, "cat": "b", "binary": 1, "duration": 10.0, "event": 1},
    {"group": "C", "outcome": 11.0, "x": 11.0, "y": 10.0, "cat": "a", "binary": 0, "duration": 11.0, "event": 1},
    {"group": "C", "outcome": 12.0, "x": 12.0, "y": 11.0, "cat": "b", "binary": 1, "duration": 12.0, "event": 0},
]

TWO_GROUP_RECORDS = [row for row in STATS_RECORDS if row["group"] in {"A", "B"}]

NETWORK_NODES = [
    {"id": "a", "label": "Alpha", "group": "g1"},
    {"id": "b", "label": "Beta", "group": "g1"},
    {"id": "c", "label": "Gamma", "group": "g2"},
]

NETWORK_EDGES = [
    {"source": "a", "target": "b", "weight": 2.0},
    {"source": "b", "target": "c", "weight": 1.5},
    {"source": "a", "target": "c", "weight": 0.5},
]

META_STUDIES = [
    {"label": "Study A", "effect": 0.20, "standard_error": 0.10},
    {"label": "Study B", "effect": 0.50, "standard_error": 0.12},
    {"label": "Study C", "effect": 0.80, "standard_error": 0.15},
]


class CaseFailure(Exception):
    """Raised when one semantic assertion fails."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise CaseFailure(message)


def is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def assert_file(value: Any, label: str) -> None:
    require(isinstance(value, str), f"{label} is not a path: {value!r}")
    path = Path(value)
    require(path.is_file(), f"{label} does not exist: {value!r}")
    require(path.stat().st_size > 20, f"{label} is unexpectedly small: {path.stat().st_size}")


class MCPClient:
    """Minimal newline-delimited JSON-RPC stdio client."""

    def __init__(self, config_path: Path, output_dir: Path, timeout: float = 60.0) -> None:
        config = json.loads(config_path.read_text(encoding="utf-8"))
        self.server = str(config.get("serverName", "scholar"))
        self.command = os.path.expandvars(str(config["command"]))
        self.args = [os.path.expandvars(str(item)) for item in config.get("args", [])]
        self.timeout = timeout
        self.env = dict(os.environ)
        for key, value in config.get("env", {}).items():
            self.env[str(key)] = os.path.expandvars(str(value))
        self.env["SCHOLAR_OUTPUT_DIR"] = str(output_dir)
        self._buffer = bytearray()
        self._stderr: list[str] = []
        self._next_id = 0
        self.proc = subprocess.Popen(
            [self.command, *self.args],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=self.env,
            text=False,
        )
        self._stderr_thread = threading.Thread(target=self._drain_stderr, daemon=True)
        self._stderr_thread.start()

    def _drain_stderr(self) -> None:
        if self.proc.stderr is None:
            return
        self._stderr.append(self.proc.stderr.read().decode("utf-8", "replace"))

    def _read_line(self, deadline: float) -> str:
        if self.proc.stdout is None:
            raise CaseFailure("server stdout is unavailable")
        while b"\n" not in self._buffer:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise CaseFailure("timed out waiting for server output")
            ready, _, _ = select.select([self.proc.stdout.fileno()], [], [], remaining)
            if not ready:
                continue
            chunk = os.read(self.proc.stdout.fileno(), 65536)
            if not chunk:
                stderr_tail = "".join(self._stderr)[-2000:]
                raise CaseFailure(f"server closed stdout; stderr={stderr_tail!r}")
            self._buffer.extend(chunk)
        line, _, rest = self._buffer.partition(b"\n")
        self._buffer[:] = rest
        return line.decode("utf-8", "replace")

    def request(self, method: str, params: dict[str, Any] | None = None, timeout: float | None = None) -> dict[str, Any]:
        if self.proc.stdin is None:
            raise CaseFailure("server stdin is unavailable")
        self._next_id += 1
        wanted = self._next_id
        message: dict[str, Any] = {"jsonrpc": "2.0", "id": wanted, "method": method}
        if params is not None:
            message["params"] = params
        try:
            self.proc.stdin.write((json.dumps(message, separators=(",", ":")) + "\n").encode("utf-8"))
            self.proc.stdin.flush()
        except OSError as exc:
            raise CaseFailure(f"cannot write to server stdin: {exc}") from exc
        deadline = time.monotonic() + (timeout or self.timeout)
        while time.monotonic() < deadline:
            raw = self._read_line(deadline).strip()
            if not raw:
                continue
            try:
                answer = json.loads(raw)
            except ValueError:
                continue
            if not isinstance(answer, dict):
                continue
            if answer.get("id") == wanted:
                return answer
            if "method" in answer:
                continue
            raise CaseFailure(f"unexpected response id: {answer.get('id')!r}")
        raise CaseFailure(f"no response to {method}")

    def call(self, name: str, arguments: dict[str, Any], timeout: float | None = None) -> Any:
        answer = self.request(
            "tools/call",
            {"name": name, "arguments": arguments},
            timeout=timeout,
        )
        require("error" not in answer, f"JSON-RPC error calling {name}: {answer.get('error')}")
        result = answer.get("result")
        if not isinstance(result, dict):
            raise CaseFailure(f"non-object result for {name}: {result!r}")
        content = result.get("content") or []
        require(bool(content), f"empty content for {name}")
        text = content[0].get("text")
        require(isinstance(text, str), f"non-text content for {name}: {content!r}")
        try:
            data = json.loads(text)
        except ValueError:
            data = text
        if result.get("isError"):
            return {"isError": True, "data": data}
        require(not result.get("isError"), f"tool error for {name}: {data!r}")
        return data

    def close(self) -> None:
        if self.proc.stdin is not None:
            self.proc.stdin.close()
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.terminate()
            self.proc.wait(timeout=5)
        self._stderr_thread.join(timeout=2)


CaseFunc = Callable[[MCPClient, Path], None]
RESULTS: list[tuple[str, bool, str]] = []


def run_case(name: str, func: CaseFunc, client: MCPClient, work_dir: Path) -> None:
    try:
        func(client, work_dir)
    except CaseFailure as exc:
        RESULTS.append((name, False, str(exc)))
        print(f"FAIL {name}: {exc}", flush=True)
    except Exception as exc:  # noqa: BLE001
        RESULTS.append((name, False, f"{type(exc).__name__}: {exc}"))
        print(f"FAIL {name}: {type(exc).__name__}: {exc}", flush=True)
    else:
        RESULTS.append((name, True, ""))
        print(f"PASS {name}", flush=True)


def protocol_initialize(client: MCPClient, _work_dir: Path) -> None:
    answer = client.request("initialize", {"protocolVersion": "2024-11-05", "capabilities": {}})
    require("result" in answer, f"initialize failed: {answer!r}")
    result = answer["result"]
    require(result.get("protocolVersion") == "2024-11-05", "wrong protocol version")
    require(result.get("capabilities", {}).get("tools") == {}, "tools capability missing")
    require(result.get("serverInfo", {}).get("name") == "scholar", "wrong server name")


def protocol_tools_list(client: MCPClient, _work_dir: Path) -> None:
    answer = client.request("tools/list")
    require("result" in answer, f"tools/list failed: {answer!r}")
    tools = answer["result"].get("tools") or []
    names = {tool.get("name") for tool in tools if isinstance(tool, dict)}
    require(names == EXPECTED_TOOLS, f"unexpected tool set: {sorted(str(item) for item in names)}")
    for tool in tools:
        schema = tool.get("inputSchema")
        require(schema.get("type") == "object", f"bad schema for {tool.get('name')}")
        require("properties" in schema, f"missing properties for {tool.get('name')}")


def protocol_ping(client: MCPClient, _work_dir: Path) -> None:
    answer = client.request("ping")
    require(answer.get("result") == {}, f"unexpected ping result: {answer!r}")


def protocol_unknown_tool(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_does_not_exist", {})
    require(isinstance(data, dict) and data.get("isError") is True, "unknown tool did not fail")
    error = data.get("data", {}).get("error", {})
    require(error.get("type") == "invalid_request", f"wrong error type: {error!r}")


def test_feature_menu(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_feature_menu", {"context": "general"})
    require(data.get("context") == "general", "context not echoed")
    require(data.get("count") == 40, f"unexpected item count: {data.get('count')}")
    require(len(data.get("groups", [])) == 4, "expected four capability groups")
    routing = data.get("routing", {})
    require("data_figures" in routing, "data_figures routing missing")
    require("full_text" in routing, "full_text routing missing")
    other = client.call("scholar_feature_menu", {"context": "stats"})
    require(other.get("context") == "stats", "alternate context not echoed")


def test_pubmed_search(client: MCPClient, _work_dir: Path) -> None:
    for sort in ("relevance", "recent", "pub_date"):
        data = client.call(
            "scholar_pubmed_search",
            {"query": "machine learning", "max_results": 3, "sort": sort},
            timeout=120,
        )
        require(data.get("query") == "machine learning", "query not echoed")
        require(data.get("returned") == len(data.get("articles", [])), "returned count mismatch")
        require(data.get("returned", 99) <= 3, "max_results not honored")
        for article in data.get("articles", []):
            require(article.get("source") == "PubMed", "unexpected article source")
            require(bool(article.get("pmid")), "article without PMID")
            require(bool(article.get("title")), "article without title")
    dated = client.call(
        "scholar_pubmed_search",
        {
            "query": "machine learning",
            "max_results": 1,
            "date_from": "2020-01-01",
            "date_to": "2020-12-31",
        },
        timeout=120,
    )
    require("2020/01/01" in dated.get("effective_query", ""), "date filter not applied")


def test_paper_meta_doi_auto(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_paper_meta",
        {"identifier": "10.1038/nature14539"},
        timeout=120,
    )
    require(data.get("source") == "Crossref", "unexpected DOI source")
    require(data.get("doi") == "10.1038/nature14539", "DOI not normalized")
    require(bool(data.get("title")), "missing DOI title")
    require(isinstance(data.get("authors", []), list), "authors is not a list")


def test_paper_meta_doi_explicit(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_paper_meta",
        {"identifier": "https://doi.org/10.1038/nature14539", "identifier_type": "doi"},
        timeout=120,
    )
    require(data.get("source") == "Crossref", "unexpected DOI source")
    require(data.get("doi") == "10.1038/nature14539", "DOI URL not normalized")


def test_paper_meta_pmid(client: MCPClient, work_dir: Path) -> None:
    search = client.call(
        "scholar_pubmed_search",
        {"query": "machine learning", "max_results": 1},
        timeout=120,
    )
    articles = search.get("articles") or []
    require(bool(articles), "PubMed search returned no article for PMID lookup")
    pmid = str(articles[0]["pmid"])
    for identifier_type in ("auto", "pmid"):
        data = client.call(
            "scholar_paper_meta",
            {"identifier": pmid, "identifier_type": identifier_type},
            timeout=120,
        )
        require(data.get("source") == "PubMed", "unexpected PMID source")
        require(str(data.get("pmid")) == pmid, "PMID not echoed")
        require(bool(data.get("title")), "missing PMID title")
    (work_dir / "last_pmid.txt").write_text(pmid, encoding="utf-8")


RIS_TEXT = """TY  - JOUR
AU  - Doe, Jane
AU  - Roe, John
TI  - A ris title
JO  - Journal of Tests
PY  - 2021
VL  - 3
IS  - 2
SP  - 10
EP  - 20
DO  - 10.1000/ris
ER  -
"""

BIBTEX_TEXT = """@article{doe2022,
  author = {Doe, Jane and Roe, John},
  title = {A bibtex title},
  journal = {Journal of Tests},
  year = {2022},
  volume = {4},
  number = {1},
  pages = {30--40},
  doi = {10.1000/bib}
}
"""

JSON_REFS = [
    {"title": "A json title", "authors": ["Doe, Jane"], "year": 2023, "doi": "10.1000/json"},
    {"title": "A json title", "authors": ["Doe, Jane"], "year": 2023, "doi": "10.1000/json"},
]

PLAIN_REFS = "First plain title\nSecond plain title\n"


def test_refs_parse_ris(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_refs", {"action": "parse", "content": RIS_TEXT, "input_format": "ris"})
    require(data.get("count") == 1, f"RIS count mismatch: {data!r}")
    ref = data["references"][0]
    require(ref.get("title") == "A ris title", "RIS title not parsed")
    require(ref.get("pages") == "10-20", "RIS pages not normalized")
    require(ref.get("doi") == "10.1000/ris", "RIS DOI not parsed")


def test_refs_parse_bibtex(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_refs", {"action": "parse", "content": BIBTEX_TEXT, "input_format": "bibtex"})
    require(data.get("count") == 1, f"BibTeX count mismatch: {data!r}")
    ref = data["references"][0]
    require(ref.get("title") == "A bibtex title", "BibTeX title not parsed")
    require(ref.get("id") == "doe2022", "BibTeX key not parsed")
    require(ref.get("year") == 2022, "BibTeX year not parsed")


def test_refs_parse_json(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_refs",
        {"action": "parse", "references": JSON_REFS, "input_format": "json"},
    )
    require(data.get("count") == 2, f"JSON count mismatch: {data!r}")
    require(data["references"][0]["doi"] == "10.1000/json", "JSON DOI not parsed")


def test_refs_parse_plain(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_refs",
        {"action": "parse", "content": PLAIN_REFS, "input_format": "plain"},
    )
    require(data.get("count") == 2, f"plain count mismatch: {data!r}")
    require(data["references"][0]["title"] == "First plain title", "plain title not parsed")


def test_refs_parse_auto(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_refs", {"action": "parse", "content": RIS_TEXT, "input_format": "auto"})
    require(data.get("count") == 1, f"auto count mismatch: {data!r}")
    require(data["references"][0]["title"] == "A ris title", "auto RIS detection failed")


def test_refs_deduplicate(client: MCPClient, _work_dir: Path) -> None:
    data = client.call("scholar_refs", {"action": "deduplicate", "references": JSON_REFS})
    require(data.get("input_count") == 2, "unexpected input count")
    require(data.get("unique_count") == 1, "duplicates were not collapsed")
    require(data.get("duplicate_count") == 1, "duplicate count mismatch")
    require(data["duplicates"][0]["kept_index"] == 0, "wrong kept index")


def test_refs_format_styles(client: MCPClient, _work_dir: Path) -> None:
    styles = {
        "vancouver": "A formatted title",
        "apa": "https://doi.org/10.1000/fmt",
        "gb-t-7714": "DOI:10.1000/fmt",
    }
    record = {
        "title": "A formatted title",
        "authors": ["Doe, Jane", "Roe, John"],
        "year": 2024,
        "journal": "Journal of Tests",
        "doi": "10.1000/fmt",
    }
    for style, marker in styles.items():
        data = client.call(
            "scholar_refs",
            {"action": "format", "references": [record], "style": style},
        )
        require(data.get("style") == style, "style not echoed")
        require(data.get("count") == 1, "formatted count mismatch")
        require(marker in data.get("text", ""), f"marker missing for style {style}: {data!r}")


def test_refs_export_formats(client: MCPClient, work_dir: Path) -> None:
    record = {"title": "An exported title", "authors": ["Doe, Jane"], "year": 2025}
    expectations = {
        "bibtex": "@article",
        "ris": "TY  - ",
        "json": '"title": "An exported title"',
    }
    for output_format, marker in expectations.items():
        data = client.call(
            "scholar_refs",
            {
                "action": "export",
                "references": [record],
                "output_format": output_format,
                "save": True,
                "output_name": f"export-{output_format}",
            },
        )
        require(data.get("format") == output_format, "format not echoed")
        require(marker in data.get("content", ""), f"marker missing for {output_format}")
        assert_file(data.get("file_path"), f"refs export {output_format}")
        saved = Path(data["file_path"]).read_text(encoding="utf-8")
        require(saved == data["content"], "saved file differs from returned content")
    (work_dir / "refs_exports_ok").touch()


def test_journal_match_basic(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_journal_match",
        {"topic": "machine learning", "keywords": ["biology"], "max_results": 3},
    )
    require(data.get("returned") == len(data.get("matches", [])), "returned count mismatch")
    require(data.get("returned", 99) <= 3, "max_results not honored")
    require(data["query"]["topic"] == "machine learning", "topic not echoed")
    require(any("licensed" in item for item in data.get("limitations", [])), "licensing limitation missing")
    for match in data.get("matches", []):
        require(is_number(match.get("match_score")), "match_score missing")
        require(isinstance(match.get("match_reasons", []), list), "match_reasons missing")


def test_journal_match_filters(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_journal_match",
        {
            "topic": "biology",
            "open_access": True,
            "quartile": "Q1",
            "min_h_index": 10,
            "max_review_days": 60,
            "max_results": 5,
        },
    )
    limitations = " ".join(data.get("limitations", []))
    require("quartile" in limitations, "quartile limitation missing")
    require("review-time" in limitations, "review-time limitation missing")
    for match in data.get("matches", []):
        require(match.get("open_access") is True, "open_access filter leaked")
        require((match.get("h_index") or 0) >= 10, "min_h_index filter leaked")


STAT_METHODS: list[tuple[str, dict[str, Any], list[str]]] = [
    ("independent_t", {"outcome": "outcome", "group": "group", "records": TWO_GROUP_RECORDS}, ["statistic", "p_value", "cohens_d"]),
    ("paired_t", {"x": "x", "y": "y", "records": STATS_RECORDS}, ["statistic", "p_value", "mean_difference"]),
    ("one_sample_t", {"outcome": "outcome", "mu": 5, "records": STATS_RECORDS}, ["statistic", "p_value", "mu"]),
    ("mann_whitney", {"outcome": "outcome", "group": "group", "records": TWO_GROUP_RECORDS}, ["statistic", "p_value"]),
    ("wilcoxon", {"x": "x", "y": "y", "records": STATS_RECORDS}, ["statistic", "p_value"]),
    ("chi_square", {"x": "cat", "y": "binary", "records": STATS_RECORDS}, ["statistic", "p_value", "cramers_v"]),
    ("fisher_exact", {"x": "cat", "y": "binary", "records": STATS_RECORDS}, ["odds_ratio", "p_value"]),
    ("one_way_anova", {"outcome": "outcome", "group": "group", "records": STATS_RECORDS}, ["statistic", "p_value", "eta_squared"]),
    ("kruskal", {"outcome": "outcome", "group": "group", "records": STATS_RECORDS}, ["statistic", "p_value"]),
    ("pearson", {"x": "x", "y": "y", "records": STATS_RECORDS}, ["correlation", "p_value"]),
    ("spearman", {"x": "x", "y": "y", "records": STATS_RECORDS}, ["correlation", "p_value"]),
    ("linear_regression", {"outcome": "outcome", "predictors": ["x"], "records": STATS_RECORDS}, ["r_squared", "coefficients"]),
    ("logistic_regression", {"outcome": "binary", "predictors": ["x"], "records": STATS_RECORDS}, ["pseudo_r_squared", "coefficients"]),
    ("kaplan_meier", {"duration": "duration", "event": "event", "group": "group", "records": STATS_RECORDS}, ["summaries", "logrank"]),
    ("cox_regression", {"duration": "duration", "event": "event", "predictors": ["x"], "records": STATS_RECORDS}, ["concordance_index", "coefficients"]),
]


def test_stats_methods(client: MCPClient, _work_dir: Path) -> None:
    expected_methods = {
        "independent_t",
        "paired_t",
        "one_sample_t",
        "mann_whitney",
        "wilcoxon",
        "chi_square",
        "fisher_exact",
        "one_way_anova",
        "kruskal",
        "pearson",
        "spearman",
        "linear_regression",
        "logistic_regression",
        "kaplan_meier",
        "cox_regression",
    }
    require({item[0] for item in STAT_METHODS} == expected_methods, "stats method coverage is incomplete")
    for method, arguments, keys in STAT_METHODS:
        data = client.call("scholar_stats", {"method": method, **arguments}, timeout=120)
        require(data.get("method") == method, f"method not echoed for {method}")
        require(data.get("rows_loaded", 0) > 0, f"no rows loaded for {method}")
        for key in keys:
            require(key in data, f"{key} missing for {method}: {data!r}")
        if "p_value" in data:
            require(is_number(data["p_value"]), f"p_value not numeric for {method}")
        if "coefficients" in data:
            require(bool(data["coefficients"]), f"coefficients empty for {method}")


SAMPLE_DESIGNS: list[tuple[str, dict[str, Any]]] = [
    ("one_sample_t", {"effect_size": 0.5}),
    ("paired_t", {"effect_size": 0.5}),
    ("two_sample_t", {"effect_size": 0.5, "ratio": 1}),
    ("one_way_anova", {"effect_size": 0.4, "groups": 3}),
    ("two_proportions", {"p1": 0.2, "p2": 0.3}),
    ("correlation", {"effect_size": 0.3}),
    ("chi_square", {"effect_size": 0.3}),
]


def test_sample_size_designs(client: MCPClient, _work_dir: Path) -> None:
    expected = {
        "one_sample_t",
        "paired_t",
        "two_sample_t",
        "one_way_anova",
        "two_proportions",
        "correlation",
        "chi_square",
    }
    require({item[0] for item in SAMPLE_DESIGNS} == expected, "sample-size coverage is incomplete")
    for design, arguments in SAMPLE_DESIGNS:
        data = client.call("scholar_sample_size", {"design": design, **arguments}, timeout=120)
        require(data.get("design") == design, f"design not echoed for {design}")
        n_total = data.get("n_total")
        require(is_number(n_total) and n_total > 0, f"bad n_total for {design}: {data!r}")
        require(data.get("alpha") == 0.05, "default alpha not applied")
        require(data.get("power") == 0.8, "default power not applied")


TABLE_RECORDS: list[dict[str, Any]] = [
    {"group": "A", "age": 50, "sex": "f", "score": 10},
    {"group": "A", "age": 55, "sex": "m", "score": 12},
    {"group": "A", "age": 60, "sex": "f", "score": 14},
    {"group": "B", "age": 65, "sex": "m", "score": 16},
    {"group": "B", "age": 70, "sex": "f", "score": 18},
    {"group": "B", "age": 75, "sex": "m", "score": 20},
]


def test_table_one_parametric(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_table_one",
        {"records": TABLE_RECORDS, "group": "group", "continuous": ["age"], "categorical": ["sex"]},
    )
    require(data.get("group") == "group", "group not echoed")
    require(data.get("group_levels") == ["A", "B"], "group levels wrong")
    require(data.get("continuous") == ["age"], "continuous columns wrong")
    require(data.get("categorical") == ["sex"], "categorical columns wrong")
    require("| Variable" in data.get("markdown", ""), "markdown table missing")
    require(any("mean" in note for note in [data.get("note", "")]), "parametric note missing")


def test_table_one_nonparametric(client: MCPClient, _work_dir: Path) -> None:
    data = client.call(
        "scholar_table_one",
        {
            "records": TABLE_RECORDS,
            "group": "group",
            "continuous": ["score"],
            "categorical": [],
            "nonparametric": ["score"],
        },
    )
    require(data.get("continuous") == ["score"], "continuous column not honored")
    require("median" in data.get("note", ""), "nonparametric note missing")
    require(any("[" in " ".join(map(str, row)) for row in data.get("rows", [])), "median/IQR not shown")


def test_meta_analysis_models(client: MCPClient, work_dir: Path) -> None:
    for model in ("fixed", "random", "both"):
        exponentiate = model == "random"
        data = client.call(
            "scholar_meta_analysis",
            {
                "studies": META_STUDIES,
                "model": model,
                "confidence": 0.9,
                "effect_label": "Effect size",
                "exponentiate": exponentiate,
                "output_name": f"meta-{model}",
            },
            timeout=120,
        )
        require(data.get("k") == 3, "study count mismatch")
        require(data.get("confidence") == 0.9, "confidence not echoed")
        require(data.get("effect_label") == "Effect size", "effect label not echoed")
        require(data.get("analysis_scale") == ("log" if exponentiate else "raw"), "wrong analysis scale")
        require(data["fixed"]["model"] == "fixed", "fixed estimate missing")
        require(data["random"]["model"] == "random", "random estimate missing")
        require(is_number(data["heterogeneity"]["i_squared_percent"]), "I-squared missing")
        assert_file(data["forest_plot"]["png_path"], "forest PNG")
        assert_file(data["forest_plot"]["svg_path"], "forest SVG")
        assert_file(data["funnel_plot"]["png_path"], "funnel PNG")
        assert_file(data["funnel_plot"]["svg_path"], "funnel SVG")
    (work_dir / "meta_ok").touch()


PLOT_TYPES = ["scatter", "line", "bar", "box", "violin", "histogram", "heatmap"]


def test_plot_types(client: MCPClient, work_dir: Path) -> None:
    require(len(PLOT_TYPES) == 7, "plot type coverage is incomplete")
    for plot_type in PLOT_TYPES:
        arguments: dict[str, Any] = {
            "plot_type": plot_type,
            "records": STATS_RECORDS,
            "x": "x",
            "y": "y",
            "title": f"Test {plot_type}",
            "x_label": "X",
            "y_label": "Y",
            "output_name": f"plot-{plot_type}",
        }
        if plot_type == "bar":
            arguments["x"] = "cat"
            arguments["y"] = "outcome"
        elif plot_type in {"box", "violin"}:
            arguments["x"] = "group"
            arguments["y"] = "outcome"
        elif plot_type == "histogram":
            arguments["x"] = "outcome"
        elif plot_type == "heatmap":
            arguments["x"] = "x"
            arguments["y"] = "outcome"
        data = client.call("scholar_plot", arguments, timeout=120)
        require(data.get("plot_type") == plot_type, f"plot_type not echoed for {plot_type}")
        require(data.get("rows_used") == len(STATS_RECORDS), "rows_used mismatch")
        assert_file(data.get("png_path"), f"{plot_type} PNG")
        assert_file(data.get("svg_path"), f"{plot_type} SVG")
    (work_dir / "plots_ok").touch()


def test_network_layouts(client: MCPClient, work_dir: Path) -> None:
    for layout in ("spring", "kamada_kawai", "circular"):
        show_labels = layout != "circular"
        data = client.call(
            "scholar_network_plot",
            {
                "nodes": NETWORK_NODES,
                "edges": NETWORK_EDGES,
                "layout": layout,
                "show_labels": show_labels,
                "output_name": f"network-{layout}",
            },
            timeout=120,
        )
        require(data.get("nodes") == 3, "node count mismatch")
        require(data.get("edges") == 3, "edge count mismatch")
        require(set(data.get("groups", [])) == {"g1", "g2"}, "group set mismatch")
        require(data.get("weighted_degree", {}).get("b") == 3.5, "weighted degree mismatch")
        assert_file(data.get("png_path"), f"{layout} network PNG")
        assert_file(data.get("svg_path"), f"{layout} network SVG")
    (work_dir / "network_ok").touch()


def test_negative_cases(client: MCPClient, _work_dir: Path) -> None:
    cases: list[tuple[str, dict[str, Any]]] = [
        ("scholar_pubmed_search", {"query": ""}),
        ("scholar_paper_meta", {"identifier": "not-a-doi"}),
        ("scholar_stats", {"method": "not-a-method", "records": STATS_RECORDS}),
        ("scholar_sample_size", {"design": "not-a-design"}),
        ("scholar_plot", {"plot_type": "not-a-plot", "records": STATS_RECORDS}),
        ("scholar_meta_analysis", {"studies": META_STUDIES[:1]}),
        ("scholar_network_plot", {"edges": []}),
        ("scholar_refs", {"action": "parse", "content": "{bad json", "input_format": "json"}),
    ]
    for name, arguments in cases:
        data = client.call(name, arguments)
        require(isinstance(data, dict) and data.get("isError") is True, f"{name} did not report an error")
        error = data.get("data", {}).get("error", {})
        require(error.get("type") == "invalid_request", f"{name} wrong error type: {error!r}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("config")
    options = parser.parse_args()
    config_path = Path(options.config)
    if not config_path.is_file():
        print(f"config not found: {config_path}", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="scholar-mcp-test-") as tmp:
        work_dir = Path(tmp)
        output_dir = work_dir / "output"
        output_dir.mkdir(parents=True)
        client = MCPClient(config_path, output_dir)
        cases: list[tuple[str, CaseFunc]] = [
            ("protocol.initialize", protocol_initialize),
            ("protocol.tools/list", protocol_tools_list),
            ("protocol.ping", protocol_ping),
            ("protocol.unknown-tool", protocol_unknown_tool),
            ("scholar_feature_menu", test_feature_menu),
            ("scholar_pubmed_search", test_pubmed_search),
            ("scholar_paper_meta.doi.auto", test_paper_meta_doi_auto),
            ("scholar_paper_meta.doi.explicit", test_paper_meta_doi_explicit),
            ("scholar_paper_meta.pmid", test_paper_meta_pmid),
            ("scholar_refs.parse.ris", test_refs_parse_ris),
            ("scholar_refs.parse.bibtex", test_refs_parse_bibtex),
            ("scholar_refs.parse.json", test_refs_parse_json),
            ("scholar_refs.parse.plain", test_refs_parse_plain),
            ("scholar_refs.parse.auto", test_refs_parse_auto),
            ("scholar_refs.deduplicate", test_refs_deduplicate),
            ("scholar_refs.format", test_refs_format_styles),
            ("scholar_refs.export", test_refs_export_formats),
            ("scholar_journal_match.basic", test_journal_match_basic),
            ("scholar_journal_match.filters", test_journal_match_filters),
            ("scholar_stats.all-methods", test_stats_methods),
            ("scholar_sample_size.all-designs", test_sample_size_designs),
            ("scholar_table_one.parametric", test_table_one_parametric),
            ("scholar_table_one.nonparametric", test_table_one_nonparametric),
            ("scholar_meta_analysis.all-models", test_meta_analysis_models),
            ("scholar_plot.all-types", test_plot_types),
            ("scholar_network_plot.all-layouts", test_network_layouts),
            ("negative.tool-errors", test_negative_cases),
        ]
        try:
            for name, func in cases:
                run_case(name, func, client, work_dir)
        finally:
            client.close()
    passed = sum(1 for _, ok, _ in RESULTS if ok)
    failed = len(RESULTS) - passed
    print(f"SCHOLAR_MCP_CASES total={len(RESULTS)} passed={passed} failed={failed}", flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
