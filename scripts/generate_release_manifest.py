#!/usr/bin/env python3
"""在仓库根目录执行；为正式 Release 生成并上传 release.json。"""

import argparse
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import quote


INSTALLERS = (
    ("android", "arm64-v8a", "arm64-v8a.apk"),
    ("android", "armeabi-v7a", "armeabi-v7a.apk"),
    ("android", "x86_64", "x86_64.apk"),
    ("windows", "x64", "windows-x64-setup.exe"),
)
IOS_INSTALLER_SUFFIX = "-ios-unsigned.ipa"
RELEASE_TIMEZONE = timezone(timedelta(hours=8))


def read_version(pubspec, tag):
    matches = re.findall(
        r"^version:[ \t]*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)[ \t]*(?:#.*)?$",
        Path(pubspec).read_text(encoding="utf-8"),
        re.MULTILINE,
    )
    if len(matches) != 1:
        raise ValueError("Expected one stable version with a build number in pubspec.yaml")
    version, build = matches[0]
    if tag != f"v{version}":
        raise ValueError(f"Release tag {tag!r} does not match pubspec version v{version}")
    # 文件名保留 pubspec 中的原始构建号，清单字段仍为整数。
    return version, build


def ios_installer_name(version, build):
    return f"kira-{version}+{build}{IOS_INSTALLER_SUFFIX}"


def expected_installers(version, build, *, include_ios=True):
    expected = {
        f"kira-v{version}-{build}-{suffix}": (platform, arch)
        for platform, arch, suffix in INSTALLERS
    }
    if include_ios:
        expected[ios_installer_name(version, build)] = ("ios", "arm64")
    return expected


def gh(*args):
    subprocess.run(["gh", *args], check=True)


def fetch_release(repo, tag):
    # 只有明确的 404 才允许创建；网络、认证或权限错误不能当成不存在。
    result = subprocess.run(
        ["gh", "api", "--include", f"repos/{repo}/releases/tags/{tag}"],
        capture_output=True,
        encoding="utf-8",
    )
    status = re.match(r"HTTP/\S+\s+(\d{3})\b", result.stdout)
    if result.returncode != 0:
        if status and status[1] == "404":
            return None
        sys.stderr.write(result.stderr)
        result.check_returncode()
    if not status or status[1] != "200":
        raise ValueError(f"Unexpected GitHub response: {result.stdout}")
    headers_and_body = re.split(r"\r?\n\r?\n", result.stdout, maxsplit=1)
    if len(headers_and_body) != 2:
        raise ValueError("GitHub response has no JSON body")
    return json.loads(headers_and_body[1])


def installer_assets(release, repo, tag, expected, *, optional=()):
    if release.get("tag_name") != tag:
        raise ValueError("Release tag does not match the requested tag")
    if release.get("draft") is not False or release.get("prerelease") is not False:
        raise ValueError("Expected a published stable Release")
    if release.get("html_url") != f"https://github.com/{repo}/releases/tag/{tag}":
        raise ValueError("Unexpected Release page URL")
    assets = release.get("assets")
    if not isinstance(assets, list):
        raise ValueError("Release assets must be a list")
    installers = {}
    seen = set()
    url_prefix = f"https://github.com/{repo}/releases/download/{tag}/"
    for asset in assets:
        if not isinstance(asset, dict) or not isinstance(asset.get("name"), str):
            raise ValueError("Release asset has no valid name")
        name = asset["name"]
        if name in seen:
            raise ValueError(f"Duplicate Release asset: {name}")
        seen.add(name)
        if name == "release.json":
            continue
        if name not in expected and name not in optional:
            raise ValueError(f"Unexpected installer or version: {name}")
        if asset.get("state") != "uploaded":
            raise ValueError(f"Installer is not fully uploaded: {name}")
        if type(asset.get("size")) is not int or asset["size"] <= 0:
            raise ValueError(f"Installer has no valid byte size: {name}")
        # IPA 的文件名含有 +；GitHub 下载链接可使用字面量或百分号编码。
        if asset.get("browser_download_url") not in (
            url_prefix + name, url_prefix + quote(name, safe=""),
        ):
            raise ValueError(f"Unexpected installer download URL: {name}")
        installers[name] = asset
    missing = expected.keys() - installers.keys()
    if missing:
        raise ValueError(f"Missing Release installers: {', '.join(sorted(missing))}")
    return installers


