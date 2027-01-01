"""Publish both tested VR companions after the corresponding desktop release succeeds."""

from hashlib import sha256
import json
import os
from pathlib import Path
from zipfile import ZipFile

from tools.release import manifest, publish as github, tag_identity
from tools.release.manifest import require
from tools.vr import desktop_kit as kit

REPOSITORY = "bultodepapas/OpenRCsimulator"


def assets(release):
    result = {}
    for row in release["assets"]:
        name = row["name"]
        require(row["state"] == "uploaded" and name not in result, "Incomplete or duplicate upload")
        result[name] = row.get("digest")
    return result


def inventory(directory, version, commit, expected_sums, desktop):
    require(desktop and desktop["draft"] is False and desktop["tag_name"] == version
            and desktop["prerelease"] is ("-" in version), "Desktop release is missing or differs")
    originals = assets(desktop)
    sums = kit.checksums(directory, version).encode("ascii")
    require(sha256(sums).hexdigest() == expected_sums and (directory / kit.CHECKSUMS).read_bytes() == sums,
            "VR deliverables changed after qualification")
    expected = {kit.CHECKSUMS: "sha256:" + expected_sums}
    for platform, line in zip(kit.LIBRARIES, sums.decode("ascii").splitlines(), strict=True):
        digest, name = line.split("  ")
        with ZipFile(directory / name) as package:
            record = json.loads(package.read("VR-BUILD.json"), object_pairs_hook=manifest.unique_object)
        base = f"openrc-simulator-{version}-{platform}-x86_64.zip"
        require(record["format"] == "openrc-vr-companion v1" and record["platform"] == platform
                and record["version"] == version and record["commit"] == commit and record["desktop"] == base
                and originals.get(base) == "sha256:" + record["desktop_sha256"],
                f"{name} does not wrap the published desktop ZIP")
        expected[name] = "sha256:" + digest
    return expected


def publish(root, directory, version, commit, tag_object, expected_sums):
    require(manifest.TAG.fullmatch(version) and tag_identity.OID.fullmatch(commit)
            and tag_identity.OID.fullmatch(tag_object), "Invalid desktop tag identity")
    require(manifest.git(root, "rev-parse", "HEAD").decode().strip() == commit, "Different publication checkout")
    github.check_tag(root, version, commit, REPOSITORY, tag_object)
    expected = inventory(directory, version, commit, expected_sums, github.list_matching(root, REPOSITORY, version))
    tag = "xr-" + version
    title = f"OpenRC Simulator VR {version} (experimental)"
    body = (f"**Highly experimental. Headset behavior is unverified.**\n\n"
            f"Includes the game from [OpenRC {version}](https://github.com/{REPOSITORY}/releases/tag/{version}) "
            f"(`{commit}`). Download one ZIP and extract everything into a new writable folder.\n\n"
            "- Windows x64 — open `Start OpenRC VR.cmd`. Choose 2 to try the included simulator.\n"
            "- Linux x86-64 — run `sh start-vr.sh` in a terminal.\n\n"
            "For a PC headset, start your OpenXR runtime and choose 1. Vulkan is required. "
            "Start seated and stop if uncomfortable. See `Quick Start.txt` for controls and feedback.")
    release = github.list_matching(root, REPOSITORY, tag)
    if release is None:
        require(not remote_tag(root, tag), "Existing XR tag without a release")
        github.run(["gh", "release", "create", tag, "--repo", REPOSITORY, "--target", commit,
                    "--draft", "--prerelease", "--latest=false", "--title", title, "--notes", body,
                    *[str(directory / name) for name in expected]], root=root)
        release = github.list_matching(root, REPOSITORY, tag)

    def check(row):
        require(row and row["tag_name"] == tag and row["name"] == title and row["body"] == body
                and row["prerelease"] is True and assets(row) == expected and type(row["id"]) is int,
                "VR release differs or upload is incomplete. Review it without overwriting assets.")

    check(release)
    if release["draft"] is True:
        require(release["target_commitish"] == commit and remote_tag(root, tag) in ("", commit),
                "Draft targets a different commit")
        github.check_tag(root, version, commit, REPOSITORY, tag_object)
        github.run(["gh", "api", "--method", "PATCH", f"repos/{REPOSITORY}/releases/{release['id']}",
                    "-F", "draft=false", "-F", "prerelease=true", "-f", "make_latest=false"], root=root)
    final = github.list_matching(root, REPOSITORY, tag)
    check(final)
    require(final["draft"] is False and final["id"] == release["id"] and remote_tag(root, tag) == commit,
            "Unexpected published VR tag or release")
    print(f"Verified {tag} against both published desktop ZIPs and the tested VR checksums")


def remote_tag(root, tag):
    line = github.run(["git", "ls-remote", "--refs", "origin", f"refs/tags/{tag}"], root=root)
    return line.decode("ascii").partition("\t")[0]


if __name__ == "__main__":
    env = os.environ
    require(env["GITHUB_EVENT_NAME"] == "push" and env["GITHUB_REPOSITORY"] == REPOSITORY
            and env["GITHUB_REF"] == "refs/tags/" + env["GITHUB_REF_NAME"], "Expected an official tag push")
    publish(Path.cwd(), Path("vr-output"), env["GITHUB_REF_NAME"], env["GITHUB_SHA"],
            env["TAG_OBJECT"], env["VR_SUMS"])
