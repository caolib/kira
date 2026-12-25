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
LINUX_INSTALLER_SUFFIX = "-linux-x64.tar.gz"
MACOS_INSTALLER_SUFFIX = "-macos-universal.dmg"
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


def linux_installer_name(version, build):
    return f"kira-{version}+{build}{LINUX_INSTALLER_SUFFIX}"


def macos_installer_name(version, build):
    return f"kira-{version}+{build}{MACOS_INSTALLER_SUFFIX}"


def expected_installers(version, build, *, include_ios=True, include_linux=False, include_macos=False):
    expected = {
        f"kira-v{version}-{build}-{suffix}": (platform, arch)
        for platform, arch, suffix in INSTALLERS
    }
    if include_ios:
        expected[ios_installer_name(version, build)] = ("ios", "arm64")
    if include_linux:
        expected[linux_installer_name(version, build)] = ("linux", "x64")
    if include_macos:
        expected[macos_installer_name(version, build)] = ("macos", "universal")
    return expected


def platform_installers(version, build, platform):
    all_expected = expected_installers(
        version, build, include_ios=True, include_linux=True, include_macos=True,
    )
    matched = {
        name: meta for name, meta in all_expected.items()
        if meta[0] == platform
    }
    if not matched:
        raise ValueError(f"Unsupported release platform: {platform}")
    return matched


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
        # IPA/Linux 的文件名含有 +；GitHub 下载链接可使用字面量或百分号编码。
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


def release_installers(release, repo, tag, version, build, *, include_ios, include_linux=False, include_macos=False):
    expected = expected_installers(
        version, build, include_ios=include_ios, include_linux=include_linux, include_macos=include_macos,
    )
    optional = (
        ios_installer_name(version, build),
        linux_installer_name(version, build),
        macos_installer_name(version, build),
    )
    return installer_assets(release, repo, tag, expected, optional=optional)


def build_manifest(release, repo, tag, version, build, *, include_ios=True, include_linux=False, include_macos=False):
    # 阶段只规定必需平台；所有已发布的可选平台都必须保留。
    expected = expected_installers(
        version, build, include_ios=True, include_linux=True, include_macos=True,
    )
    installers = release_installers(
        release, repo, tag, version, build,
        include_ios=include_ios, include_linux=include_linux, include_macos=include_macos,
    )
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
            if asset_name in installers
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


def attach_installer(repo, tag, pubspec, path, *, platform):
    version, build = read_version(pubspec, tag)
    path = Path(path)
    name = ios_installer_name(version, build) if platform == "ios" else linux_installer_name(version, build)
    label = "IPA" if platform == "ios" else "Linux archive"
    if path.name != name or not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Expected a non-empty {label} named {name}")
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError(f"Release {tag} does not exist")
    installers = release_installers(release, repo, tag, version, build, include_ios=False)
    if name in installers:
        print(f"Reusing published {label} {name}; it will not be overwritten")
        return
    # 归档内容、checksum 与源码 SHA 由调用工作流预先验证；这里只追加安装包。
    gh("release", "upload", tag, str(path), f"--repo={repo}")
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError("Updated Release could not be read back")
    release_installers(release, repo, tag, version, build,
                       include_ios=platform == "ios", include_linux=platform == "linux")


def attach_ios(repo, tag, pubspec, ipa):
    attach_installer(repo, tag, pubspec, ipa, platform="ios")


def attach_linux(repo, tag, pubspec, archive):
    attach_installer(repo, tag, pubspec, archive, platform="linux")


def is_manifest_extension(existing, manifest, *, allowed_platforms=("android", "windows", "ios", "linux", "macos")):
    """只允许同元信息、同已发布资产的严格超集，新增平台限于 allowed_platforms。"""
    if not isinstance(existing, dict) or not isinstance(existing.get("assets"), list):
        return False
    metadata = {key: value for key, value in manifest.items() if key != "assets"}
    old_metadata = {key: value for key, value in existing.items() if key != "assets"}
    # JSON 比较保留 bool/int、int/float 的类型差异。
    if json.dumps(old_metadata, sort_keys=True) != json.dumps(metadata, sort_keys=True):
        return False
    old_assets = {}
    for asset in existing["assets"]:
        if not isinstance(asset, dict) or not isinstance(asset.get("name"), str):
            return False
        if asset["name"] in old_assets:
            return False
        old_assets[asset["name"]] = asset
    new_assets = {asset["name"]: asset for asset in manifest["assets"]}
    if not old_assets.keys() < new_assets.keys():
        return False
    for name, asset in old_assets.items():
        if json.dumps(asset, sort_keys=True) != json.dumps(new_assets[name], sort_keys=True):
            return False
    return all(new_assets[name]["platform"] in allowed_platforms
               for name in new_assets.keys() - old_assets.keys())


def is_optional_manifest_extension(existing, manifest):
    """只允许同元信息、同已发布资产的严格超集，新增平台限于 iOS/Linux/macOS。"""
    return is_manifest_extension(existing, manifest, allowed_platforms=("ios", "linux", "macos"))


def _platform_ignored_artifact_names(version, build, platform):
    if platform == "ios":
        return {f"{ios_installer_name(version, build)}.sha256"}
    if platform == "linux":
        return {"SHA256SUMS", "source-commit.txt", f"{linux_installer_name(version, build)}.sha256"}
    if platform == "macos":
        return {"SHA256SUMS", "source-commit.txt", f"{macos_installer_name(version, build)}.sha256"}
    return set()


