#!/usr/bin/env bash
# Install the DuckDB command-line client from the current upstream release.
# The release tag and asset name are discovered at build time and are never pinned here.
# A failed download or a failed smoke test aborts the build.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

BINDIR="${WB_DUCKDB_BINDIR:-/usr/local/bin}"
VERSION_URL="${WB_DUCKDB_VERSION_URL:-https://duckdb.org/data/latest_stable_version.txt}"
API_URL="${WB_DUCKDB_RELEASES_API:-https://api.github.com/repos/duckdb/duckdb/releases/latest}"

for cmd in curl tar jq; do
  command -v "$cmd" >/dev/null 2>&1 || fail "required command '$cmd' is missing"
done
mkdir -p "$BINDIR" || fail "cannot create target directory '$BINDIR'"
[ -w "$BINDIR" ] || fail "target directory '$BINDIR' is not writable"

WORK="$(mktemp -d /tmp/wb-duckdb.XXXXXX)" || fail "cannot create a temporary directory"
trap 'rm -rf "$WORK"' EXIT

# Prefer DuckDB's own version endpoint, which is not subject to the GitHub API
# rate limit that can return HTTP 403 on shared CI runners.
# Fall back to the GitHub releases API for custom or future release layouts.
TAG=""
ASSET_NAME=""
VERSION=""
if curl -fsSL --retry 2 --retry-all-errors --connect-timeout 20 --max-time 60 \
     "$VERSION_URL" -o "$WORK/version.txt"; then
  VERSION="$(tr -d '[:space:]' < "$WORK/version.txt")"
  VERSION="${VERSION#v}"
  case "$VERSION" in
    [0-9]*)
      TAG="v${VERSION}"
      ASSET_NAME="duckdb-cli-linux-amd64.tar.gz"
      ;;
    *) VERSION="" ;;
  esac
fi
if [ -z "$TAG" ]; then
  log "DuckDB version endpoint unavailable; trying the release API at $API_URL."
  curl -fsSL --retry 3 --connect-timeout 20 "$API_URL" -o "$WORK/release.json" \
    || fail "could not determine the DuckDB release version from $VERSION_URL or $API_URL"
  TAG="$(jq -r '.tag_name // empty' "$WORK/release.json")"
  [ -n "$TAG" ] && [ "$TAG" != "null" ] \
    || fail "the DuckDB release API response did not contain a tag_name"
  ASSET_NAME="$(jq -r '
    [.assets[]
     | select((.name | ascii_downcase | contains("cli"))
              and (.name | ascii_downcase | contains("linux"))
              and (.name | ascii_downcase | contains("amd64")))] as $assets
    | [$assets[] | select(.name | endswith(".tar.gz"))
                  | select(.name | contains("musl") | not)] as $preferred
    | ($preferred[0] // $assets[0] // {})
    | .name // empty
  ' "$WORK/release.json")"
  [ -n "$ASSET_NAME" ] && [ "$ASSET_NAME" != "null" ] \
    || fail "no DuckDB CLI asset for Linux amd64 was found in release $TAG"
fi

log "Installing DuckDB CLI $TAG into $BINDIR."
MIRRORS="${WB_DUCKDB_MIRRORS:-$(github_proxy_url https://github.com)}"
CANDIDATES=()
if [ -n "$VERSION" ]; then
  CANDIDATES+=("https://install.duckdb.org/${TAG}/${ASSET_NAME}")
fi
for prefix in $MIRRORS; do
  CANDIDATES+=("${prefix%/}/duckdb/duckdb/releases/download/${TAG}/${ASSET_NAME}")
done
CANDIDATES+=("https://github.com/duckdb/duckdb/releases/download/${TAG}/${ASSET_NAME}")
DOWNLOADED=0
for candidate in "${CANDIDATES[@]}"; do
  log "Trying $candidate"
  if curl -fsSL --connect-timeout 20 --max-time 240 --retry 2 --retry-all-errors \
       -o "$WORK/duckdb-archive" "$candidate"; then
    DOWNLOADED=1
    break
  fi
done
[ "$DOWNLOADED" -eq 1 ] || fail "could not download any DuckDB CLI archive for $TAG"
mkdir -p "$WORK/unpacked" || fail "cannot create extraction directory"
case "$ASSET_NAME" in
  *.tar.gz)
    tar --no-same-owner --no-same-permissions --touch -xzf "$WORK/duckdb-archive" \
      -C "$WORK/unpacked" || fail "could not unpack $ASSET_NAME"
    ;;
  *.zip)
    command -v unzip >/dev/null 2>&1 || fail "required command 'unzip' is missing for $ASSET_NAME"
    unzip -q "$WORK/duckdb-archive" -d "$WORK/unpacked" \
      || fail "could not unpack $ASSET_NAME"
    ;;
  *)
    fail "unsupported archive format for $ASSET_NAME"
    ;;
esac

BINARY="$(find "$WORK/unpacked" -type f -name duckdb -perm -u+x -print -quit)"
[ -n "$BINARY" ] || fail "no DuckDB CLI binary found in $ASSET_NAME"
install -m 0755 "$BINARY" "$BINDIR/duckdb" \
  || fail "could not install the DuckDB CLI into $BINDIR/duckdb"

"$BINDIR/duckdb" --version >/dev/null 2>&1 \
  || fail "the installed DuckDB CLI does not respond to --version"
RESULT="$("$BINDIR/duckdb" -c 'select 42 as answer' 2>&1)" \
  || fail "the DuckDB CLI could not run a SQL query: $RESULT"
case "$RESULT" in
  *42*) ;;
  *) fail "the DuckDB CLI query result does not contain 42: $RESULT" ;;
esac

log "OK: DuckDB CLI $TAG installed at $BINDIR/duckdb."
