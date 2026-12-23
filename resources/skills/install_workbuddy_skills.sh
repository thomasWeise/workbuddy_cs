#!/usr/bin/env bash
# Install selected WorkBuddy skills from their original public sources.
# This installer deliberately has no local-source path: third-party skill
# content must not be vendored into the workbuddy_cs repository.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
HELPER="${SCRIPT_DIR}/skill_installer_lib.py"
MANIFEST="${SCRIPT_DIR}/manifest.tsv"
USER_SKILLS_DIR="${HOME}/.workbuddy/skills"
BUILTIN_SKILLS_DIR="/opt/WorkBuddy/resources/app.asar.unpacked/resources/plugins/workbuddy-builtin/skills"
SKILLHUB_BASE="${SKILLHUB_BASE:-https://lightmake.site}"
WORK_DIR=""

cleanup() {
  if [ -n "$WORK_DIR" ] && [ -d "$WORK_DIR" ]; then
    rm -rf -- "$WORK_DIR"
  fi
}
trap cleanup EXIT

usage() {
  printf 'usage: %s [MANIFEST]\n' "$0" >&2
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command is missing: $1"
}

download_file() {
  local source="$1"
  local destination="$2"
  local url=""
  local slug=""
  local namespace=""

  case "$source" in
    skillhub:*)
      local coordinate="${source#skillhub:}"
      case "$coordinate" in
        */*)
          namespace="${coordinate%/*}"
          slug="${coordinate##*/}"
          ;;
        *)
          slug="$coordinate"
          namespace=""
          ;;
      esac
      [ -n "$slug" ] || fail "empty SkillHub slug in source: $source"
      if [ -n "$namespace" ]; then
        curl -fsSL --retry 3 --retry-delay 1 --get \
          --data-urlencode "slug=$slug" \
          --data-urlencode "namespace=$namespace" \
          "${SKILLHUB_BASE}/api/v1/download" -o "$destination"
      else
        curl -fsSL --retry 3 --retry-delay 1 --get \
          --data-urlencode "slug=$slug" \
          "${SKILLHUB_BASE}/api/v1/download" -o "$destination"
      fi
      return 0
      ;;
    github:*)
      url="https://github.com/${source#github:}"
      ;;
    http://*|https://*)
      url="$source"
      ;;
    *)
      fail "unsupported remote source: $source"
      ;;
  esac

  case "$url" in
    *github.com*) url="$(github_proxy_url "$url")" ;;
  esac
  curl -fsSL --retry 3 --retry-delay 1 "$url" -o "$destination"
}

package_root() {
  local extracted="$1"
  local roots

  if [ -f "$extracted/SKILL.md" ]; then
    printf '%s\n' "$extracted"
    return 0
  fi
  roots=$(find "$extracted" -mindepth 1 -maxdepth 2 -name SKILL.md -printf '%h\n')
  [ "$(printf '%s\n' "$roots" | sed '/^$/d' | wc -l)" -eq 1 ] \
    || fail "archive must contain exactly one SKILL.md at depth 0 or 1"
  printf '%s\n' "$roots"
}

install_one() {
  local name="$1"
  local source="$2"
  local target="${USER_SKILLS_DIR}/${name}"
  local archive=""
  local extracted=""
  local root=""

  case "$name" in
    *[!a-z0-9._-]*|'') fail "invalid skill name: $name" ;;
  esac

  if [ -f "${BUILTIN_SKILLS_DIR}/${name}/SKILL.md" ]; then
    log "SKIP: $name is already installed as a built-in skill"
    return 0
  fi

  if [ -f "$target/SKILL.md" ]; then
    "${PYTHON_BIN}" "$HELPER" verify "$target" \
      || fail "existing skill installation is invalid: $name"
    printf '{"name":"%s","source":"%s","installer":"workbuddy_cs"}\n' \
      "$name" "$source" > "${target}/_wb_installed_skill.json"
    log "SKIP: $name is already installed at $target"
    return 0
  fi

  mkdir -p -- "$USER_SKILLS_DIR"
  archive="${WORK_DIR}/${name}.zip"
  extracted="${WORK_DIR}/${name}.extracted"
  download_file "$source" "$archive"
  mkdir -p -- "$extracted"
  "${PYTHON_BIN}" -m zipfile -e "$archive" "$extracted" \
    || fail "cannot extract downloaded archive for $name"
  root=$(package_root "$extracted")
  "${PYTHON_BIN}" "$HELPER" validate "$root" \
    || fail "invalid downloaded skill: $name"
  rm -rf -- "$target"
  mkdir -p -- "$target"
  cp -R -- "$root"/. "$target"/

  printf '{"name":"%s","source":"%s","installer":"workbuddy_cs"}\n' \
    "$name" "$source" > "${target}/_wb_installed_skill.json"

  "${PYTHON_BIN}" "$HELPER" dedupe "$target" \
    || fail "de-duplication failed for $name"
  "${PYTHON_BIN}" "$HELPER" verify "$target" \
    || fail "verification failed for $name"
  log "OK: installed $name from $source at $target"
}

if [ "$#" -gt 1 ]; then
  usage
  exit 2
fi
if [ "$#" -eq 1 ]; then
  MANIFEST="$1"
fi

[ -f "$MANIFEST" ] || fail "manifest not found: $MANIFEST"
[ -f "$HELPER" ] || fail "helper module not found: $HELPER"
PYTHON_BIN="${VIRTUAL_ENV:-/home/user/venv}/bin/python3"
[ -x "$PYTHON_BIN" ] || fail "venv python3 is missing: $PYTHON_BIN"

require_command curl

WORK_DIR=$(mktemp -d)

log "Installing WorkBuddy skills from remote sources in $MANIFEST"
while IFS='|' read -r name source extra || [ -n "$name" ]; do
  name="${name%$'\r'}"
  source="${source%$'\r'}"
  extra="${extra%$'\r'}"
  case "$name" in
    ''|'#'*|'name') continue ;;
  esac
  [ -z "$extra" ] || fail "manifest must contain exactly two columns: name|source"
  install_one "$name" "$source"
done < "$MANIFEST"

log "OK: all WorkBuddy skills from $MANIFEST are installed"
