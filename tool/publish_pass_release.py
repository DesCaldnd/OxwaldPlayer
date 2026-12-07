"""Register the reviewed GitHub Android release with OxwaldPass."""

import argparse
import base64
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

REPOSITORY = "DesCaldnd/OxwaldPlayer"
PASS_RELEASE = "https://oxwald.ru/pass/releases/oxwald.player"
APK = "OxwaldPlayer-android.apk"
ED25519_PUBLIC_KEY_DER_PREFIX = bytes.fromhex("302a300506032b6570032100")
STABLE_TAG = r"v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, new_url):
        return None


def request_json(url, token, *, label, body=None):
    data = None if body is None else json.dumps(body).encode("utf-8")
    headers = {"Authorization": f"Bearer {token}", "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    try:
        with build_opener(NoRedirect()).open(Request(url, data, headers), timeout=30) as reply:
            result = reply.read()
            return json.loads(result) if result else None
    except HTTPError as error:
        raise RuntimeError(f"{label} returned HTTP {error.code}") from None
    except URLError:
        raise RuntimeError(f"{label} could not be reached") from None


def oidc_token():
    url = urlsplit(os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"])
    if url.scheme != "https" or not (url.hostname or "").endswith(".actions.githubusercontent.com"):
        raise ValueError("Invalid GitHub Actions token request URL")
    audience = urlencode([*parse_qsl(url.query, keep_blank_values=True), ("audience", PASS_RELEASE)])
    result = request_json(
        urlunsplit(url._replace(query=audience)),
        os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"],
        label="GitHub Actions OIDC",
    )
    return result["value"]


def source_sha():
    sha = os.environ["GITHUB_SHA"]
    if (
        os.environ["GITHUB_REPOSITORY"] != REPOSITORY
        or os.environ["GITHUB_REF"] != "refs/heads/main"
        or not re.fullmatch(r"[a-f0-9]{40}", sha)
        or subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() != sha
    ):
        raise ValueError("OxwaldPlayer release requires the reviewed main commit")
    return sha


def apk_digest(apk):
    with apk.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify_asset(tag, sha, digest):
    def gh(url):
        return json.loads(subprocess.check_output(["gh", "api", url], text=True))

    commit = gh(f"repos/{REPOSITORY}/commits/{tag}")
    release = gh(f"repos/{REPOSITORY}/releases/tags/{tag}")
    assets = [asset for asset in release["assets"] if asset["name"] == APK]
    download_url = f"https://github.com/{REPOSITORY}/releases/download/{tag}/{APK}"
    if (
        commit["sha"] != sha
        or release["draft"]
        or release["prerelease"]
        or len(assets) != 1
        or assets[0]["digest"] != f"sha256:{digest}"
        or assets[0]["browser_download_url"] != download_url
    ):
        raise ValueError("GitHub release does not match the reviewed Android artifact")
    return download_url


def check_signing_key(private_pem, expected_public_key):
    expected = base64.b64decode(expected_public_key, validate=True)
    if len(expected) != 32 or base64.b64encode(expected).decode("ascii") != expected_public_key:
        raise ValueError("Invalid embedded Ed25519 public key")
    try:
        actual = subprocess.check_output(
            ["openssl", "pkey", "-pubout", "-outform", "DER", "-passin", "pass:"],
            input=private_pem.encode("ascii"),
            stderr=subprocess.DEVNULL,
        )
    except (UnicodeError, subprocess.CalledProcessError):
        raise ValueError("Invalid Ed25519 release signing PEM") from None
    if not hmac.compare_digest(actual, ED25519_PUBLIC_KEY_DER_PREFIX + expected):
        raise ValueError("Release signing PEM does not match the embedded Ed25519 public key")


def sign_digest(digest, key):
    raw = bytes.fromhex(digest)
    if len(raw) != 32 or not key:
        raise ValueError("An APK SHA-256 digest and an Ed25519 release key are required")
    with tempfile.TemporaryDirectory(prefix="oxwaldplayer-release-key-") as directory:
        pem = Path(directory) / "key.pem"
        raw_digest = Path(directory) / "digest.bin"
        with pem.open("x", encoding="ascii") as stream:
            pem.chmod(0o600)
            stream.write(key)
        raw_digest.write_bytes(raw)
        signature = subprocess.check_output(
            ["openssl", "pkeyutl", "-sign", "-rawin", "-inkey", str(pem), "-in", str(raw_digest)],
        )
    if len(signature) != 64:
        raise ValueError("Expected a 64-byte Ed25519 signature")
    return base64.b64encode(signature).decode("ascii")


def publish(sha, apk, private_pem):
    tag = os.environ["RELEASE_TAG"]
    build = int(os.environ["BUILD_NUMBER"])
    if not re.fullmatch(STABLE_TAG, tag) or not 1 <= build <= 2_100_000_000 or apk.name != APK:
        raise ValueError("Invalid stable version, Android build number or artifact name")
    digest = apk_digest(apk)
    download_url = verify_asset(tag, sha, digest)
    signature = sign_digest(digest, private_pem)
    request_json(
        PASS_RELEASE,
        oidc_token(),
        label="OxwaldPass Android publication",
        body={
            "sourceSha": sha,
            "version": tag[1:],
            "buildNumber": build,
            "platform": "ANDROID",
            "downloadUrl": download_url,
            "sha256": digest,
            "signatureEd25519": signature,
            "changelog": f"OxwaldPlayer {tag}",
        },
    )
    print(f"OxwaldPass accepted Android {tag}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("verify")
    commands.add_parser("verify-key")
    commands.add_parser("publish").add_argument("apk", type=Path)
    args = parser.parse_args()
    try:
        if args.command in ("verify-key", "publish"):
            private_pem = os.environ.pop("PLAYER_RELEASE_ED25519_PEM")
            check_signing_key(private_pem, os.environ["OXWALD_PLAYER_RELEASE_ED25519"])
            if args.command == "verify-key":
                print("Release signing key matches the embedded Ed25519 public key")
                return 0
        sha = source_sha()
        if args.command == "verify":
            request_json(
                f"{PASS_RELEASE}/verify",
                oidc_token(),
                label="OxwaldPass OIDC verification",
                body={"sourceSha": sha},
            )
            print("OxwaldPass verified the release workflow")
        else:
            publish(sha, args.apk, private_pem)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"Release registration failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
