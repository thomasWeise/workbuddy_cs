#!/usr/bin/env bash
# Combined, fail-visible fix for opencv-mcp-server: B-03, B-04, B-05 and B-06.
# If any expected pattern is missing, the build must fail so this fix is reviewed.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

PATCH_SH="${WORKBUDDY_PATCH_SH:-/usr/local/libexec/workbuddy-build/patch.sh}"
PATCH_DIR="${WORKBUDDY_PATCHES_DIR:-/tmp/patches}"
[ -f "$PATCH_SH" ] || fail "unified patch.sh not found at $PATCH_SH"

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$("${VIRTUAL_ENV}/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

VIDEO="$VENV_SITE/opencv_mcp_server/video_processing.py"
BASICS="$VENV_SITE/opencv_mcp_server/image_basics.py"

log "Patching opencv-mcp-server (B-03 + B-04 + B-05)."

# --- B-04: missing platform import -----------------------------------------
[ -f "$VIDEO" ] || fail "opencv video_processing.py not found at $VIDEO"
if grep -q '^import platform$' "$VIDEO"; then
  log "OK: platform import already present"
else
  grep -q 'platform.system()' "$VIDEO" \
    || fail "platform.system() call missing; upstream changed"
  sed -i '9i import platform' "$VIDEO"
fi
grep -q '^import platform$' "$VIDEO" \
  || fail "platform import patch did not land"

# --- B-03: removed cv2.COLOR_BGR2BGR constant -------------------------------
[ -f "$BASICS" ] || fail "opencv image_basics.py not found at $BASICS"
if ! grep -Fq '"BGR": cv2.COLOR_BGR2BGR,  # Identity' "$BASICS"; then
  grep -Fq '"BGR": None' "$BASICS" \
    || fail "COLOR_BGR2BGR pattern missing; upstream changed, review/remove this fix"
  log "OK: COLOR_BGR2BGR already fixed upstream"
else
/bin/bash "$PATCH_SH" \
  "$BASICS" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_1_color_bgr_identity_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_1_color_bgr_identity_replacement.txt" \
  --omit-trailing-newline \
  --marker '"BGR": None,  # Identity; handled explicitly below' \
  --label 'color bgr identity' \
  || fail "patch failed: color bgr identity"

/bin/bash "$PATCH_SH" \
  "$BASICS" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_2_identity_conversion_guard_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_2_identity_conversion_guard_replacement.txt" \
  --omit-trailing-newline \
  --marker 'converted = cv2.cvtColor(img, conversion_code) if conversion_code is not None else img' \
  --label 'identity conversion guard' \
  || fail "patch failed: identity conversion guard"
fi

grep -Fq '"BGR": None' "$BASICS" \
  || fail "OpenCV color constant patch did not land"
grep -Fq 'if conversion_code is not None' "$BASICS" \
  || fail "OpenCV identity-conversion guard did not land"

# --- B-05: invalid reverse color constants and missing BGR_* keys -----------
# OpenCV 5.x has no cv2.COLOR_HSL2BGR; the tool must use COLOR_HLS2BGR.
# The generated reverse map also lacked all BGR_* forward keys, so conversions
# with source_space="BGR" failed even after the crash was removed.
/bin/bash "$PATCH_SH" \
  "$BASICS" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_3_reverse_color_map_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/BASICS/fix_opencv_mcp_BASICS_3_reverse_color_map_replacement.txt" \
  --include-trailing-newline \
  --marker '# OpenCV 5.x does not expose cv2.COLOR_HSL2BGR; the HSL name maps to' \
  --label 'reverse color map' \
  || fail "patch failed: reverse color map"

if grep -Fq 'eval(f"cv2.COLOR_{src}2BGR")' "$BASICS"; then
  fail "legacy eval-based reverse color map still present"
fi
grep -Fq 'COLOR_HLS2BGR' "$BASICS" \
  || fail "OpenCV HSL->HLS reverse mapping patch did not land"
grep -Fq '"BGR_BGR": None' "$BASICS" \
  || fail "OpenCV BGR identity mapping patch did not land"
grep -Fq '"BGR_GRAY": cv2.COLOR_BGR2GRAY' "$BASICS" \
  || fail "OpenCV BGR forward mapping patch did not land"

# --- B-06: viewer launches block MCP tool responses -------------------------
# The wrapper calls xdg-open synchronously after saving images and videos.
# In a container this can hang the server and open unwanted windows.
# There are two viewer helpers: one in utils.py and a second, local copy in
# video_processing.py.
# Disable both; the cv2 save operations remain unchanged.
UTILS="$VENV_SITE/opencv_mcp_server/utils.py"
log "Patching OpenCV viewer side effects (B-06)."
[ -f "$UTILS" ] || fail "opencv utils.py not found at $UTILS"
[ -f "$VIDEO" ] || fail "opencv video_processing.py not found at $VIDEO"

/bin/bash "$PATCH_SH" \
  "$UTILS" \
  "${PATCH_DIR}/fix_opencv_mcp/UTILS/fix_opencv_mcp_UTILS_1_viewer_image_regex_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/UTILS/fix_opencv_mcp_UTILS_1_viewer_image_regex_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker 'def open_image_with_system_viewer(image_path: str) -> None:' \
  --label 'viewer image regex' \
  || fail "patch failed: viewer image regex"

/bin/bash "$PATCH_SH" \
  "$UTILS" \
  "${PATCH_DIR}/fix_opencv_mcp/UTILS/fix_opencv_mcp_UTILS_2_viewer_video_regex_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/UTILS/fix_opencv_mcp_UTILS_2_viewer_video_regex_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker 'def open_video_with_system_viewer(video_path: str) -> None:' \
  --label 'viewer video regex' \
  || fail "patch failed: viewer video regex"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_1_viewer_local_video_regex_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_1_viewer_local_video_regex_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker 'def open_video_with_system_viewer(video_path: str) -> None:' \
  --label 'viewer local video regex' \
  || fail "patch failed: viewer local video regex"

for f in "$UTILS" "$VIDEO"; do
  if grep -Fq 'xdg-open' "$f"; then
    fail "OpenCV xdg-open calls still present in $f"
  fi
  if ! grep -Fq 'Disabled for MCP' "$f"; then
    log "OK: viewer calls absent upstream in $f"
  fi
done

# --- B-07: OpenCV 5 removed the Darknet importer ---------------------------
# OpenCV 5.1.0 has neither cv2.dnn.readNetFromDarknet nor a "darknet" mode in
# cv2.dnn.readNet.
# Use the ONNX version of YOLOv3 instead and keep the legacy tool output format
# via a small compatibility module.
COMPAT_SRC="${COMPAT_SRC:-/tmp/cv5_dnn_compat.py}"
[ -f "$COMPAT_SRC" ] \
  || fail "cv5_dnn_compat.py was not provided at $COMPAT_SRC (set COMPAT_SRC)"
COMPAT_DST="$VENV_SITE/opencv_mcp_server/cv5_dnn_compat.py"
if [ -f "$COMPAT_DST" ]; then
  cmp -s "$COMPAT_SRC" "$COMPAT_DST" \
    || fail "an unexpected cv5_dnn_compat.py is already installed; review this fix"
else
  cp "$COMPAT_SRC" "$COMPAT_DST"
fi
grep -Fq 'def yolo_onnx_detections' "$COMPAT_DST" \
  || fail "OpenCV 5 compatibility module did not land"

CV="$VENV_SITE/opencv_mcp_server/computer_vision.py"
VIDEO="$VENV_SITE/opencv_mcp_server/video_processing.py"
[ -f "$CV" ] || fail "opencv computer_vision.py not found at $CV"
[ -f "$VIDEO" ] || fail "opencv video_processing.py not found at $VIDEO"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_1_dnn_import_cv_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_1_dnn_import_cv_replacement.txt" \
  --include-trailing-newline \
  --marker 'from .cv5_dnn_compat import (  # cv5_dnn_compat: OpenCV 5 DNN compatibility' \
  --label 'dnn import cv' \
  || fail "patch failed: dnn import cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_2_dnn_import_video_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_2_dnn_import_video_replacement.txt" \
  --include-trailing-newline \
  --marker 'from .cv5_dnn_compat import (  # cv5_dnn_compat: OpenCV 5 DNN compatibility' \
  --label 'dnn import video' \
  || fail "patch failed: dnn import video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_2_yolo_default_cv_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_2_yolo_default_cv_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --marker 'model_path = yolo_onnx_path()  # cv5_dnn_compat: ONNX model' \
  --label 'yolo default cv' \
  || fail "patch failed: yolo default cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_3_yolo_default_video_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_3_yolo_default_video_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --expected-count 2 \
  --marker 'model_path = yolo_onnx_path()  # cv5_dnn_compat: ONNX model' \
  --label 'yolo default video' \
  || fail "patch failed: yolo default video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_3_exists_cv_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_3_exists_cv_replacement.txt" \
  --omit-trailing-newline \
  --marker 'cv5_dnn_compat' \
  --label 'exists cv' \
  || fail "patch failed: exists cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_4_exists_video_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_4_exists_video_replacement.txt" \
  --omit-trailing-newline \
  --expected-count 2 \
  --marker 'cv5_dnn_compat' \
  --label 'exists video' \
  || fail "patch failed: exists video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_4_loader_cv_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_4_loader_cv_replacement.txt" \
  --omit-trailing-newline \
  --marker 'net = load_yolo_onnx(model_path)' \
  --label 'loader cv' \
  || fail "patch failed: loader cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_5_loader_video_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_5_loader_video_replacement.txt" \
  --omit-trailing-newline \
  --expected-count 2 \
  --marker 'net = load_yolo_onnx(model_path)' \
  --label 'loader video' \
  || fail "patch failed: loader video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_5_parse_cv_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_5_parse_cv_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker '# cv5_dnn_compat: ONNX YOLOv3 emits boxes/scores/indices.' \
  --label 'parse cv' \
  || fail "patch failed: parse cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_6_parse_video_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_6_parse_video_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --expected-count 2 \
  --marker '# cv5_dnn_compat: ONNX YOLOv3 emits boxes/scores/indices.' \
  --label 'parse video' \
  || fail "patch failed: parse video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_6_nms_repl_cv_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_6_nms_repl_cv_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --replacement-is-regex \
  --marker 'OpenCV 5: normalize NMS indices' \
  --label 'nms repl cv' \
  || fail "patch failed: nms repl cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_7_nms_repl_video_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_7_nms_repl_video_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --replacement-is-regex \
  --expected-count 2 \
  --marker 'OpenCV 5: normalize NMS indices' \
  --label 'nms repl video' \
  || fail "patch failed: nms repl video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_7_idx_cv_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_7_idx_cv_replacement.txt" \
  --omit-trailing-newline \
  --marker 'idx = int(i)  # OpenCV 5 NMS indices are already plain integers' \
  --label 'idx cv' \
  || fail "patch failed: idx cv"

/bin/bash "$PATCH_SH" \
  "$VIDEO" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_8_idx_video_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/VIDEO/fix_opencv_mcp_VIDEO_8_idx_video_replacement.txt" \
  --omit-trailing-newline \
  --expected-count 2 \
  --marker 'idx = int(i)  # OpenCV 5 NMS indices are already plain integers' \
  --label 'idx video' \
  || fail "patch failed: idx video"

/bin/bash "$PATCH_SH" \
  "$CV" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_8_face_dnn_regex_anchor.regex" \
  "${PATCH_DIR}/fix_opencv_mcp/CV/fix_opencv_mcp_CV_8_face_dnn_regex_replacement.regex" \
  --include-trailing-newline \
  --anchor-is-regex \
  --regex-dotall \
  --marker '# cv5_dnn_compat: OpenCV 5 has no readNetFromCaffe; use YuNet ONNX.' \
  --label 'face dnn regex' \
  || fail "patch failed: face dnn regex"

for f in "$CV" "$VIDEO"; do
  grep -Fq 'cv5_dnn_compat' "$f" \
    || fail "OpenCV 5 DNN patch marker missing in $f"
done
if grep -Fq 'readNetFromDarknet' "$CV" "$VIDEO"; then
  fail "readNetFromDarknet calls still present"
fi
if grep -Fq 'cv2.dnn.readNetFromCaffe' "$CV"; then
  fail "readNetFromCaffe calls still present"
fi

# --- B-09: HoughLinesP shape changed in OpenCV 5 ---------------------------
# OpenCV 5 returns (N, 4) rather than (N, 1, 4), so unpacking line[0] fails.
# ravel() accepts both shapes and keeps the legacy line fields unchanged.
IMAGE_PROCESSING="$VENV_SITE/opencv_mcp_server/image_processing.py"
[ -f "$IMAGE_PROCESSING" ] || fail "opencv image_processing.py not found at $IMAGE_PROCESSING"
/bin/bash "$PATCH_SH" \
  "$IMAGE_PROCESSING" \
  "${PATCH_DIR}/fix_opencv_mcp/IMAGE_PROCESSING/fix_opencv_mcp_IMAGE_PROCESSING_1_lines_p_ravel_anchor.txt" \
  "${PATCH_DIR}/fix_opencv_mcp/IMAGE_PROCESSING/fix_opencv_mcp_IMAGE_PROCESSING_1_lines_p_ravel_replacement.txt" \
  --include-trailing-newline \
  --marker '# WORKBUDDY_OPENCV_LINES_P_FIX: OpenCV 5 returns (N, 4).' \
  --label 'lines p ravel' \
  || fail "patch failed: lines p ravel"
grep -Fq 'WORKBUDDY_OPENCV_LINES_P_FIX' "$IMAGE_PROCESSING" \
  || fail "OpenCV HoughLinesP shape patch did not land"

# --- Models: pinned ONNX files with checksums ------------------------------
MODEL_DIR="${HOME}/.local/share/opencv-mcp-models"
mkdir -p "$MODEL_DIR"
YOLO_URL='https://media.githubusercontent.com/media/onnx/models/4c46cd00fbdb7cd30b6c1c17ab54f2e1f4f7b177/validated/vision/object_detection_segmentation/yolov3/model/yolov3-10.onnx'
YOLO_SHA='1f4613c3d04416dfd2c1960b8737aa5292994238dfecbe9c1ee7147e9a92439f'
YUNET_URL='https://media.githubusercontent.com/media/opencv/opencv_zoo/f12e12798e8314f7c074a6656816c048dcc95b7a/models/face_detection_yunet/face_detection_yunet_2023mar.onnx'
YUNET_SHA='8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4'
download_checked() {
  local url="$1" sha="$2" dest="$3" part="${3}.part"
  if [ -f "$dest" ] && echo "$sha  $dest" | sha256sum -c - >/dev/null 2>&1; then
    echo "OK: $(basename "$dest") already present with correct checksum"
    return 0
  fi
  curl -fsSL --retry 3 -o "$part" "$url" \
    || fail "could not download $(basename "$dest")"
  echo "$sha  $part" | sha256sum -c - \
    || fail "checksum mismatch for $(basename "$dest")"
  mv -f "$part" "$dest"
}
download_checked "$YOLO_URL" "$YOLO_SHA" "$MODEL_DIR/yolov3-10.onnx"
download_checked "$YUNET_URL" "$YUNET_SHA" "$MODEL_DIR/face_detection_yunet_2023mar.onnx"
curl -fsSL --retry 3 -o "$MODEL_DIR/coco.names" \
  "https://raw.githubusercontent.com/pjreddie/darknet/master/data/coco.names"
[ -s "$MODEL_DIR/coco.names" ] || fail "coco.names download is empty"
# The Darknet files are no longer used; do not carry them in the image.
rm -f "$MODEL_DIR/yolov3.weights" "$MODEL_DIR/yolov3.cfg"

# In-build smoke test: both ONNX models must actually load and run.
OPENCV_DNN_MODELS_DIR="$MODEL_DIR" "${VIRTUAL_ENV}/bin/python3" - <<'PY'
import cv2  # noqa: F401
import numpy as np
from opencv_mcp_server.cv5_dnn_compat import (
    detect_faces_yunet,
    load_face_detector_yunet,
    load_yolo_onnx,
    yolo_onnx_detections,
)

image = np.zeros((416, 416, 3), dtype=np.uint8)
net = load_yolo_onnx()
boxes, confidences, classes = yolo_onnx_detections(net, image, 416, 416, 0.5, 0.4)
detector = load_face_detector_yunet(confidence_threshold=0.5)
faces = detect_faces_yunet(detector, image)
print(f"OK: ONNX DNN smoke test: {len(boxes)} boxes, {len(faces)} faces")
PY

"${VIRTUAL_ENV}/bin/python3" - <<'PY'
# ruff: noqa: RUF100
# flake8: noqa: E501, LN001, TRY003
# pylint: disable=invalid-name,line-too-long,no-member
"""Verify find_shapes_tool(lines_p) on synthetic straight edges."""

import cv2
import numpy as np
from opencv_mcp_server.image_processing import find_shapes_tool

image = np.full((200, 300, 3), 255, dtype=np.uint8)
cv2.line(image, (20, 40), (280, 40), (0, 0, 0), 2)
cv2.line(image, (20, 160), (280, 160), (0, 0, 0), 2)
path = "/tmp/wb_opencv_lines_p_smoke.png"
cv2.imwrite(path, image)
result = find_shapes_tool(
    path, "lines_p", threshold=50, min_line_length=100, max_line_gap=5
)
if "error" in result or result.get("shape_count", 0) < 2:
    raise SystemExit(f"FAIL: find_shapes_tool(lines_p) returned {result!r}")
print(f"OK: find_shapes_tool(lines_p) found {result['shape_count']} lines")
PY

log "Done patching opencv-mcp-server."