def _build_manifest_for_present_assets(release, repo, tag, version, build, required_expected):
    all_expected = expected_installers(
        version, build, include_ios=True, include_linux=True, include_macos=True,
    )
    optional = tuple(name for name in all_expected if name not in required_expected)
    installers = installer_assets(release, repo, tag, required_expected, optional=optional)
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
            for asset_name, (platform, arch) in all_expected.items()
            if asset_name in installers
        ],
    }


def publish_platform(repo, tag, pubspec, platform, artifacts, notes, output):
    """独立发布单一平台安装包：首发创建 Release，后续追加资产并单调更新 release.json。"""
    version, build = read_version(pubspec, tag)
    required = platform_installers(version, build, platform)
    all_expected = expected_installers(
        version, build, include_ios=True, include_linux=True, include_macos=True,
    )
    ignored = _platform_ignored_artifact_names(version, build, platform)
    paths = sorted(path for path in Path(artifacts).iterdir() if path.name not in ignored)
    names = {path.name for path in paths}
    missing = required.keys() - names
    unexpected = names - required.keys()
    if missing or unexpected:
        details = []
        if missing:
            details.append(f"missing: {', '.join(sorted(missing))}")
        if unexpected:
            details.append(f"unexpected: {', '.join(sorted(unexpected))}")
        raise ValueError(
            f"Build artifacts do not match expected {platform} installers ({'; '.join(details)})"
        )
    if any(not path.is_file() or path.stat().st_size == 0 for path in paths):
        raise ValueError("Build artifacts must be non-empty files")

    release = fetch_release(repo, tag)
    if release is None:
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
        existing_installers = installer_assets(
            release, repo, tag, {}, optional=tuple(all_expected.keys()),
        )
        to_upload = [path for path in paths if path.name not in existing_installers]
        if to_upload:
            gh("release", "upload", tag, *(str(path) for path in to_upload), f"--repo={repo}")
            release = fetch_release(repo, tag)
            if release is None:
                raise ValueError("Updated Release could not be read back")
        else:
            print(f"Reusing published {platform} installers for {tag}; they will not be overwritten")

    manifest = _build_manifest_for_present_assets(release, repo, tag, version, build, required)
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
        if not is_manifest_extension(existing_manifest, manifest):
            raise ValueError("Existing release.json differs; refusing to overwrite it")
        # 各平台 publish job 共用 concurrency group 串行执行；只替换已验证的子集清单。
        gh("release", "upload", tag, str(output), f"--repo={repo}", "--clobber")
    else:
        gh("release", "upload", tag, str(output), f"--repo={repo}")
    print(f"Published {platform} and updated release.json for {tag}")


def publish_manifest(repo, tag, pubspec, output, *, phase=None):
    if phase not in (None, "base", "complete", "linux"):
        raise ValueError(f"Unexpected manifest phase: {phase}")
    version, build = read_version(pubspec, tag)
    release = fetch_release(repo, tag)
    if release is None:
        raise ValueError(f"Release {tag} does not exist")
    manifest = build_manifest(release, repo, tag, version, build,
                              include_ios=phase in (None, "complete"), include_linux=phase == "linux")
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
        if phase is None or not is_optional_manifest_extension(existing_manifest, manifest):
            raise ValueError("Existing release.json differs; refusing to overwrite it")
        if phase == "base":
            print(f"Base release.json for {tag} is already present; an optional-platform job will update it")
            return
        # 追加 job 由工作流共用 concurrency group 串行执行；只替换已验证的子集清单。
        gh("release", "upload", tag, str(output), f"--repo={repo}", "--clobber")
    else:
        gh("release", "upload", tag, str(output), f"--repo={repo}")
    print(f"Uploaded release.json for {tag}")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("create", "upload", "attach-ios", "attach-linux", "publish"):
        subparser = commands.add_parser(command)
        subparser.add_argument("--repo", required=True)
        subparser.add_argument("--tag", required=True)
        subparser.add_argument("--pubspec", default="pubspec.yaml")
        if command == "create":
            subparser.add_argument("--phase", choices=("base", "complete"))
            subparser.add_argument("--artifacts", required=True)
            subparser.add_argument("--notes", required=True)
        elif command == "upload":
            subparser.add_argument("--phase", choices=("base", "complete", "linux"))
            subparser.add_argument("--output", default="build/release/release.json")
        elif command == "attach-ios":
            subparser.add_argument("--ipa", required=True)
        elif command == "attach-linux":
            subparser.add_argument("--archive", required=True)
        else:
            subparser.add_argument(
                "--platform", choices=("android", "windows", "ios", "linux", "macos"), required=True,
            )
            subparser.add_argument("--artifacts", required=True)
            subparser.add_argument("--notes", required=True)
            subparser.add_argument("--output", default="build/release/release.json")
    args = parser.parse_args()
    if args.command == "create":
        create_release(args.repo, args.tag, args.pubspec, args.artifacts, args.notes, include_ios=args.phase != "base")
    elif args.command == "upload":
        publish_manifest(args.repo, args.tag, args.pubspec, args.output, phase=args.phase)
    elif args.command == "attach-ios":
        attach_ios(args.repo, args.tag, args.pubspec, args.ipa)
    elif args.command == "attach-linux":
        attach_linux(args.repo, args.tag, args.pubspec, args.archive)
    else:
        publish_platform(
            args.repo, args.tag, args.pubspec, args.platform,
            args.artifacts, args.notes, args.output,
        )


if __name__ == "__main__":
    main()
