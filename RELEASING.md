# Release checklist

Docker Hub at [graype28/velociraptor](https://hub.docker.com/r/graype28/velociraptor) is the distribution registry for this project. Use the `graype28` GitHub and Docker Hub accounts for release work. Verify the GitHub account with `gh api user --jq .login` before changing the repo or publishing a release.

1. Read the [upstream release](https://github.com/Velocidex/velociraptor/releases). Update the Dockerfile’s version and all four hashes and filenames in `release-assets.sha256` using the published asset digests. Update the Compose default image and README version and compatibility notes.
2. Build and smoke-test an image for `linux/amd64`. Require a successful build and installer smoke test before publishing a tag.

   ```sh
   version=v0.77.5  # Set this to the version being released.
   image="graype28/velociraptor:$version"
   docker build --platform linux/amd64 -t "$image" .
   ./scripts/smoke-test.sh "$image" "$version"
   ```

3. Push the new versioned tag after checking whether it already exists. Keep published versioned tags stable and use a new package release tag when rebuilding one. Resolve the published digest from Docker Hub, then point `latest` to that exact image.

   ```sh
   docker push "$image"
   docker buildx imagetools inspect "$image"
   ```

   With `digest` set to the resulting `sha256:...` value:

   ```sh
   docker buildx imagetools create --prefer-index=false \
     --tag graype28/velociraptor:latest \
     "graype28/velociraptor@$digest"
   docker buildx imagetools inspect graype28/velociraptor:latest
   ```

4. Publish a GitHub release pointing to the verified public source. Include the upstream version, supported platform, both Docker Hub tags, exact registry digest, setup changes, and compatibility notes. Link to the corresponding upstream source and release notes.
5. Update the Docker Hub short description and overview. Read back both tags and confirm that they match the release digest. Confirm the Docker Hub and GitHub release links open the expected pages.

### Build with pre-downloaded assets

If the build container cannot reach GitHub over trusted HTTPS, download the four files listed in `release-assets.sha256` from the upstream release on a trusted host. Put them in a separate directory with their original filenames, then pass that directory to BuildKit. The image build checks all four hashes before unpacking either downloaded or staged assets.

```sh
docker build --platform linux/amd64 \
  --build-context upstream-assets=/absolute/path/to/assets \
  -t velociraptor:local .
```
