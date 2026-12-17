#!/usr/bin/env bash
set -euo pipefail

image="${1:?Usage: scripts/smoke-test.sh IMAGE [VERSION]}"
version="${2:-$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$image")}"
[[ $version == v* ]] || { printf 'Supply the expected upstream version.\n' >&2; exit 1; }
[[ $(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$image") == linux/amd64 ]]

volume=$(docker volume create)
container=
trap 'if [[ -n $container ]]; then docker rm -f "$container" >/dev/null; fi; docker volume rm "$volume" >/dev/null' EXIT

export VELOX_PASSWORD="smoke-$(openssl rand -hex 24)"
container=$(docker run -d --network none --platform linux/amd64 \
    --mount "type=volume,source=$volume,target=/velociraptor" -e VELOX_PASSWORD "$image")

wait_for_gui() {
    for attempt in {1..45}; do
        if [[ $(docker inspect --format '{{.State.Running}}' "$container") != true ]]; then
            break
        fi
        if docker exec "$container" curl -kfsS --max-time 2 -o /dev/null https://127.0.0.1:8889/; then
            return
        fi
        sleep 2
    done
    docker logs --tail 40 "$container" >&2
    return 1
}

wait_for_gui
version_report=$(docker exec "$container" /opt/velociraptor/linux/velociraptor version)
grep -Fx "version: ${version#v}" <<< "$version_report"
docker exec "$container" bash -ec '
    test "$(id -u)" != 0
    test -s clients/linux/velociraptor_client_repacked
    test -n "$(find clients/linux -name "*.deb" -size +0c -print -quit)"
    test -n "$(find clients/linux -name "*.rpm" -size +0c -print -quit)"
    test -s clients/mac/velociraptor_client_repacked
    test -s clients/windows/velociraptor_client_repacked.exe
    test -s clients/windows/velociraptor_client_repacked.msi
'

before=$(docker exec "$container" sha256sum server.config.yaml)
docker rm -f "$container" >/dev/null
container=$(docker run -d --network none --platform linux/amd64 \
    --mount "type=volume,source=$volume,target=/velociraptor" "$image")
wait_for_gui
[[ $(docker exec "$container" sha256sum server.config.yaml) == "$before" ]]
printf 'Smoke test passed for %s. Startup, client packaging, and persisted server config verified.\n' "$image"
