#!/usr/bin/env bash

# Specific tests for the OpenCV MCP server.
mcp_specific_opencv() {
  local name="$1" config="$2" dir image video object_image
  local stats_args gray_args identity_args
  dir="$WORK/opencv-specific"
  mkdir -p "$dir"
  image="$dir/sample.png"
  video="$dir/sample.mp4"
  object_image="$dir/objects.png"
  "${VIRTUAL_ENV}/bin/python3" - "$image" "$video" "$object_image" <<'PY' || return 1
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw

image_path, video_path, object_image_path = sys.argv[1], sys.argv[2], sys.argv[3]
Image.new("RGB", (16, 16), (30, 60, 90)).save(image_path)

# Plain geometric shapes: sufficient for the object-detection tool smoke test
# without adding photographs or images of people to the repository.
objects = Image.new("RGB", (320, 240), "white")
draw = ImageDraw.Draw(objects)
draw.rectangle((20, 20, 120, 120), fill=(190, 50, 50))
draw.ellipse((160, 30, 260, 130), fill=(50, 120, 200))
draw.rectangle((60, 150, 240, 220), fill=(50, 170, 90))
objects.save(object_image_path)

writer = cv2.VideoWriter(video_path, cv2.VideoWriter_fourcc(*"mp4v"), 5, (32, 32))
if not writer.isOpened():
    raise SystemExit("cannot create OpenCV verification video")
for i in range(3):
    writer.write(np.full((32, 32, 3), 40 * i, dtype=np.uint8))
writer.release()
PY
  stats_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1]}))' "$image")"
  gray_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"GRAY"}))' "$image")"
  identity_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"source_space":"BGR","target_space":"BGR"}))' "$image")"

  # OpenCV 5 compatibility check: the ONNX YOLO model must load and run through
  # the MCP tools, not merely be present in the model directory.
  # The image is generated above from plain shapes and contains no people.
  [ -f "$object_image" ] \
    || fail "$name: object detection test image missing at $object_image"
  object_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"confidence_threshold":0.5,"draw":False}))' "$object_image")"
  lines_p_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"image_path":sys.argv[1],"shape_type":"lines_p","threshold":100,"min_line_length":60,"max_line_gap":5,"draw":False}))' "$object_image")"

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

    if mcp_has_tool "$config" find_shapes_tool; then
      log "TEST: $name specific find_shapes_tool lines_p via $client"
      mcp_call "$client" "$config" tool find_shapes_tool "$lines_p_args" || return 1
      mcp_result_contains '"shape_count"' || return 1
      mcp_result_not_contains '"error"' || return 1
    else
      skip "$name: find_shapes_tool tool not advertised"
    fi

    if mcp_has_tool "$config" detect_objects_tool; then
      log "TEST: $name specific detect_objects_tool (ONNX YOLO) via $client"
      mcp_call "$client" "$config" tool detect_objects_tool "$object_args" || return 1
      mcp_result_contains '"object_count"' || return 1
      mcp_result_not_contains '"error"' || return 1
      mcp_result_not_contains 'Failed to load DNN model' || return 1
    else
      skip "$name: detect_objects_tool tool not advertised"
    fi

    # These two tools open a viewer in the unpatched server.
    # The verify_mcp_servers xdg-open canary fails the whole run if either
    # viewer call still happens.
    if mcp_has_tool "$config" save_image_tool; then
      local save_args
      save_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"path_in":sys.argv[1],"path_out":sys.argv[2]}))' "$image" "$dir/saved-${client}.png")"
      log "TEST: $name specific save_image_tool via $client"
      mcp_call "$client" "$config" tool save_image_tool "$save_args" || return 1
      mcp_result_json_contains '"success": true' || return 1
      mcp_result_not_contains 'Error' || return 1
    else
      skip "$name: save_image_tool tool not advertised"
    fi

    if mcp_has_tool "$config" create_mp4_from_video_tool; then
      local video_args
      video_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"video_path":sys.argv[1],"output_path":sys.argv[2]}))' "$video" "$dir/encoded-${client}.mp4")"
      log "TEST: $name specific create_mp4_from_video_tool via $client"
      mcp_call "$client" "$config" tool create_mp4_from_video_tool "$video_args" || return 1
      mcp_result_json_contains '"success": true' || return 1
      mcp_result_not_contains 'Error' || return 1
    else
      skip "$name: create_mp4_from_video_tool tool not advertised"
    fi

    if mcp_has_tool "$config" detect_video_objects_tool; then
      local video_detect_args
      video_detect_args="$("${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; print(json.dumps({"video_path":sys.argv[1],"output_path":sys.argv[2],"confidence_threshold":0.5}))' "$video" "$dir/detected-${client}.mp4")"
      log "TEST: $name specific detect_video_objects_tool (ONNX YOLO) via $client"
      mcp_call "$client" "$config" tool detect_video_objects_tool "$video_detect_args" || return 1
      mcp_result_contains '"output_path"' || return 1
      mcp_result_not_contains '"error"' || return 1
      mcp_result_not_contains 'Failed to load DNN model' || return 1
    else
      skip "$name: detect_video_objects_tool tool not advertised"
    fi
  done
}
