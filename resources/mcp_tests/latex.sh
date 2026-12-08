#!/usr/bin/env bash

# Specific tests for the LaTeX MCP server.
mcp_specific_latex_server() {
  local name="$1" config="$2" texdir texfile args
  texdir="$WORK/latex-specific"
  mkdir -p "$texdir"
  texfile="$texdir/sample.tex"
  cat > "$texfile" <<'EOF'
\documentclass{article}
\begin{document}
\section{Sample}
Hello from the MCP verifier.
\end{document}
EOF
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
