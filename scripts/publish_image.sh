#!/usr/bin/env bash
set -euo pipefail

repository=graype28/velociraptor
base="https://hub.docker.com/v2/namespaces/graype28/repositories/velociraptor/tags"
bundle="${RUNNER_TEMP}/release-bundle"
version="${RELEASE_TAG:?}"
previous_release="${PUBLISHED_TAG:?}"
[[ "$version" =~ ^v[0-9]+(\.[0-9]+){1,2}$ ]]
[[ "${GITHUB_REPOSITORY:?}" == graype28/velociraptor-docker && "${GITHUB_REF:?}" == refs/heads/master ]]

current_release=$(gh api "repos/$GITHUB_REPOSITORY/releases/latest" --jq .tag_name)
if [[ "$current_release" != "$previous_release" && "$current_release" != "$version" ]]; then
    echo "The published release changed during testing. Run the workflow again." >&2
    exit 1
fi

cp "$bundle/files/"{Dockerfile,README.md,docker-compose.yaml,release-assets.sha256} .
git add -- Dockerfile README.md docker-compose.yaml release-assets.sha256
tree=$(git write-tree)
[[ "$tree" == "$(cat "$bundle/tree")" ]] || { echo "The source tree differs from the tested build." >&2; exit 1; }

git fetch --quiet origin master
remote=$(git rev-parse origin/master)
if [[ "$(git rev-parse 'origin/master^{tree}')" == "$tree" ]]; then
    source_commit="$remote"
elif [[ "$remote" == "${GITHUB_SHA:?}" ]]; then
    git -c user.name='github-actions[bot]' \
        -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit -m "Prepare Velociraptor $version"
    source_commit=$(git rev-parse HEAD)
else
    echo "Master changed during testing. Run the workflow on the new master revision." >&2
    exit 1
fi

# A release retry may reuse the exact tested image. Refuse to replace another image.
hub_digest() {
    local status digest result="$RUNNER_TEMP/docker-hub-tag.json"
    status=$(curl --silent --show-error --retry 2 --max-time 25 \
        --output "$result" --write-out '%{http_code}' "$base/$1") || return 1
    case "$status" in
        200)
            digest=$(jq -er '.digest | select(test("^sha256:[a-f0-9]{64}$"))' "$result") || return 1
            printf '%s\n' "$digest"
            ;;
        404) return 44 ;;
        *) printf 'Docker Hub tag read returned HTTP %s for %s.\n' "$status" "$1" >&2; return 1 ;;
    esac
}

await_digest() {
    local result
    for _ in {1..12}; do
        if result=$(hub_digest "$1") && [[ -z "${2:-}" || "$result" == "$2" ]]; then
            printf '%s\n' "$result"
            return
        fi
        sleep 5
    done
    echo "Docker Hub did not confirm the expected digest for $1." >&2
    return 1
}

: "${DOCKERHUB_TOKEN:?Configure DOCKERHUB_TOKEN in the dockerhub-release environment.}"
export DOCKER_CONFIG="$RUNNER_TEMP/velociraptor-docker-config"
mkdir -m 700 -p "$DOCKER_CONFIG"
trap 'docker logout >/dev/null 2>&1 || true' EXIT
printf '%s' "$DOCKERHUB_TOKEN" | docker login --username graype28 --password-stdin

docker load --input "$bundle/image.tar"
tested_image=velociraptor-release:tested
tested_id=$(docker image inspect --format '{{.Id}}' "$tested_image")
if digest=$(hub_digest "$version"); then
    docker pull --platform linux/amd64 "$repository@$digest"
    if [[ "$(docker image inspect --format '{{.Id}}' "$repository@$digest")" != "$tested_id" ]]; then
        echo "Docker Hub $version already contains a different image. Use the original tested workflow artifact to resume." >&2
        exit 1
    fi
else
    [[ "$?" == 44 ]] || exit 1
    docker tag "$tested_image" "$repository:$version"
    docker push "$repository:$version"
    digest=$(await_digest "$version")
fi

if [[ "$source_commit" != "$remote" ]]; then
    git push origin "$source_commit:refs/heads/master"
fi

if latest_digest=$(hub_digest latest); then
    :
else
    [[ "$?" == 44 ]] || exit 1
    latest_digest=
fi
if [[ "$latest_digest" != "$digest" ]]; then
    docker buildx imagetools create --prefer-index=false --tag "$repository:latest" "$repository@$digest"
fi
await_digest latest "$digest" >/dev/null
await_digest "$version" "$digest" >/dev/null

overview="$RUNNER_TEMP/dockerhub-overview.md"
{
    printf 'Source and setup are in the [GitHub repository](https://github.com/graype28/velociraptor-docker).\n\n'
    sed 's#](RELEASING.md)#](https://github.com/graype28/velociraptor-docker/blob/master/RELEASING.md)#g' README.md
} > "$overview"
{
    printf 'digest=%s\n' "$digest"
    printf 'source_commit=%s\n' "$source_commit"
    printf 'overview=%s\n' "$overview"
} >> "$GITHUB_OUTPUT"
printf 'Docker Hub confirms %s and latest at %s.\n' "$version" "$digest"
