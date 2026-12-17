# Release workflow

[Publish Velociraptor release](https://github.com/graype28/velociraptor-docker/actions/workflows/release.yml) checks the latest stable [upstream release](https://github.com/Velocidex/velociraptor/releases) daily at 12:23 UTC. It skips versions that have already been released here.

1. The build job verifies the upstream SHA-256 checksums, builds for `linux/amd64`, and smoke-tests startup, client packaging, and configuration persistence.
2. The publication job uses the tested image from that run. It pushes the version tag, moves `latest` to the same registry digest, and updates the checked-in version pins and Docker Hub overview.
3. The final step publishes the GitHub release only after Docker Hub returns the expected links and description. The GitHub release records the upstream release, exact Docker Hub digest, and tested source commit.

## Verify or retry

Run the workflow manually on `master` with **verify_only** enabled to build and test the current upstream release without changing Docker Hub, Git tags, or the source branch.

```sh
gh workflow run release.yml --ref master -f verify_only=true
```

If publication fails after the build passed, rerun the failed jobs from that workflow run. It uses the original image artifact, retained for seven days, and can resume a partially published version when the existing tag matches that image. A different image under the same version tag stops publication. The automated workflow advances only stable upstream versions.

## Publishing credential

The `dockerhub-release` GitHub Actions environment is limited to `master`. Its encrypted `DOCKERHUB_TOKEN` secret holds a Docker Hub personal access token with **Read & Write** permission. Set or rotate the token in the environment before it expires. [Docker Hub access tokens](https://docs.docker.com/security/access-tokens/personal-access-tokens/) · [GitHub environment](https://github.com/graype28/velociraptor-docker/settings/environments)

The publishing job uses the GitHub-provided token for GitHub changes. Only the publishing job receives the Docker Hub secret. The public [Docker Hub overview](https://hub.docker.com/r/graype28/velociraptor) is generated from the repository README with an explicit link to the GitHub source.

## Build with pre-downloaded assets

If the build container cannot reach GitHub over trusted HTTPS, download the four files listed in `release-assets.sha256` from the upstream release on a trusted host. Put them in a separate directory with their original filenames, then pass that directory to BuildKit. The image build checks all four hashes before unpacking either downloaded or staged assets.

```sh
docker build --platform linux/amd64 \
  --build-context upstream-assets=/absolute/path/to/assets \
  -t velociraptor:local .
./scripts/smoke-test.sh velociraptor:local
```
