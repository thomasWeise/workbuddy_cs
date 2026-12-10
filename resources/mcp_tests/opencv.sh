#!/usr/bin/env bash

# Specific tests for the OpenCV MCP server.
mcp_specific_opencv() {
  local name="$1" config="$2" dir image video
  local stats_args gray_args identity_args
  dir="$WORK/opencv-specific"
  mkdir -p "$dir"
  image="$dir/sample.png"
  video="$dir/sample.mp4"
  "${VIRTUAL_ENV}/bin/python3" - "$image" "$video" <<'PY' || return 1
import sys

import cv2
import numpy as np
from PIL import Image

image_path, video_path = sys.argv[1], sys.argv[2]
Image.new('RGB', (16, 16), (30, 60, 90)).save(image_path)
writer = cv2.VideoWriter(video_path, cv2.VideoWriter_fourcc(*'mp4v'), 5, (32, 32))
if not writer.isOpened():
    raise SystemExit('cannot create OpenCV verification video')
for i in range(3):
    writer.write(np.full((32, 32, 3), 40 * i, dtype=np.uint8))
writer.release()
PY
  stats_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1]}))' "$image")"
  gray_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"GRAY"}))' "$image")"
  identity_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"BGR"}))' "$image")"

  for client in python node; do
    if mcp_has_tool "$config" get_image_stats_tool; then
      log "TEST: $name specific get_image_stats_tool via $client"
      mcp_call "$client" "$config" tool get_image_stats_tool "$stats_args" || return 1
      mcp_result_contains '"width"' || return 1
      mcp_result_not_contains 'Error' || return 1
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

    # These two tools open a viewer in the unpatched server. The verify_mcp_servers
    # xdg-open canary fails the whole run if either viewer call still happens.
    if mcp_has_tool "$config" save_image_tool; then
      local save_args
      save_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"path_in":sys.argv[1],"path_out":sys.argv[2]}))' "$image" "$dir/saved-${client}.png")"
      log "TEST: $name specific save_image_tool via $client"
      mcp_call "$client" "$config" tool save_image_tool "$save_args" || return 1
      mcp_result_contains '"success": true' || return 1
      mcp_result_not_contains 'Error' || return 1
    else
      skip "$name: save_image_tool tool not advertised"
    fi

    if mcp_has_tool "$config" create_mp4_from_video_tool; then
      local video_args
      video_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"video_path":sys.argv[1],"output_path":sys.argv[2]}))' "$video" "$dir/encoded-${client}.mp4")"
      log "TEST: $name specific create_mp4_from_video_tool via $client"
      mcp_call "$client" "$config" tool create_mp4_from_video_tool "$video_args" || return 1
      mcp_result_contains '"success": true' || return 1
      mcp_result_not_contains 'Error' || return 1
    else
      skip "$name: create_mp4_from_video_tool tool not advertised"
    fi
  done
}
