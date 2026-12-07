"""Plan an Android release of the version declared in app/pubspec.yaml."""

import argparse
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from tool.publish_pass_release import REPOSITORY, STABLE_TAG, source_sha


REPOSITORY_ID = 1437825825
FIRST_VERSION = (0, 3, 1)
FIRST_BUILD = 4112
BUILD_LIMIT = 2_100_000_000
VERSION = re.compile(r"^version:[ \t]+(" + STABLE_TAG[1:] + r")\+([1-9][0-9]*)[ \t]*(?:#.*)?$", re.M)
REVISION = re.compile(r"[a-f0-9]{40}")


def configuration(pubspec):
    matches = VERSION.findall(pubspec)
    if len(matches) != 1 or len(re.findall(r"^version:", pubspec, re.M)) != 1:
        raise ValueError("app/pubspec.yaml must declare one stable version and Android build number")
    version, build = matches[0]
    number = int(build)
    if number > BUILD_LIMIT:
        raise ValueError("Android build number exceeds the Android limit")
    return version_tuple(version), number


def version_tuple(version):
    return tuple(int(part) for part in version.split("."))


def is_reviewed_merge(pulls, sha):
    return any(
        pull["merged_at"] and pull["merge_commit_sha"] == sha
        and pull["base"]["ref"] == "main" and pull["base"]["repo"]["id"] == REPOSITORY_ID
        for pull in pulls
    )


def plan(version, build, operation, sha, remote_main, previous=None, published=None, latest=None):
    if previous is not None and (version, build) == previous:
        return "skip"
    if operation == "release" and (version < FIRST_VERSION or build < FIRST_BUILD):
        raise ValueError("The first stable update must be at least v0.3.1 and Android build 4112")
    if published is not None:
        published_sha, is_prerelease = published
        if published_sha != sha or is_prerelease != (operation == "prerelease"):
            raise ValueError("This version is already published for another source or release type")
        return "existing"
    if remote_main != sha:
        return "skip"
    for baseline in (previous, latest):
        if baseline is not None and (version <= baseline[0] or build <= baseline[1]):
            raise ValueError("A new release must increase both the version and the Android build number")
    return "package"


def gh(endpoint, *, paginate=False):
    options = ["--paginate", "--slurp"] if paginate else []
    return json.loads(subprocess.check_output(["gh", "api", *options, f"repos/{REPOSITORY}/{endpoint}"]))


def version_at(ref):
    record = gh(f"contents/app/pubspec.yaml?ref={ref}")
    return configuration(base64.b64decode(record["content"]).decode("utf-8"))


def release_plan(sha, *, operation, event, expected_revision):
    if expected_revision and expected_revision != sha:
        raise ValueError("Manual release revision must match this workflow run")
    if operation == "probe":
        return {"mode": "probe", "operation": operation}

    previous = None
    if event == "push":
        event_payload = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
        if event_payload.get("after") != sha or not is_reviewed_merge(gh(f"commits/{sha}/pulls"), sha):
            raise ValueError("Automatic release requires the exact commit of a merged PR to main")
        before = event_payload.get("before", "")
        if not REVISION.fullmatch(before) or before == "0" * 40:
            raise ValueError("The previous reviewed main revision is missing")
        previous = version_at(before)
    elif event != "workflow_dispatch":
        raise ValueError("Unsupported Android release event")

    version, build = configuration(Path("app/pubspec.yaml").read_text(encoding="utf-8"))
    tag = "v" + ".".join(map(str, version))
    if previous == (version, build):
        return {"mode": "skip", "operation": operation, "tag": tag, "build": build}

    releases = [item for page in gh("releases?per_page=100", paginate=True) for item in page]
    stable_tags = [
        item["tag_name"] for item in releases
        if not item["draft"] and not item["prerelease"] and re.fullmatch(STABLE_TAG, item["tag_name"])
    ]
    existing = next((item for item in releases if item["tag_name"] == tag), None)
    published = None
    if existing is not None:
        revision = gh(f"commits/tags/{tag}")["sha"]
        if revision != sha or existing["prerelease"] != (operation == "prerelease"):
            raise ValueError("This version is already reserved for another source or release type")
        if not existing["draft"]:
            published = (revision, existing["prerelease"])

    latest = None
    if stable_tags and published is None:
        latest_tag = max(stable_tags, key=lambda stable_tag: version_tuple(stable_tag[1:]))
        latest = version_at(latest_tag)
        if latest[0] != version_tuple(latest_tag[1:]):
            raise ValueError("Published release tag disagrees with its declared app version")
    mode = plan(version, build, operation, sha, gh("commits/main")["sha"], previous, published, latest)
    return {"mode": mode, "operation": operation, "tag": tag, "build": build}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--operation", choices=("release", "prerelease", "probe"), default="release")
    parser.add_argument("--expected-revision", default="")
    args = parser.parse_args()
    try:
        result = release_plan(source_sha(), operation=args.operation, event=os.environ["GITHUB_EVENT_NAME"],
                              expected_revision=args.expected_revision)
        with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as output:
            for key, value in result.items():
                output.write(f"{key}={value}\n")
        print(f"Android release plan: {result['mode']}")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"Cannot plan Android release: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
