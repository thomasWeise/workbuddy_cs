#!/usr/bin/env bash

# Specific tests for the LaTeX MCP server.
mcp_specific_latex_server() {
  local name="$1" config="$2" texdir texfile args template_file template_args
  if [ -n "${MCP_VERIFY_LATEX_FILE:-}" ] && [ -f "${MCP_VERIFY_LATEX_FILE}" ]; then
    texfile="${MCP_VERIFY_LATEX_FILE}"
  else
    base="${LATEX_SERVER_BASE_PATH:-/workspace}"
    texdir="${base%%:*}/mcp-verify-latex"
    mkdir -p "$texdir"
    texfile="$texdir/sample.tex"
    cat > "$texfile" <<'EOF'
\documentclass{article}
\begin{document}
\section{Sample}
Hello from the MCP verifier.
\end{document}
EOF
  fi
  args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"file_path":sys.argv[1]}))' "$texfile")"

  # insert_figure must add \usepackage{graphicx}; the resulting document must
  # compile and the PDF page must render after poppler-utils is installed.
  texdir="$(dirname "$texfile")"
  figure_image="$texdir/mcp-verify-figure.png"
  "${VIRTUAL_ENV}/bin/python3" - "$figure_image" <<'PY' || return 1
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import sys

from PIL import Image

Image.new("RGB", (32, 32), (120, 160, 200)).save(sys.argv[1])
PY
  figure_tex="$texdir/mcp-verify-figure.tex"
  cat > "$figure_tex" <<'EOF'
\documentclass{article}
\begin{document}
MCP figure smoke test.
\end{document}
EOF
  figure_sequence="$("${VIRTUAL_ENV}/bin/python3" - "$figure_tex" "$figure_image" "$texdir/mcp-verify-figure.pdf" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

tex, image, pdf = sys.argv[1:]
print(
    json.dumps(
        [
            {"tool": "insert_figure", "args": {"file_path": tex, "image_path": image}},
            {"tool": "compile_latex", "args": {"file_path": tex}},
            {"tool": "render_pdf_page", "args": {"file_path": pdf, "page": 1}},
        ]
    )
)
PY
)" || return 1

  for client in python node; do
    log "TEST: $name specific validate_latex via $client"
    mcp_call "$client" "$config" tool validate_latex "$args" || return 1
    log "  $client: validate_latex returned a result"
  done

  if mcp_has_tool "$config" format_latex; then
    fmt_tex="$texdir/mcp-verify-format.tex"
    for client in python node; do
      cat > "$fmt_tex" <<'EOF'
\documentclass{article}
\begin{document}
\begin{itemize}
\item one
\item two
\end{itemize}
\end{document}
EOF
      fmt_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"file_path":sys.argv[1],"in_place":True,"snapshot":False}))' "$fmt_tex")" || return 1
      log "TEST: $name format_latex writes formatted content via $client"
      mcp_call "$client" "$config" tool format_latex "$fmt_args" || return 1
      mcp_result_contains 'Formatted content written' || return 1
      mcp_result_not_contains 'No formatting changes' || return 1
      grep -Fq $'\t\\item one' "$fmt_tex" || return 1
    done
  else
    skip "$name: format_latex tool not advertised"
  fi

  if mcp_has_tool "$config" count_words; then
    log "TEST: $name specific count_words via python"
    mcp_call python "$config" tool count_words "$args" || return 1
  else
    skip "$name: count_words tool not advertised in this version"
  fi

  if mcp_has_tool "$config" insert_figure \
     && mcp_has_tool "$config" compile_latex \
     && mcp_has_tool "$config" render_pdf_page; then
    for client in python node; do
      log "TEST: $name insert_figure/compile/render via $client"
      mcp_call "$client" "$config" sequence sequence "$figure_sequence" || return 1
      mcp_result_contains 'usepackage{graphicx}' || return 1
      mcp_result_json_contains '"success": true' || return 1
      mcp_result_not_contains 'pdftoppm is not installed' || return 1
      mcp_result_not_contains 'Undefined control sequence' || return 1
    done
  else
    skip "$name: figure/compile/render tools not all advertised"
  fi

  # The agent workspace is an extra allowed base directory.
  # Creating and compiling there proves that write access is not limited to
  # the shared /workspace root.
  if mcp_has_tool "$config" create_latex_file \
     && mcp_has_tool "$config" compile_latex; then
    agent_base="${HOME}/WorkBuddy"
    mkdir -p "$agent_base" || return 1
    agent_dir="$(mktemp -d "$agent_base/mcp-verify-latex-agent.XXXXXX")" || return 1
    for client in python node; do
      agent_tex="$agent_dir/agent-root-${client}.tex"
      agent_sequence="$("${VIRTUAL_ENV}/bin/python3" - "$agent_tex" <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: C812, C813, D100, D103, E402, E501, LN001, LN002, PT018, TRY003, TRY301
# pylint: disable=missing-module-docstring,missing-function-docstring
# pylint: disable=line-too-long,wrong-import-position,protected-access
# pylint: disable=broad-exception-caught,invalid-name,no-member
# pylint: disable=no-value-for-parameter,redefined-outer-name,duplicate-code
import json
import sys

path = sys.argv[1]
print(
    json.dumps(
        [
            {"tool": "create_latex_file", "args": {"file_path": path, "content": "Hello from the agent workspace.", "title": "Roots Test"}},
            {"tool": "compile_latex", "args": {"file_path": path}},
        ]
    )
)
PY
)" || return 1
      log "TEST: $name writes and compiles in the agent workspace via $client"
      mcp_call "$client" "$config" sequence sequence "$agent_sequence" || return 1
      mcp_result_json_contains '"success": true' || return 1
      mcp_result_not_contains 'Access denied' || return 1
      mcp_result_not_contains 'Error:' || return 1
      [ -s "${agent_dir}/agent-root-${client}.pdf" ] \
        || { fail "$name: agent workspace PDF was not written"; return 1; }
    done
    rm -rf "$agent_dir"
  else
    skip "$name: create_latex_file or compile_latex not advertised"
  fi

  if mcp_has_tool "$config" create_from_template; then
    template_file="$texdir/mcp-verify-template.tex"
    template_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"file_path":sys.argv[1],"template":"article","variables":{"title":"Build Smoke Title"},"overwrite":True}))' "$template_file")" || return 1
    for client in python node; do
      log "TEST: $name create_from_template built-in variables via $client"
      mcp_call "$client" "$config" tool create_from_template "$template_args" || return 1
      mcp_result_contains 'Build Smoke Title' || return 1
      mcp_result_contains "Created from 'article' template" || return 1
      mcp_result_not_contains 'Error:' || return 1
    done
  else
    skip "$name: create_from_template tool not advertised"
  fi
}
