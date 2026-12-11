#!/usr/bin/env bash

# Specific tests for the LaTeX MCP server.
mcp_specific_latex_server() {
  local name="$1" config="$2" texdir texfile args
  if [ -n "${MCP_VERIFY_LATEX_FILE:-}" ] && [ -f "${MCP_VERIFY_LATEX_FILE}" ]; then
    texfile="${MCP_VERIFY_LATEX_FILE}"
  else
    texdir="${LATEX_SERVER_BASE_PATH:-${HOME}/workbuddy-data}/mcp-verify-latex"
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
import json, sys
tex, image, pdf = sys.argv[1:]
print(json.dumps([
    {"tool": "insert_figure", "args": {"file_path": tex, "image_path": image}},
    {"tool": "compile_latex", "args": {"file_path": tex}},
    {"tool": "render_pdf_page", "args": {"file_path": pdf, "page": 1}},
]))
PY
)" || return 1

  for client in python node; do
    log "TEST: $name specific validate_latex via $client"
    mcp_call "$client" "$config" tool validate_latex "$args" || return 1
    log "  $client: validate_latex returned a result"
  done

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
      mcp_result_contains '"success": true' || return 1
      mcp_result_not_contains 'pdftoppm is not installed' || return 1
      mcp_result_not_contains 'Undefined control sequence' || return 1
    done
  else
    skip "$name: figure/compile/render tools not all advertised"
  fi
}
