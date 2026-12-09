#!/usr/bin/env bash
# Combined, fail-visible fix for opencv-mcp-server: B-03, B-04 and B-05.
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
grep -q '^import platform$' "$VIDEO" \
  && fail "platform import already present; review/remove this fix"
grep -q 'platform.system()' "$VIDEO" \
  || fail "platform.system() call missing; upstream changed"
sed -i '9i import platform' "$VIDEO"
grep -q '^import platform$' "$VIDEO" \
  || fail "platform import patch did not land"

# --- B-03: removed cv2.COLOR_BGR2BGR constant -------------------------------
[ -f "$BASICS" ] || fail "opencv image_basics.py not found at $BASICS"
grep -Fq '"BGR": cv2.COLOR_BGR2BGR,  # Identity' "$BASICS" \
  || fail "COLOR_BGR2BGR pattern missing; upstream changed, review/remove this fix"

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

MODEL_DIR="${HOME}/.local/share/opencv-mcp-models"
mkdir -p "$MODEL_DIR"
curl -fsSL --retry 3 -o "$MODEL_DIR/yolov3.weights" \
  "https://pjreddie.com/media/files/yolov3.weights"
curl -fsSL --retry 3 -o "$MODEL_DIR/yolov3.cfg" \
  "https://raw.githubusercontent.com/pjreddie/darknet/master/cfg/yolov3.cfg"
curl -fsSL --retry 3 -o "$MODEL_DIR/coco.names" \
  "https://raw.githubusercontent.com/pjreddie/darknet/master/data/coco.names"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching opencv-mcp-server."
