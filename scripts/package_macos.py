#!/usr/bin/env python3
"""Package a macOS .app bundle into a UDZO .dmg and verify sealed release artifacts."""

import argparse
import hashlib
import plistlib
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


UDIF_TRAILER_SIZE = 512
UDIF_MAGIC = b"koly"


def read_version(pubspec, tag=None):
    matches = re.findall(
        r"^version:[ \t]*(['\"]?)([0-9]+\.[0-9]+\.[0-9]+(?:\+[0-9]+)?)\1[ \t]*(?:#.*)?$",
        Path(pubspec).read_text(encoding="utf-8"),
        re.MULTILINE,
    )
    if len(matches) != 1:
        raise ValueError("Expected exactly one stable pubspec version X.Y.Z or X.Y.Z+N")
    version = matches[0][1]
    if tag and tag != "v" + version.split("+")[0]:
        raise ValueError(f"Tag {tag!r} does not match pubspec version {version}")
    return version


def archive_name(version):
    return f"kira-{version}-macos-universal.dmg"


def validate_source_sha(source_sha):
    if not re.fullmatch(r"[0-9a-f]{40}", source_sha):
        raise ValueError("Expected an immutable 40-character source commit SHA")


def sha256(path):
    checksum = hashlib.sha256()
    with Path(path).open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            checksum.update(chunk)
    return checksum.hexdigest()


def verify_app_bundle(app_bundle, version=None):
    app = Path(app_bundle)
    if app.is_symlink() or not app.is_dir() or app.suffix != ".app":
        raise ValueError(f"Expected a macOS .app bundle directory: {app}")
    info_path = app / "Contents" / "Info.plist"
    if not info_path.is_file():
        raise ValueError("Missing Contents/Info.plist in macOS app bundle")
    info = plistlib.loads(info_path.read_bytes())
    if info.get("CFBundlePackageType") != "APPL":
        raise ValueError("macOS app bundle CFBundlePackageType must be APPL")
    executable_name = info.get("CFBundleExecutable")
    if not isinstance(executable_name, str) or not executable_name or "/" in executable_name:
        raise ValueError("macOS app bundle has no valid CFBundleExecutable")
    bundle_id = info.get("CFBundleIdentifier")
    if not isinstance(bundle_id, str) or not bundle_id:
        raise ValueError("macOS app bundle has no valid CFBundleIdentifier")
    executable = app / "Contents" / "MacOS" / executable_name
    if not executable.is_file() or executable.stat().st_size == 0:
        raise ValueError(f"Missing or empty macOS executable: {executable_name}")
    if version is not None:
        expected_short, _, expected_build = version.partition("+")
        if info.get("CFBundleShortVersionString") != expected_short:
            raise ValueError(
                f"macOS bundle CFBundleShortVersionString {info.get('CFBundleShortVersionString')!r} "
                f"does not match {expected_short!r}"
            )
        if expected_build and str(info.get("CFBundleVersion")) != expected_build:
            raise ValueError(
                f"macOS bundle CFBundleVersion {info.get('CFBundleVersion')!r} "
                f"does not match {expected_build!r}"
            )
    frameworks = app / "Contents" / "Frameworks"
    for framework in ("App.framework", "FlutterMacOS.framework"):
        if not (frameworks / framework).is_dir():
            raise ValueError(f"Missing macOS framework: {framework}")
    asset_roots = (
        frameworks / "App.framework" / "Resources" / "flutter_assets",
        frameworks / "App.framework" / "Versions" / "A" / "Resources" / "flutter_assets",
    )
    has_assets = any(
        root.is_dir() and any(path.is_file() and path.stat().st_size > 0 for path in root.rglob("*"))
        for root in asset_roots
    )
    if not has_assets:
        raise ValueError("macOS app bundle has no Flutter assets")


