#!/usr/bin/env bash
# Combined, fail-visible fix for opencv-mcp-server: B-03, B-04, B-05 and B-06.
# If any expected pattern is missing, the build must fail so this fix is reviewed.
set -o pipefail
set -o errtrace
set -o nounset
set -o errexit

fail() {
  echo "$(date +'%Y-%m-%d %H:%M:%S'): FAIL: $*" >&2
  exit 1
}

[ -n "${VIRTUAL_ENV:-}" ] || fail "VIRTUAL_ENV is not set"
[ -x "${VIRTUAL_ENV}/bin/python3" ] \
  || fail "venv python3 not found at ${VIRTUAL_ENV}/bin/python3"
VENV_SITE="$(${VIRTUAL_ENV}/bin/python3 -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"

VIDEO="$VENV_SITE/opencv_mcp_server/video_processing.py"
BASICS="$VENV_SITE/opencv_mcp_server/image_basics.py"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching opencv-mcp-server (B-03 + B-04 + B-05)."

# --- B-04: missing platform import -----------------------------------------
[ -f "$VIDEO" ] || fail "opencv video_processing.py not found at $VIDEO"
if grep -q '^import platform$' "$VIDEO"; then
  echo "$(date +'%Y-%m-%d %H:%M:%S'): OK: platform import already present"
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
  echo "$(date +'%Y-%m-%d %H:%M:%S'): OK: COLOR_BGR2BGR already fixed upstream"
else
${VIRTUAL_ENV}/bin/python3 - "$BASICS" <<'PY'
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")

legacy = '"BGR": cv2.COLOR_BGR2BGR,  # Identity'
if legacy not in s:
    raise SystemExit("FAIL: COLOR_BGR2BGR pattern missing in Python patch step")

s = s.replace(
    legacy,
    '"BGR": None,  # Identity; handled explicitly below',
)
s = s.replace(
    "    converted = cv2.cvtColor(img, conversion_code)",
    "    converted = cv2.cvtColor(img, conversion_code) if conversion_code is not None else img",
)
p.write_text(s, encoding="utf-8")
PY
fi

grep -Fq '"BGR": None' "$BASICS" \
  || fail "OpenCV color constant patch did not land"
grep -Fq 'if conversion_code is not None' "$BASICS" \
  || fail "OpenCV identity-conversion guard did not land"

# --- B-05: invalid reverse color constants and missing BGR_* keys -----------
# OpenCV 5.x has no cv2.COLOR_HSL2BGR; the tool must use COLOR_HLS2BGR.
# The generated reverse map also lacked all BGR_* forward keys, so conversions
# with source_space="BGR" failed even after the crash was removed.
${VIRTUAL_ENV}/bin/python3 - "$BASICS" <<'PY'
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")

old = '''    # Create reverse mappings
    for src, code in list(color_space_map.items()):
        if src != "BGR":
            color_space_map[src + "_BGR"] = eval(f"cv2.COLOR_{src}2BGR")
'''
new = '''    # Create explicit forward and reverse mappings. OpenCV 5.x does not expose
    # cv2.COLOR_HSL2BGR; the HSL name maps to OpenCV's HLS constants.
    color_space_map.update({
        "BGR_BGR": None,
        "BGR_RGB": cv2.COLOR_BGR2RGB,
        "BGR_GRAY": cv2.COLOR_BGR2GRAY,
        "BGR_HSV": cv2.COLOR_BGR2HSV,
        "BGR_LAB": cv2.COLOR_BGR2LAB,
        "BGR_YCrCb": cv2.COLOR_BGR2YCrCb,
        "BGR_XYZ": cv2.COLOR_BGR2XYZ,
        "BGR_HSL": cv2.COLOR_BGR2HLS,
        "BGR_YUV": cv2.COLOR_BGR2YUV,
        "RGB_BGR": cv2.COLOR_RGB2BGR,
        "GRAY_BGR": cv2.COLOR_GRAY2BGR,
        "HSV_BGR": cv2.COLOR_HSV2BGR,
        "LAB_BGR": cv2.COLOR_LAB2BGR,
        "YCrCb_BGR": cv2.COLOR_YCrCb2BGR,
        "XYZ_BGR": cv2.COLOR_XYZ2BGR,
        "HSL_BGR": cv2.COLOR_HLS2BGR,
        "YUV_BGR": cv2.COLOR_YUV2BGR,
    })
'''

if old in s:
    if s.count(old) != 1:
        raise SystemExit("FAIL: reverse color map target is not unique")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")
    print("OK: OpenCV reverse color map replaced")
