# Release workflow

[Publish Velociraptor release](https://github.com/graype28/velociraptor-docker/actions/workflows/release.yml) checks the latest stable [upstream release](https://github.com/Velocidex/velociraptor/releases) daily at 12:23 UTC. It skips versions that have already been released here.

1. The build job verifies the upstream SHA-256 checksums, builds for `linux/amd64`, and smoke-tests startup, client packaging, and configuration persistence.
2. The publication job pushes the tested image under the version tag, moves `latest` to the same registry digest, and updates the checked-in version pins.
3. After Docker Hub confirms both tags, the job publishes the GitHub release with the exact image digest and tested source commit. The optional Docker Hub overview sync runs afterward.

## Verify or retry

Run the workflow manually on `master` with **verify_only** enabled to build and test the current upstream release without changing Docker Hub, Git tags, or the source branch.

```sh
gh workflow run release.yml --ref master -f verify_only=true
```

If publication fails after the build passed, rerun the failed jobs from that workflow run. It uses the original image artifact, retained for seven days, and can resume a partially published version when the existing tag matches that image. A different image under the same version tag stops publication. The automated workflow advances only stable upstream versions.

If both Docker Hub tags were published but the original artifact is unavailable, run `bash scripts/publish_github_release.sh` from the authenticated checkout. Set `RELEASE_TAG`, `SOURCE_COMMIT`, and `IMAGE_DIGEST` from the original run, and set `PUBLISHED_TAG` to the previously published GitHub release. The helper also expects `GITHUB_REPOSITORY=graype28/velociraptor-docker`, `GITHUB_REF=refs/heads/master`, and a writable `RUNNER_TEMP` directory. It checks both Docker Hub tags before publishing the GitHub release.

## Publishing credential

The `dockerhub-release` GitHub Actions environment is limited to `master`. Its encrypted `DOCKERHUB_TOKEN` secret holds a Docker Hub personal access token with **Read & Write** permission. Set or rotate the token in the environment before it expires. [Docker Hub access tokens](https://docs.docker.com/security/access-tokens/personal-access-tokens/) · [GitHub environment](https://github.com/graype28/velociraptor-docker/settings/environments)

The publishing job uses the GitHub-provided token for GitHub changes. To enable automatic description and overview updates, set a separate `DOCKERHUB_METADATA_TOKEN` in the same environment with Docker Hub's **Repo Read, Write, Delete** permission. Docker Hub requires repository-management access for those edits. If the optional sync is skipped or fails, the published image and GitHub release are still available. The [Docker Hub overview](https://hub.docker.com/r/graype28/velociraptor) links to the GitHub source and release documentation.

## Build with pre-downloaded assets

If the build container cannot reach GitHub over trusted HTTPS, download the four files listed in `release-assets.sha256` from the upstream release on a trusted host. Put them in a separate directory with their original filenames, then pass that directory to BuildKit. The image build checks all four hashes before unpacking either downloaded or staged assets.

```sh
docker build --platform linux/amd64 \
  --build-context upstream-assets=/absolute/path/to/assets \
  -t velociraptor:local .
./scripts/smoke-test.sh velociraptor:local
```
