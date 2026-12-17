# Velociraptor Docker

Run a community-maintained [Velociraptor](https://github.com/Velocidex/velociraptor) DFIR server with Docker. This image bundles Linux, macOS, and Windows AMD64 client binaries and generates installers for your server on startup.

**Current release: v0.77.5 · Linux AMD64.** Pull the image from [Docker Hub](https://hub.docker.com/r/graype28/velociraptor) and see the [release notes](https://github.com/graype28/velociraptor-docker/releases/tag/v0.77.5) for the exact digest. The `latest` tag points to the current release. Use the versioned tag or digest for deployments you need to reproduce.

## Quick start

Install [Docker with the Compose plugin](https://docs.docker.com/compose/install/), then run:

```sh
git clone https://github.com/graype28/velociraptor-docker.git
cd velociraptor-docker
umask 077
cp .env.example .env
```

Set a strong `VELOX_PASSWORD` in `.env`. Keep that file private. The default username is `admin`. If you plan to enroll remote endpoints, configure their reachable hostname and HTTPS URL before first startup.

```sh
docker compose up -d --pull missing
docker compose logs --tail 50 velociraptor
```

Once startup has finished, sign in at [https://localhost:8889](https://localhost:8889) with the credentials from `.env`. A fresh setup generates its own certificates. Establish trust for the generated certificate in a lab or use a trusted TLS setup before exposing the service. [Velociraptor server deployment guide](https://docs.velociraptor.app/docs/deployment/server/)

## Configuration and clients

The Compose example binds the GUI (`8889`) and agent frontend (`8000`) to loopback. For remote endpoints, set `VELOX_FRONTEND_HOSTNAME` and `VELOX_SERVER_URL` to the reachable server name and HTTPS URL. Publish the agent port on the intended interface and configure TLS and firewall rules for that interface. The gRPC API (`8001`) stays inside the Docker network in this example. [Velociraptor client deployment guide](https://docs.velociraptor.app/docs/deployment/clients/)

Compose stores the server configuration, keys, datastore, and client packages in the `velociraptor-data` volume at `/velociraptor`. The `VELOX_*` settings bootstrap a new server. Edit the persisted server configuration for later configuration changes.

Copy repacked clients and packages to your host:

```sh
docker cp "$(docker compose ps -q velociraptor):/velociraptor/clients" ./clients
```

The `clients/linux` directory includes DEB and RPM packages. Treat repacked clients as deployment-specific files because they include your server’s connection settings. Use the appropriate installer on a pilot endpoint before expanding a rollout.

## Upgrade or roll back

1. Stop the container and back up the persistent volume, including `server.config.yaml`. Record the current image digest for recovery. For deployments that already use a bind mount, retain the existing mount and ensure its directory is writable by the image’s non-root user.
2. Read the target release notes, set `VELOCIRAPTOR_IMAGE` in `.env` to the desired versioned tag or digest, then run `docker compose pull && docker compose up -d` using the same persistent data. Check startup logs, GUI sign-in, and an existing test client.
3. If you need to roll back, pin the prior image digest and follow the upstream recovery guidance. Use your pre-upgrade backup when the previous version requires it. Upgrade installed endpoint clients separately after validating the server.

For `v0.77.5`, verify existing gRPC integrations against the updated certificate checks and review permissions for integrations that modify the filestore. [Upstream release notes](https://github.com/Velocidex/velociraptor/releases/tag/v0.77.5) · [Upstream upgrade guide](https://docs.velociraptor.app/docs/deployment/server/upgrades/)

## Build and maintain

```sh
docker build --platform linux/amd64 -t velociraptor:local .
./scripts/smoke-test.sh velociraptor:local
```

The build verifies the four upstream release assets against checked-in SHA-256 hashes. GitHub Actions checks for new stable versions hourly and tests each candidate before updating Docker Hub and publishing a GitHub release. See the [release workflow guide](RELEASING.md) for verification and token rotation.

Based on [Wes Lambert’s Docker packaging](https://github.com/weslambert/velociraptor-docker). The bundled Velociraptor binaries are from [Velocidex’s v0.77.5 source release](https://github.com/Velocidex/velociraptor/tree/v0.77.5) under the [GNU Affero General Public License v3](https://github.com/Velocidex/velociraptor/blob/v0.77.5/LICENSE). [Velocidex Docker documentation](https://docs.velociraptor.app/docs/deployment/server/docker/)
