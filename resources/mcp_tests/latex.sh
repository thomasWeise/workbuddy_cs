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

  for client in python node; do
    log "TEST: $name specific validate_latex via $client"
    if mcp_call "$client" "$config" tool validate_latex "$args"; then
      log "  $client: validate_latex returned a result"
    fi
  done

  if mcp_has_tool "$config" count_words; then
    log "TEST: $name specific count_words via python"
    mcp_call python "$config" tool count_words "$args" || true
  else
    skip "$name: count_words tool not advertised in this version"
  fi
}
