#!/usr/bin/env bash

# Host-side helper for the GitHub Actions post-build verification of
# workbuddy_cs.
# It mirrors the workbuddy_plain helper: build an image, then start it through
# the real start_session.sh path with fresh named volumes and re-run the cs
# functionality checks inside the fully constructed container.
set -o pipefail
set -o nounset
set -o errexit

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi

image="$1"
inner="$PWD/resources/verify_cs_inner.sh"
checks="$PWD/resources/record_versions.sh"
resources="$PWD/resources"
for script in "$inner" "$checks"; do
  if [ ! -f "$script" ]; then
    echo "::error::verification script not found at $script" >&2
    exit 1
  fi
done

run_id="${GITHUB_RUN_ID:-$$}"
attempt="${GITHUB_RUN_ATTEMPT:-1}"
container="workbuddy_cs_verify_${run_id}_${attempt}"
configVol="workbuddy_cs_verify_config_${run_id}_${attempt}"
workspaceVol="workbuddy_cs_verify_workspace_${run_id}_${attempt}"
sharedDir="$PWD/.workbuddy_verify_shared"

mkdir -p "$sharedDir"
chmod 777 "$sharedDir"

docker volume create "$configVol" >/dev/null
docker volume create "$workspaceVol" >/dev/null

# This cleanup function is invoked through the EXIT trap below.
# shellcheck disable=SC2329
cleanup() {
  docker rm -f "$container" >/dev/null 2>&1 || true
  docker volume rm -f "$configVol" "$workspaceVol" >/dev/null 2>&1 || true
  rm -rf "$sharedDir"
}
trap cleanup EXIT

for vol in "$configVol" "$workspaceVol"; do
  docker run --rm --user root --entrypoint chown \
    -v "$vol":/data "$image" user:user /data >/dev/null
done

set +e
docker run --name "$container" \
  --workdir /tmp \
  -v "$inner:/tmp/verify_cs_inner.src:ro" \
  -v "$checks:/tmp/record_versions.src:ro" \
  -v "$resources:/tmp/verify_resources:ro" \
  -v "$configVol:/home/user/.workbuddy" \
  -v "$workspaceVol:/home/user/WorkBuddy" \
  -v "$sharedDir:/workspace" \
  "$image" \
  /bin/bash -c 'cp -R /tmp/verify_resources /tmp/verify_resources_local && export MCP_VERIFY_RESOURCES=/tmp/verify_resources_local && install -m 0755 /tmp/verify_cs_inner.src /tmp/verify_cs_inner.sh && install -m 0755 /tmp/record_versions.src /tmp/record_versions.sh && install -m 0755 /tmp/verify_resources_local/verify_mcp_servers.sh /tmp/verify_mcp_servers.sh && exec /usr/local/bin/start_session.sh /tmp/verify_cs_inner.sh'
status=$?
set -e

exit "$status"