elif new in s:
    print("OK: OpenCV reverse color map already patched")
elif (
    'eval(f"cv2.COLOR_{src}2BGR")' not in s
    and "COLOR_HLS2BGR" in s
    and '"BGR_GRAY"' in s
):
    print("OK: OpenCV reverse color map already fixed upstream")
else:
    raise SystemExit(
        "FAIL: reverse color map target not found; upstream changed, review this fix"
    )
PY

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
# The wrapper calls xdg-open synchronously after saving images and videos. In a
# container this can hang the server and opens unwanted windows. There are two
# viewer helpers: one in utils.py and a second, local copy in
# video_processing.py. Disable both; the cv2 save operations remain unchanged.
UTILS="$VENV_SITE/opencv_mcp_server/utils.py"
echo "$(date +'%Y-%m-%d %H:%M:%S'): Patching OpenCV viewer side effects (B-06)."
[ -f "$UTILS" ] || fail "opencv utils.py not found at $UTILS"
[ -f "$VIDEO" ] || fail "opencv video_processing.py not found at $VIDEO"

${VIRTUAL_ENV}/bin/python3 - "$UTILS" "$VIDEO" <<'PY'
import pathlib
import re
import sys

utils_path = pathlib.Path(sys.argv[1])
video_path = pathlib.Path(sys.argv[2])

u = utils_path.read_text(encoding="utf-8")
if "xdg-open" not in u:
    print("OK: utils.py viewer calls already disabled upstream or by this fix")
else:

    image_pat = re.compile(
        r"def open_image_with_system_viewer\(image_path: str\) -> None:.*?(?=\ndef open_video_with_system_viewer)",
        re.S,
    )
    video_pat = re.compile(
        r"def open_video_with_system_viewer\(video_path: str\) -> None:.*?(?=\ndef get_video_output_folder)",
        re.S,
    )
    image_new = '''def open_image_with_system_viewer(image_path: str) -> None:
    """Disabled for MCP: do not launch a GUI image viewer."""
    logger.debug("GUI image viewer launch disabled: %s", image_path)
    return None

'''
    video_new = '''def open_video_with_system_viewer(video_path: str) -> None:
    """Disabled for MCP: do not launch a GUI video player."""
    logger.debug("GUI video player launch disabled: %s", video_path)
    return None

'''
    u1, n1 = image_pat.subn(image_new, u, count=1)
    if n1 != 1:
        raise SystemExit(f"FAIL: utils.py image viewer replacement count={n1}")
    u2, n2 = video_pat.subn(video_new, u1, count=1)
    if n2 != 1:
        raise SystemExit(f"FAIL: utils.py video viewer replacement count={n2}")
    if "xdg-open" in u2:
        raise SystemExit("FAIL: xdg-open remains in utils.py after patching")
    utils_path.write_text(u2, encoding="utf-8")
    print("OK: utils.py viewer calls disabled")

v = video_path.read_text(encoding="utf-8")
if "xdg-open" not in v:
    print("OK: video_processing.py viewer calls already disabled upstream or by this fix")
else:
    local_video_pat = re.compile(
        r"def open_video_with_system_viewer\(video_path: str\) -> None:.*?(?=\n# Tool implementations)",
        re.S,
    )
    local_video_new = '''def open_video_with_system_viewer(video_path: str) -> None:
    """Disabled for MCP: do not launch a GUI video player."""
    logger.debug("GUI video player launch disabled: %s", video_path)
    return None

'''
    v2, n = local_video_pat.subn(local_video_new, v, count=1)
    if n != 1:
        raise SystemExit(f"FAIL: video_processing.py viewer replacement count={n}")
    if "xdg-open" in v2:
        raise SystemExit("FAIL: xdg-open remains in video_processing.py after patching")
    video_path.write_text(v2, encoding="utf-8")
    print("OK: video_processing.py viewer calls disabled")
PY

for f in "$UTILS" "$VIDEO"; do
  if grep -Fq 'xdg-open' "$f"; then
    fail "OpenCV xdg-open calls still present in $f"
  fi
  if ! grep -Fq 'Disabled for MCP' "$f"; then
    echo "$(date +'%Y-%m-%d %H:%M:%S'): OK: viewer calls absent upstream in $f"
  fi
done

# --- B-07: OpenCV 5 removed the Darknet importer ---------------------------
# OpenCV 5.1.0 has neither cv2.dnn.readNetFromDarknet nor a "darknet" mode in
# cv2.dnn.readNet.  Use the ONNX version of YOLOv3 instead and keep the legacy
# tool output format via a small compatibility module.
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

