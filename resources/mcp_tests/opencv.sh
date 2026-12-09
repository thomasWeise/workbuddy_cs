#!/usr/bin/env bash

# Specific tests for the OpenCV MCP server.
mcp_specific_opencv() {
  local name="$1" config="$2" dir image stats_args gray_args identity_args
  dir="$WORK/opencv-specific"
  mkdir -p "$dir"
  image="$dir/sample.png"
  "${VIRTUAL_ENV}/bin/python3" - "$image" <<'PY' || return 1
import sys
from PIL import Image
Image.new('RGB', (16, 16), (30, 60, 90)).save(sys.argv[1])
PY
  stats_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1]}))' "$image")"
  gray_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"GRAY"}))' "$image")"
  identity_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"BGR"}))' "$image")"

  for client in python node; do
    if mcp_has_tool "$config" get_image_stats_tool; then
      log "TEST: $name specific get_image_stats_tool via $client"
      mcp_call "$client" "$config" tool get_image_stats_tool "$stats_args" || return 1
    else
      skip "$name: get_image_stats_tool tool not advertised"
    fi

    if mcp_has_tool "$config" convert_color_space_tool; then
      log "TEST: $name specific convert_color_space_tool BGR->GRAY via $client"
      mcp_call "$client" "$config" tool convert_color_space_tool "$gray_args" || return 1
      mcp_result_contains '"source_space"' || return 1
      mcp_result_not_contains 'Error' || return 1

      log "TEST: $name specific convert_color_space_tool BGR->BGR via $client"
      mcp_call "$client" "$config" tool convert_color_space_tool "$identity_args" || return 1
      mcp_result_not_contains 'Error' || return 1
    else
      skip "$name: convert_color_space_tool tool not advertised"
    fi
  done
}