def download_asset(repo, tag, asset, directory):
    gh(
        "release", "download", tag, f"--repo={repo}",
        "--pattern", asset["name"], "--dir", str(directory),
    )
    path = Path(directory) / asset["name"]
    if path.stat().st_size != asset["size"]:
        raise ValueError(f"Downloaded asset size mismatch: {asset['name']}")
    return path


def asset_sha256(repo, tag, asset):
    digest = asset.get("digest")
    if digest is not None:
        if not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
            raise ValueError(f"Invalid GitHub asset digest: {asset['name']}")
        return digest.removeprefix("sha256:")
    # 旧资产可能没有 digest；下载到独立空目录，只读数据，不执行安装包。
    with tempfile.TemporaryDirectory(prefix="kira-release-asset-") as directory:
        path = download_asset(repo, tag, asset, directory)
        checksum = hashlib.sha256()
        with path.open("rb") as file:
            for chunk in iter(lambda: file.read(1024 * 1024), b""):
                checksum.update(chunk)
        return checksum.hexdigest()


def release_installers(release, repo, tag, version, build, *, include_ios):
    expected = expected_installers(version, build, include_ios=include_ios)
    optional = () if include_ios else (ios_installer_name(version, build),)
    return installer_assets(release, repo, tag, expected, optional=optional)


def build_manifest(release, repo, tag, version, build, *, include_ios=True):
    expected = expected_installers(version, build, include_ios=include_ios)
    installers = release_installers(release, repo, tag, version, build, include_ios=include_ios)
    name = release.get("name")
    notes = release.get("body")
    published_at = release.get("published_at")
    if not isinstance(name, str) or not isinstance(notes, str):
        raise ValueError("Release title and notes must be strings")
    if not isinstance(published_at, str):
        raise ValueError("Release has no publication time")
    timestamp = datetime.fromisoformat(published_at.replace("Z", "+00:00"))
    if timestamp.utcoffset() is None:
        raise ValueError("Release publication time has no timezone")
    return {
        "schema_version": 1,
        "version": version,
        "build_number": int(build),
        "tag": tag,
        "name": name,
        "published_at": timestamp.astimezone(RELEASE_TIMEZONE).isoformat(timespec="seconds"),
        "release_url": release["html_url"],
        "release_notes": notes,
        "assets": [
            {
                "name": asset_name,
                "platform": platform,
                "arch": arch,
                "size": installers[asset_name]["size"],
                "download_url": installers[asset_name]["browser_download_url"],
                "sha256": asset_sha256(repo, tag, installers[asset_name]),
            }
            for asset_name, (platform, arch) in expected.items()
        ],
    }


def create_release(repo, tag, pubspec, artifacts, notes, *, include_ios=True):
    version, build = read_version(pubspec, tag)
    expected = expected_installers(version, build, include_ios=include_ios)
    release = fetch_release(repo, tag)
    if release is None:
        checksum_name = f"{ios_installer_name(version, build)}.sha256"
        # Actions 可同时保存 IPA 的校验文件；正式 Release 只上传安装包。
        paths = sorted(path for path in Path(artifacts).iterdir() if path.name != checksum_name)
        names = {path.name for path in paths}
        missing = expected.keys() - names
        unexpected = names - expected.keys()
        if missing or unexpected:
            details = []
            if missing:
                details.append(f"missing: {', '.join(sorted(missing))}")
            if unexpected:
                details.append(f"unexpected: {', '.join(sorted(unexpected))}")
            raise ValueError(f"Build artifacts do not match expected Release installers ({'; '.join(details)})")
        if any(not path.is_file() or path.stat().st_size == 0 for path in paths):
            raise ValueError("Build artifacts must be non-empty files")
        if not Path(notes).read_text(encoding="utf-8").strip():
            raise ValueError("Release notes are empty")
        gh(
            "release", "create", tag, *(str(path) for path in paths),
            f"--repo={repo}", "--verify-tag", f"--title=App {tag}",
            "--notes-file", str(notes),
        )
        release = fetch_release(repo, tag)
        if release is None:
            raise ValueError("Created Release could not be read back")
    else:
        print(f"Reusing published Release {tag}; installers will not be overwritten")
    release_installers(release, repo, tag, version, build, include_ios=include_ios)


