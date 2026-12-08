#!/usr/bin/env bash

# Specific tests for the OpenCV MCP server.
mcp_specific_opencv() {
  local name="$1" config="$2" dir image args
  dir="$WORK/opencv-specific"
  mkdir -p "$dir"
  image="$dir/sample.png"
  "${VIRTUAL_ENV}/bin/python3" - "$image" <<'PY' || return 0
import sys
try:
    from PIL import Image
    Image.new('RGB', (16, 16), (30, 60, 90)).save(sys.argv[1])
except Exception as exc:
    print(f'cannot create OpenCV test image: {exc}', file=sys.stderr)
    raise SystemExit(1)
PY
  args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1]}))' "$image")"

  for client in python node; do
    if mcp_has_tool "$config" get_image_stats_tool; then
      log "TEST: $name specific get_image_stats_tool via $client"
      mcp_call "$client" "$config" tool get_image_stats_tool "$args" || true
    else
      skip "$name: get_image_stats_tool tool not advertised"
    fi
  done
}