${VIRTUAL_ENV}/bin/python3 - "$CV" "$VIDEO" <<'PY'
import pathlib
import re
import sys

cv_path = pathlib.Path(sys.argv[1])
video_path = pathlib.Path(sys.argv[2])
cv = cv_path.read_text(encoding="utf-8")
video = video_path.read_text(encoding="utf-8")
marker = "cv5_dnn_compat"

if marker in cv and marker in video:
    print("OK: OpenCV 5 DNN patch already present")
    raise SystemExit(0)

cv_import_old = "from .utils import get_image_info, save_and_display, get_timestamp\n"
video_import_old = (
    "from .utils import get_image_info, save_and_display, get_timestamp, "
    "get_video_output_folder, open_image_with_system_viewer\n"
)
cv_import_new = (
    cv_import_old
    + "from .cv5_dnn_compat import (  # cv5_dnn_compat: OpenCV 5 DNN compatibility\n"
    + "    load_yolo_onnx, yolo_onnx_path, yolo_onnx_detections,\n"
    + "    load_face_detector_yunet, detect_faces_yunet,\n"
    + ")\n"
)
video_import_new = (
    video_import_old
    + "from .cv5_dnn_compat import (  # cv5_dnn_compat: OpenCV 5 DNN compatibility\n"
    + "    load_yolo_onnx, yolo_onnx_path, yolo_onnx_detections,\n"
    + ")\n"
)

for path, text, old, new in (
    (cv_path, cv, cv_import_old, cv_import_new),
    (video_path, video, video_import_old, video_import_new),
):
    if text.count(old) != 1:
        raise SystemExit(f"FAIL: utils import anchor not unique in {path}")

cv = cv.replace(cv_import_old, cv_import_new, 1)
video = video.replace(video_import_old, video_import_new, 1)

# Default model files: ONNX rather than Darknet weights/config.
cv_default_old = '''        if model_path is None:
            model_path = os.path.join(model_dir, "yolov3.weights")

        if config_path is None:
            config_path = os.path.join(model_dir, "yolov3.cfg")

'''
cv_default_new = '''        if model_path is None:
            model_path = yolo_onnx_path()  # cv5_dnn_compat: ONNX model

'''
if cv.count(cv_default_old) != 1:
    raise SystemExit("FAIL: computer_vision.py YOLO default block not found")
cv = cv.replace(cv_default_old, cv_default_new, 1)

video_default_old = '''        if model_path is None:
            model_path = os.path.join(model_dir, "yolov3.weights")

        if config_path is None:
            config_path = os.path.join(model_dir, "yolov3.cfg")

'''
video_default_new = '''        if model_path is None:
            model_path = yolo_onnx_path()  # cv5_dnn_compat: ONNX model

'''
if video.count(video_default_old) != 2:
    raise SystemExit("FAIL: video_processing.py YOLO default blocks not found twice")
video = video.replace(video_default_old, video_default_new)

# Existence checks: one ONNX file replaces weights+cfg.
exists_old = "model_files_exist = os.path.exists(model_path) and os.path.exists(config_path)"
exists_new = "model_files_exist = os.path.exists(model_path)"
if cv.count(exists_old) != 1 or video.count(exists_old) != 2:
    raise SystemExit("FAIL: model existence check anchors changed")
cv = cv.replace(exists_old, exists_new, 1)
video = video.replace(exists_old, exists_new)

# Loaders.
loader_old = "net = cv2.dnn.readNetFromDarknet(config_path, model_path)"
loader_new = "net = load_yolo_onnx(model_path)"
if cv.count(loader_old) != 1 or video.count(loader_old) != 2:
    raise SystemExit("FAIL: readNetFromDarknet call sites changed")
cv = cv.replace(loader_old, loader_new, 1)
video = video.replace(loader_old, loader_new)

# Image tool: replace output-layer discovery, blob, and legacy detection loop.
cv_parse_re = re.compile(
    r"        # Get output layer names\n.*?(?=        # Apply non-maximum suppression)",
    re.S,
)
cv_parse_new = '''        # cv5_dnn_compat: ONNX YOLOv3 emits boxes/scores/indices.
        boxes, confidences, class_ids = yolo_onnx_detections(
            net, img, width, height, confidence_threshold, nms_threshold
        )

'''
cv, n = cv_parse_re.subn(cv_parse_new, cv, count=1)
if n != 1:
    raise SystemExit(f"FAIL: computer_vision.py detection loop replacement count={n}")

