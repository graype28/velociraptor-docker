#!/usr/bin/env python3
"""Prepare the source for an upstream stable Velociraptor release."""

import argparse
import json
import re
from pathlib import Path

REPO = "https://github.com/graype28/velociraptor-docker"
UPSTREAM = "https://github.com/Velocidex/velociraptor"
COMPONENT = r"(?:0|[1-9][0-9]{0,3})"
TAG = re.compile(rf"v{COMPONENT}\.{COMPONENT}(?:\.{COMPONENT})?")
ASSETS = ("linux-amd64-musl.gz", "darwin-amd64.gz", "windows-amd64.exe.gz", "windows-amd64.msi")


def semver(tag):
    if not isinstance(tag, str) or not TAG.fullmatch(tag):
        raise ValueError(f"unsupported version tag: {tag!r}")
    parts = tuple(map(int, tag[1:].split(".")))
    return parts + (0,) * (3 - len(parts))


def replacement(body, pattern, value):
    result, count = re.subn(pattern, lambda _: value, body)
    if count != 1:
        raise ValueError(f"expected exactly one source entry for {pattern}")
    return result


def prepare(root, upstream, published, verify_only=False):
    if upstream["draft"] or upstream["prerelease"]:
        return None
    tag = upstream["tag_name"]
    target, current = semver(tag), semver(published)
    if target < current or (target == current and not verify_only):
        return None

    checksums = {}
    for asset in upstream["assets"]:
        name = asset["name"]
        if name in checksums:
            raise ValueError(f"duplicate upstream asset: {name}")
        checksums[name] = asset.get("digest")

    # A major/minor release tag may use .0 in the published binary filenames.
    candidates = [tag] if tag.count(".") == 2 else [tag, f"{tag}.0"]
    for binary_version in candidates:
        names = [f"velociraptor-{binary_version}-{suffix}" for suffix in ASSETS]
        if all(name in checksums for name in names):
            break
    else:
        raise ValueError(f"{tag} does not supply the four required AMD64 assets")

    manifest = []
    for name in names:
        digest = checksums[name]
        if not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
            raise ValueError(f"{name} has no verified SHA-256 digest in the upstream release")
        manifest.append(f"{digest.removeprefix('sha256:')}  {name}\n")

    dockerfile = (root / "Dockerfile").read_text()
    for arg, value in (("VELOCIRAPTOR_VERSION", binary_version), ("VELOCIRAPTOR_RELEASE", tag)):
        dockerfile = replacement(dockerfile, rf"(?m)^ARG {arg}={TAG.pattern}$", f"ARG {arg}={value}")

    compose = replacement(
        (root / "docker-compose.yaml").read_text(),
        rf"graype28/velociraptor:{TAG.pattern}(?=\}})",
        f"graype28/velociraptor:{tag}",
    )
    readme = (root / "README.md").read_text()
    for pattern, value in (
        (rf"\*\*Current release: {TAG.pattern} · Linux AMD64\.\*\*", f"**Current release: {tag} · Linux AMD64.**"),
        (rf"{re.escape(REPO)}/releases/tag/{TAG.pattern}", f"{REPO}/releases/tag/{tag}"),
        (rf"Velocidex’s {TAG.pattern} source release", f"Velocidex’s {tag} source release"),
        (rf"{re.escape(UPSTREAM)}/tree/{TAG.pattern}", f"{UPSTREAM}/tree/{tag}"),
        (rf"{re.escape(UPSTREAM)}/blob/{TAG.pattern}/LICENSE", f"{UPSTREAM}/blob/{tag}/LICENSE"),
    ):
        readme = replacement(readme, pattern, value)

    for name, content in {
        "Dockerfile": dockerfile,
        "docker-compose.yaml": compose,
        "README.md": readme,
        "release-assets.sha256": "".join(manifest),
    }.items():
        (root / name).write_text(content)
    return {"tag": tag, "binary_version": binary_version, "publish": str(not verify_only).lower()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream_release", type=Path)
    parser.add_argument("published_tag")
    parser.add_argument("output", type=Path)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    with args.upstream_release.open() as file:
        result = prepare(Path.cwd(), json.load(file), args.published_tag, args.verify_only)
    if result is None:
        print(f"No newer stable upstream release than {args.published_tag}.")
        return
    with args.output.open("a") as file:
        for key, value in result.items():
            file.write(f"{key}={value}\n")
    print(f"Prepared {result['tag']} with four SHA-256-pinned upstream assets.")


if __name__ == "__main__":
    main()
