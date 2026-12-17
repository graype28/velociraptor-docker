ARG VELOCIRAPTOR_VERSION=v0.77.5
ARG VELOCIRAPTOR_RELEASE=v0.77.5

FROM ubuntu:22.04 AS base
RUN set -eu; \
    test "$(dpkg --print-architecture)" = amd64; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl jq libbrotli1 openssl rsync; \
    dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libbrotli1)" ge 1.0.9-2ubuntu0.1; \
    rm -rf /var/lib/apt/lists/*

FROM base AS release-download
ARG VELOCIRAPTOR_RELEASE
WORKDIR /assets
COPY release-assets.sha256 /tmp/release-assets.sha256
RUN set -eu; \
    while read -r checksum filename; do \
      curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
        --connect-timeout 15 --max-time 120 --output "$filename" \
        "https://github.com/Velocidex/velociraptor/releases/download/${VELOCIRAPTOR_RELEASE}/$filename"; \
    done < /tmp/release-assets.sha256

FROM scratch AS upstream-assets
COPY --from=release-download /assets/ /

FROM base
ARG VELOCIRAPTOR_VERSION
LABEL org.opencontainers.image.source="https://github.com/graype28/velociraptor-docker" \
      org.opencontainers.image.title="Velociraptor Docker" \
      org.opencontainers.image.version="${VELOCIRAPTOR_VERSION}"

COPY --chmod=0755 entrypoint /entrypoint
COPY release-assets.sha256 /tmp/release-assets.sha256
RUN --mount=type=bind,from=upstream-assets,target=/upstream-assets \
    set -eu; \
    cd /upstream-assets; \
    sha256sum --check --strict /tmp/release-assets.sha256; \
    groupadd --system velociraptor; \
    useradd --system --gid velociraptor --home-dir /velociraptor velociraptor; \
    install -d -o velociraptor -g velociraptor /velociraptor; \
    install -d /opt/velociraptor/linux /opt/velociraptor/mac /opt/velociraptor/windows; \
    gzip -dc "velociraptor-${VELOCIRAPTOR_VERSION}-linux-amd64-musl.gz" > /opt/velociraptor/linux/velociraptor; \
    gzip -dc "velociraptor-${VELOCIRAPTOR_VERSION}-darwin-amd64.gz" > /opt/velociraptor/mac/velociraptor_client; \
    gzip -dc "velociraptor-${VELOCIRAPTOR_VERSION}-windows-amd64.exe.gz" > /opt/velociraptor/windows/velociraptor_client.exe; \
    cp "velociraptor-${VELOCIRAPTOR_VERSION}-windows-amd64.msi" /opt/velociraptor/windows/velociraptor_client.msi; \
    chmod 0755 /opt/velociraptor/linux/velociraptor /opt/velociraptor/mac/velociraptor_client; \
    rm -f /tmp/release-assets.sha256

WORKDIR /velociraptor
USER velociraptor
EXPOSE 8000 8001 8889
CMD ["/entrypoint"]
