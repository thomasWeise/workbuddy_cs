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
if "xdg-open" not in u and "Disabled for MCP" in u:
    print("OK: utils.py viewer calls already disabled")
else:
    if "xdg-open" not in u:
        raise SystemExit("FAIL: xdg-open absent in utils.py but patch marker missing")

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
if "xdg-open" not in v and "Disabled for MCP" in v:
    print("OK: video_processing.py viewer calls already disabled")
else:
    if "xdg-open" not in v:
        raise SystemExit(
            "FAIL: xdg-open absent in video_processing.py but patch marker missing"
        )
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
  grep -Fq 'Disabled for MCP' "$f" \
    || fail "OpenCV viewer patch did not land in $f"
  if grep -Fq 'xdg-open' "$f"; then
    fail "OpenCV xdg-open calls still present in $f"
  fi
done

MODEL_DIR="${HOME}/.local/share/opencv-mcp-models"
mkdir -p "$MODEL_DIR"
curl -fsSL --retry 3 -o "$MODEL_DIR/yolov3.weights" \
  "https://pjreddie.com/media/files/yolov3.weights"
curl -fsSL --retry 3 -o "$MODEL_DIR/yolov3.cfg" \
  "https://raw.githubusercontent.com/pjreddie/darknet/master/cfg/yolov3.cfg"
curl -fsSL --retry 3 -o "$MODEL_DIR/coco.names" \
  "https://raw.githubusercontent.com/pjreddie/darknet/master/data/coco.names"

echo "$(date +'%Y-%m-%d %H:%M:%S'): Done patching opencv-mcp-server."