# Video tools: two copies of the per-frame blob + legacy detection loop.
video_parse_re = re.compile(
    r"            # Create a blob from the frame\n.*?(?=            # Apply non-maximum suppression)",
    re.S,
)
video_parse_new = '''            # cv5_dnn_compat: ONNX YOLOv3 emits boxes/scores/indices.
            boxes, confidences, class_ids = yolo_onnx_detections(
                net, frame, width, height, confidence_threshold, nms_threshold
            )

'''
video, n = video_parse_re.subn(video_parse_new, video, count=2)
if n != 2:
    raise SystemExit(f"FAIL: video_processing.py detection loop replacement count={n}")

# OpenCV 5's NMSBoxes returns numpy scalars; the legacy loop indexes them as
# sequences. Normalize to plain Python integers before drawing results.
nms_re = re.compile(
    r"(?P<indent>[ \t]+)# Ensure indices is properly formatted "
    r"\(OpenCV 4\.5\.4\+ compatibility\)\n"
    r"(?P=indent)if isinstance\(indices, np\.ndarray\):\n"
    r"(?P=indent)    indices = indices\.flatten\(\)\n"
)

def nms_repl(match):
    indent = match.group("indent")
    return (
        f"{indent}# OpenCV 5: normalize NMS indices to plain integers.\n"
        f"{indent}indices = np.asarray(indices).flatten().astype(int).tolist()\n"
    )

cv, n = nms_re.subn(nms_repl, cv, count=1)
video, n_video = nms_re.subn(nms_repl, video)
if n != 1 or n_video != 2:
    raise SystemExit(
        f"FAIL: NMS normalization counts cv={n}, video={n_video}"
    )
idx_old = "idx = i if isinstance(i, int) else i[0]"
idx_new = "idx = int(i)  # OpenCV 5 NMS indices are already plain integers"
if cv.count(idx_old) != 1 or video.count(idx_old) != 2:
    raise SystemExit("FAIL: NMS index extraction anchors changed")
cv = cv.replace(idx_old, idx_new, 1)
video = video.replace(idx_old, idx_new)

# --- B-08: OpenCV 5 removed the Caffe importer (DNN face detection) --------
face_re = re.compile(
    r"        elif method\.lower\(\) == 'dnn':\n.*?(?=        else:\n            raise ValueError\(f\"Unsupported face detection method)",
    re.S,
)
face_new = '''        elif method.lower() == 'dnn':
            # cv5_dnn_compat: OpenCV 5 has no readNetFromCaffe; use YuNet ONNX.
            model_path = os.path.join(
                os.environ.get("OPENCV_DNN_MODELS_DIR", "models"),
                "face_detection_yunet_2023mar.onnx",
            )
            if not os.path.exists(model_path):
                download_instructions = (
                    f"YuNet ONNX model not found at {model_path}. "
                    "Download face_detection_yunet_2023mar.onnx from "
                    "https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet "
                    "or set OPENCV_DNN_MODELS_DIR to the directory containing it."
                )
                logger.warning(download_instructions)
                return {
                    "error": "YuNet ONNX model not found",
                    "download_instructions": download_instructions,
                    "face_count": 0,
                    "faces": [],
                }
            try:
                face_detector = load_face_detector_yunet(
                    model_path, confidence_threshold, 0.3
                )
                faces = detect_faces_yunet(face_detector, img)
            except Exception as e:
                logger.error(f"Error loading DNN face model: {str(e)}")
                return {
                    "error": f"Failed to load DNN model: {str(e)}",
                    "info": {"model_path": model_path},
                }

            for i, face in enumerate(faces):
                face["index"] = i
                x, y, fw, fh = face["x"], face["y"], face["width"], face["height"]
                confidence = face["confidence"]
                if draw:
                    cv2.rectangle(img_copy, (x, y), (x + fw, y + fh), color, thickness)
                    text = f"{confidence:.2f}"
                    y_text = y - 10 if y - 10 > 10 else y + 10
                    cv2.putText(img_copy, text, (x, y_text),
                                cv2.FONT_HERSHEY_SIMPLEX, 0.5, color, 2)

'''
cv, n = face_re.subn(face_new, cv, count=1)
if n != 1:
    raise SystemExit(f"FAIL: DNN face detection branch replacement count={n}")

cv_path.write_text(cv, encoding="utf-8")
video_path.write_text(video, encoding="utf-8")
print("OK: OpenCV 5 DNN patches applied")
PY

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
OPENCV_DNN_MODELS_DIR="$MODEL_DIR" ${VIRTUAL_ENV}/bin/python3 - <<'PY'
import cv2
import numpy as np

from opencv_mcp_server.cv5_dnn_compat import (  # noqa: E402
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

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching opencv-mcp-server."