def attach_ios(repo, tag, pubspec, ipa):
    version, build = read_version(pubspec, tag)
    ipa = Path(ipa)
    name = ios_installer_name(version, build)
    if ipa.name != name or not ipa.is_file() or ipa.stat().st_size == 0:
        raise ValueError(f"Expected a non-empty IPA named {name}")
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError(f"Release {tag} does not exist")
    installers = release_installers(release, repo, tag, version, build, include_ios=False)
    if name in installers:
        print(f"Reusing published IPA {name}; it will not be overwritten")
        return
    gh("release", "upload", tag, str(ipa), f"--repo={repo}")
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError("Updated Release could not be read back")
    release_installers(release, repo, tag, version, build, include_ios=True)


def publish_manifest(repo, tag, pubspec, output, *, phase=None):
    version, build = read_version(pubspec, tag)
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError(f"Release {tag} does not exist")
    if phase == "base":
        installers = release_installers(release, repo, tag, version, build, include_ios=False)
        include_ios = ios_installer_name(version, build) in installers
    else:
        include_ios = True
    manifest = build_manifest(release, repo, tag, version, build, include_ios=include_ios)
    output = Path(output)
    if output.name != "release.json":
        raise ValueError("Manifest output must be named release.json")
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("x", encoding="utf-8", newline="\n") as file:
        json.dump(manifest, file, ensure_ascii=False, indent=2)
        file.write("\n")
    existing = next((asset for asset in release["assets"] if asset["name"] == "release.json"), None)
    if existing is not None:
        if existing.get("state") != "uploaded" or type(existing.get("size")) is not int or existing["size"] <= 0:
            raise ValueError("Existing release.json is not fully uploaded")
        with tempfile.TemporaryDirectory(prefix="kira-release-json-") as directory:
            path = download_asset(repo, tag, existing, directory)
            existing_manifest = json.loads(path.read_text(encoding="utf-8"))
        current = json.dumps(existing_manifest, sort_keys=True)
        if current == json.dumps(manifest, sort_keys=True):
            print(f"release.json for {tag} is already correct; skipping upload")
            return
        base_manifest = {**manifest, "assets": [asset for asset in manifest["assets"] if asset["platform"] != "ios"]}
        if phase is None or not include_ios or current != json.dumps(base_manifest, sort_keys=True):
            raise ValueError("Existing release.json differs; refusing to overwrite it")
        if phase == "base":
            print(f"Base release.json for {tag} is already present; the iOS job will update it")
            return
        # Replace only the verified base manifest, never a published installer.
        gh("release", "upload", tag, str(output), f"--repo={repo}", "--clobber")
    else:
        gh("release", "upload", tag, str(output), f"--repo={repo}")
    print(f"Uploaded release.json for {tag}")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("create", "upload", "attach-ios"):
        subparser = commands.add_parser(command)
        subparser.add_argument("--repo", required=True)
        subparser.add_argument("--tag", required=True)
        subparser.add_argument("--pubspec", default="pubspec.yaml")
        if command in ("create", "upload"):
            subparser.add_argument("--phase", choices=("base", "complete"))
        if command == "create":
            subparser.add_argument("--artifacts", required=True)
            subparser.add_argument("--notes", required=True)
        elif command == "upload":
            subparser.add_argument("--output", default="build/release/release.json")
        else:
            subparser.add_argument("--ipa", required=True)
    args = parser.parse_args()
    if args.command == "create":
        create_release(args.repo, args.tag, args.pubspec, args.artifacts, args.notes, include_ios=args.phase != "base")
    elif args.command == "upload":
        publish_manifest(args.repo, args.tag, args.pubspec, args.output, phase=args.phase)
    else:
        attach_ios(args.repo, args.tag, args.pubspec, args.ipa)


if __name__ == "__main__":
    main()
