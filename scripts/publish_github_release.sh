#!/usr/bin/env bash
set -euo pipefail

repository=graype28/velociraptor-docker
registry=https://hub.docker.com/v2/namespaces/graype28/repositories/velociraptor/tags
[[ "${GITHUB_REPOSITORY:?}" == "$repository" && "${GITHUB_REF:?}" == refs/heads/master ]]
[[ "${RELEASE_TAG:?}" =~ ^v[0-9]+(\.[0-9]+){1,2}$ ]]
[[ "${SOURCE_COMMIT:?}" =~ ^[a-f0-9]{40}$ && "${IMAGE_DIGEST:?}" =~ ^sha256:[a-f0-9]{64}$ ]]

for tag in "$RELEASE_TAG" latest; do
    digest=$(curl --fail --silent --show-error --retry 3 --max-time 25 "$registry/$tag" | jq -er '.digest')
    if [[ "$digest" != "$IMAGE_DIGEST" ]]; then
        echo "Docker Hub $tag does not point to the verified image digest." >&2
        exit 1
    fi
done

current_release=$(gh api "repos/$repository/releases/latest" --jq .tag_name)
if [[ "$current_release" != "$RELEASE_TAG" && "$current_release" != "${PUBLISHED_TAG:?}" ]]; then
    echo "The latest GitHub release changed during publication." >&2
    exit 1
fi

tag_ref=$(git ls-remote --refs origin "refs/tags/$RELEASE_TAG")
if [[ -n "$tag_ref" && "$(gh api "repos/$repository/commits/$RELEASE_TAG" --jq .sha)" != "$SOURCE_COMMIT" ]]; then
    echo "The Git tag points to another source commit." >&2
    exit 1
fi

if [[ "$current_release" != "$RELEASE_TAG" ]]; then
    notes="${RUNNER_TEMP:?}/release-notes.md"
    {
        printf 'Velociraptor %s for Linux AMD64.\n\n' "$RELEASE_TAG"
        printf '`docker pull graype28/velociraptor:%s@%s`\n\n' "$RELEASE_TAG" "$IMAGE_DIGEST"
        printf 'GitHub Actions verified four upstream asset hashes, startup, client packages, and configuration persistence.\n\n'
        printf '[Docker Hub](https://hub.docker.com/r/graype28/velociraptor) · [Upstream release](https://github.com/Velocidex/velociraptor/releases/tag/%s)\n' "$RELEASE_TAG"
    } > "$notes"
    gh release create "$RELEASE_TAG" --repo "$repository" --target "$SOURCE_COMMIT" \
        --title "Velociraptor $RELEASE_TAG" --notes-file "$notes" --latest
fi

[[ "$(gh api "repos/$repository/commits/$RELEASE_TAG" --jq .sha)" == "$SOURCE_COMMIT" ]]
gh api "repos/$repository/releases/latest" \
    | jq -e --arg tag "$RELEASE_TAG" --arg digest "$IMAGE_DIGEST" \
        '.tag_name == $tag and (.body | contains($digest))' >/dev/null
