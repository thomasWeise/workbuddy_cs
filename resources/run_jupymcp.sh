#!/usr/bin/env bash

# Launch jupymcp from a user-writable directory. jupymcp creates Jupyter
# kernel connection files relative to its current working directory, so
# inheriting a read-only cwd such as / makes kernel startup fail with EACCES.
set -o pipefail
set -o nounset
set -o errexit

workspace="${HOME}/workbuddy-data"
mkdir -p "$workspace"
if [ ! -d "$workspace" ] || [ ! -w "$workspace" ]; then
  echo "ERROR: jupymcp workspace is not writable: $workspace" >&2
  exit 1
fi

cd "$workspace"
exec "${VIRTUAL_ENV}/bin/jupymcp" "$@"
