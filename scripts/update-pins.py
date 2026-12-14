#!/usr/bin/env python3
"""Refresh the stable binary and npm releases tracked in packages/pins.json."""

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import hashlib
from http.client import HTTPException
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile
from urllib.parse import quote, urlparse
from urllib.request import Request, urlopen


PINS = Path(__file__).resolve().parents[1] / "packages" / "pins.json"
CHUNK_SIZE = 65536


def ensure_https(url):
    parsed = urlparse(url)
    if parsed.scheme != "https" or not parsed.netloc:
        raise ValueError(f"Expected an HTTPS URL, got {url!r}")
    return url


def open_url(url):
    parsed = urlparse(ensure_https(url))
    headers = {"User-Agent": "dotfiles-update-pins"}
    if parsed.hostname == "api.github.com":
        headers["Accept"] = "application/vnd.github+json"
        token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
        if token:
            headers["Authorization"] = f"Bearer {token}"
    response = urlopen(Request(url, headers=headers), timeout=30)
    try:
        ensure_https(response.geturl())
    except ValueError:
        response.close()
        raise
    return response


def read_json(url):
    with open_url(url) as response:
        return json.load(response)


def npm_release(package, platform="default"):
    release = read_json(f"https://registry.npmjs.org/{quote(package, safe='')}/latest")
    dist = release["dist"]
    return release["version"], {platform: (dist["tarball"], dist.get("integrity"))}


def herdr_release():
    release = read_json("https://releases.herdr.dev/core/latest.json")
    targets = release["targets"]
    return release["version"], {
        "aarch64-darwin": (targets["macos-aarch64"]["url"], f"sha256:{targets['macos-aarch64']['sha256']}"),
        "aarch64-linux": (targets["linux-aarch64"]["url"], f"sha256:{targets['linux-aarch64']['sha256']}"),
        "x86_64-linux": (targets["linux-x86_64"]["url"], f"sha256:{targets['linux-x86_64']['sha256']}"),
    }


def plannotator_release():
    release = read_json("https://api.github.com/repos/plannotator/plannotator-tui/releases/latest")
    if release["draft"] or release["prerelease"]:
        raise ValueError("Plannotator latest release is not stable")
    assets = {
        asset["name"]: (asset["browser_download_url"], asset.get("digest"))
        for asset in release["assets"]
    }
    return release["tag_name"].removeprefix("v"), {
        "aarch64-darwin": assets["plannotator-tui-aarch64-apple-darwin"],
        "aarch64-linux": assets["plannotator-tui-aarch64-unknown-linux-gnu"],
        "x86_64-linux": assets["plannotator-tui-x86_64-unknown-linux-musl"],
    }


RELEASES = {
    "browse": lambda: npm_release("@opencode/browse-linux-arm64", platform="aarch64-linux"),
    "herdr-core": herdr_release,
    "open-computer-use": lambda: npm_release("open-computer-use"),
    "plannotator-tui": plannotator_release,
    "varlock": lambda: npm_release("varlock"),
}


def version_key(version):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError(f"Expected a stable release version, got {version!r}")
    return tuple(map(int, version.split(".")))


def verify_digest(url, expected, sha256, sha512):
    if not expected:
        return
    if expected.startswith("sha256:"):
        actual = f"sha256:{sha256.hexdigest()}"
    elif expected.startswith("sha256-"):
        actual = "sha256-" + base64.b64encode(sha256.digest()).decode("ascii")
    elif expected.startswith("sha512-") and sha512 is not None:
        actual = "sha512-" + base64.b64encode(sha512.digest()).decode("ascii")
    else:
        return
    if actual != expected:
        raise ValueError(f"Digest mismatch for {url}: expected {expected}, got {actual}")


def fetch_source(source):
    url, expected = source
    sha256 = hashlib.sha256()
    sha512 = hashlib.sha512() if expected and expected.startswith("sha512-") else None
    with open_url(url) as response:
        while chunk := response.read(CHUNK_SIZE):
            sha256.update(chunk)
            if sha512 is not None:
                sha512.update(chunk)
        if response.length:
            raise ValueError(f"Incomplete download: {url}")
    verify_digest(url, expected, sha256, sha512)
    return {"url": url, "hash": "sha256-" + base64.b64encode(sha256.digest()).decode("ascii")}


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Check for newer stable releases without downloading or writing pins.json.",
    )
    parser.add_argument(
        "packages",
        nargs="*",
        metavar="PACKAGE",
        help=f"Optional package names to refresh ({', '.join(RELEASES)}).",
    )
    args = parser.parse_args(argv)
    unknown = [name for name in args.packages if name not in RELEASES]
    if unknown:
        parser.error(f"unknown package(s): {', '.join(unknown)} (choose from: {', '.join(RELEASES)})")
    return args


def main(argv=None):
    args = parse_args(argv)
    original = PINS.read_text()
    pins = json.loads(original)
    if set(pins) != set(RELEASES):
        raise ValueError(
            f"packages/pins.json keys {sorted(pins)} do not match tracked packages {sorted(RELEASES)}"
        )

    selected = list(dict.fromkeys(args.packages)) if args.packages else list(RELEASES)
    changes = []
    with ThreadPoolExecutor(max_workers=4) as downloads:
        for name in selected:
            try:
                current = pins[name]
                version, release_sources = RELEASES[name]()
                if release_sources.keys() != current["sources"].keys():
                    raise ValueError("release does not cover the pinned platforms")
                for url, _ in release_sources.values():
                    ensure_https(url)
                if version_key(version) <= version_key(current["version"]):
                    print(f"{name}: keeping {current['version']} (upstream: {version})")
                    continue
                if args.check:
                    changes.append(f"{name}: {current['version']} -> {version} (available)")
                    continue
                sources = dict(zip(release_sources, downloads.map(fetch_source, release_sources.values())))
            except (OSError, HTTPException, ValueError, KeyError, TypeError) as error:
                raise ValueError(f"{name}: {error}") from error
            pins[name] = {"version": version, "sources": sources}
            changes.append(f"{name}: {current['version']} -> {version}")

    if not changes:
        print("No package pins changed.")
        return

    if args.check:
        print("\n".join(changes))
        return

    output = tempfile.NamedTemporaryFile(mode="w", dir=PINS.parent, delete=False)
    temporary = Path(output.name)
    try:
        with output:
            output.write(json.dumps(pins, indent=2, sort_keys=True) + "\n")
        temporary.chmod(stat.S_IMODE(PINS.stat().st_mode))
        if PINS.read_text() != original:
            raise ValueError("packages/pins.json changed during the update; rerun the command")
        temporary.replace(PINS)
    finally:
        temporary.unlink(missing_ok=True)

    print("\n".join(changes))
    print("Review with: git diff -- packages/pins.json")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"Could not update pins: {error}")