def verify_dmg_image(dmg_path):
    path = Path(dmg_path)
    if path.is_symlink() or not path.is_file():
        raise ValueError("macOS DMG must be a regular file")
    size = path.stat().st_size
    if size < UDIF_TRAILER_SIZE:
        raise ValueError("macOS DMG is too small to be a valid UDIF image")
    with path.open("rb") as file:
        file.seek(-UDIF_TRAILER_SIZE, 2)
        trailer = file.read(UDIF_TRAILER_SIZE)
    if not trailer.startswith(UDIF_MAGIC):
        raise ValueError("macOS DMG does not have a valid UDIF koly trailer")


def create_dmg(app_bundle, output_dmg, volume_name="Kira"):
    app = Path(app_bundle)
    with tempfile.TemporaryDirectory(prefix="kira-macos-dmg-") as staging:
        stage = Path(staging)
        staged_app = stage / app.name
        if shutil.which("ditto"):
            subprocess.run(["ditto", str(app), str(staged_app)], check=True)
        else:
            shutil.copytree(app, staged_app, symlinks=True)
        (stage / "Applications").symlink_to("/Applications")
        subprocess.run(
            [
                "hdiutil",
                "create",
                "-volname",
                volume_name,
                "-srcfolder",
                str(stage),
                "-ov",
                "-format",
                "UDZO",
                str(output_dmg),
            ],
            check=True,
        )
        subprocess.run(["hdiutil", "verify", str(output_dmg)], check=True)


def package(app_bundle, pubspec, output_dir, source_sha, tag=None):
    validate_source_sha(source_sha)
    version = read_version(pubspec, tag)
    verify_app_bundle(app_bundle, version=version)
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    if any(output_dir.iterdir()):
        raise ValueError("macOS package output directory must be empty")
    dmg = output_dir / archive_name(version)
    create_dmg(app_bundle, dmg)
    verify_dmg_image(dmg)
    (output_dir / "SHA256SUMS").write_text(
        f"{sha256(dmg)}  {dmg.name}\n",
        encoding="utf-8",
        newline="\n",
    )
    (output_dir / "source-commit.txt").write_text(
        source_sha + "\n",
        encoding="utf-8",
        newline="\n",
    )
    return dmg


def verify_release(artifact_dir, pubspec, source_sha, tag):
    validate_source_sha(source_sha)
    version = read_version(pubspec, tag)
    directory = Path(artifact_dir)
    name = archive_name(version)
    if {path.name for path in directory.iterdir()} != {name, "SHA256SUMS", "source-commit.txt"}:
        raise ValueError(
            "macOS artifact must contain exactly the DMG, SHA256SUMS and source-commit.txt"
        )
    if any(path.is_symlink() or not path.is_file() for path in directory.iterdir()):
        raise ValueError("macOS artifact entries must be regular files")
    if (directory / "source-commit.txt").read_text(encoding="utf-8").strip() != source_sha:
        raise ValueError("macOS artifact source commit does not match the release tag")
    dmg = directory / name
    expected = f"{sha256(dmg)}  {name}"
    if (directory / "SHA256SUMS").read_text(encoding="utf-8").strip() != expected:
        raise ValueError("macOS DMG SHA-256 does not match SHA256SUMS")
    verify_dmg_image(dmg)
    return dmg


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("package", "verify-release"):
        subparser = commands.add_parser(command)
        subparser.add_argument("--pubspec", default="pubspec.yaml")
        subparser.add_argument("--source-sha", required=True)
        subparser.add_argument("--tag", required=command == "verify-release")
        if command == "package":
            subparser.add_argument("--app", required=True)
            subparser.add_argument("--output-dir", required=True)
        else:
            subparser.add_argument("--artifact-dir", required=True)
    args = parser.parse_args()
    if args.command == "package":
        dmg = package(args.app, args.pubspec, args.output_dir, args.source_sha, args.tag)
    else:
        dmg = verify_release(args.artifact_dir, args.pubspec, args.source_sha, args.tag)
    print(dmg)


if __name__ == "__main__":
    main()
