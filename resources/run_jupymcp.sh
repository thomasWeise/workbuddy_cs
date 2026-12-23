#!/usr/bin/env bash

# Launch jupymcp from a user-writable directory.
# jupymcp creates Jupyter kernel connection files relative to its current
# working directory, so inheriting a read-only cwd such as / makes kernel
# startup fail with EACCES.
COMMON_SH="${WORKBUDDY_COMMON_SH:-/usr/local/libexec/workbuddy-build/common.sh}"
[ -f "$COMMON_SH" ] || { echo "FAIL: shared common.sh not found at $COMMON_SH" >&2; exit 1; }
# shellcheck source=/dev/null
source "$COMMON_SH"

workspace="/workspace"
mkdir -p "$workspace"
if [ ! -d "$workspace" ] || [ ! -w "$workspace" ]; then
  echo "ERROR: jupymcp workspace is not writable: $workspace" >&2
  exit 1
fi

cd "$workspace" || fail "cannot change directory to $workspace"
exec "${VIRTUAL_ENV}/bin/jupymcp" "$@"
