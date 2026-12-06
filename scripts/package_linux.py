#!/usr/bin/env python3
"""Package and verify a complete Linux bundle without extracting or executing it."""

import argparse
import hashlib
import posixpath
import re
import tarfile
from pathlib import Path, PurePosixPath


REQUIRED_FILES = ("kira", "lib/libapp.so", "lib/libflutter_linux_gtk.so")
ASSETS_PREFIX = "data/flutter_assets/"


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
    return f"kira-{version}-linux-x64.tar.gz"


def validate_source_sha(source_sha):
    if not re.fullmatch(r"[0-9a-f]{40}", source_sha):
        raise ValueError("Expected an immutable 40-character source commit SHA")


def sha256(path):
    checksum = hashlib.sha256()
    with Path(path).open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            checksum.update(chunk)
    return checksum.hexdigest()


def verify_bundle_archive(archive):
    # Inspect members only; downloaded build artifacts are never extracted or run.
    with tarfile.open(archive, "r:gz") as bundle:
        members = {}
        for member in bundle.getmembers():
            name = member.name
            path = PurePosixPath(name)
            if path.is_absolute() or ".." in path.parts or "\\" in name:
                raise ValueError(f"Unsafe Linux bundle path: {name}")
            name = str(path)
            if name == "." and member.isdir():
                continue
            if name in members:
                raise ValueError(f"Duplicate Linux bundle path: {name}")
            if not (member.isfile() or member.isdir() or member.issym() or member.islnk()):
                raise ValueError(f"Unsupported Linux bundle member: {name}")
            if member.issym() or member.islnk():
                target = member.linkname
                resolved = posixpath.normpath(
                    posixpath.join(str(path.parent), target) if member.issym() else target,
                )
                if (PurePosixPath(target).is_absolute() or "\\" in target
                        or resolved == ".." or resolved.startswith("../")):
                    raise ValueError(f"Unsafe Linux bundle link: {name}")
            members[name] = member
        for name, member in members.items():
            if any(str(parent) in members and not members[str(parent)].isdir()
                   for parent in PurePosixPath(name).parents if str(parent) != "."):
                raise ValueError(f"Linux bundle path has a non-directory parent: {name}")
        for name in REQUIRED_FILES:
            member = members.get(name)
            if member is None or not member.isfile() or member.size == 0:
                raise ValueError(f"Missing or empty Linux bundle file: {name}")
        if not members["kira"].mode & 0o111:
            raise ValueError("Linux bundle kira is not executable")
        if not any(name.startswith(ASSETS_PREFIX) and member.isfile() and member.size > 0
                   for name, member in members.items()):
            raise ValueError("Linux bundle has no Flutter assets")


def package(bundle, pubspec, output_dir, source_sha, tag=None):
    validate_source_sha(source_sha)
    version = read_version(pubspec, tag)
    bundle = Path(bundle)
    for name in REQUIRED_FILES:
        path = bundle / name
        if not path.is_file() or path.stat().st_size == 0:
            raise ValueError(f"Missing or empty Linux bundle file: {name}")
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    if any(output_dir.iterdir()):
        raise ValueError("Linux package output directory must be empty")
    archive = output_dir / archive_name(version)
    with tarfile.open(archive, "x:gz") as file:
        file.add(bundle, arcname=".")
    verify_bundle_archive(archive)
    (output_dir / "SHA256SUMS").write_text(
        f"{sha256(archive)}  {archive.name}\n", encoding="utf-8", newline="\n",
    )
    (output_dir / "source-commit.txt").write_text(source_sha + "\n", encoding="utf-8", newline="\n")
    return archive


def verify_release(artifact_dir, pubspec, source_sha, tag):
    validate_source_sha(source_sha)
    version = read_version(pubspec, tag)
    directory = Path(artifact_dir)
    name = archive_name(version)
    if {path.name for path in directory.iterdir()} != {name, "SHA256SUMS", "source-commit.txt"}:
        raise ValueError("Linux artifact must contain exactly the archive, SHA256SUMS and source-commit.txt")
    if any(path.is_symlink() or not path.is_file() for path in directory.iterdir()):
        raise ValueError("Linux artifact entries must be regular files")
    if (directory / "source-commit.txt").read_text(encoding="utf-8").strip() != source_sha:
        raise ValueError("Linux artifact source commit does not match the release tag")
    archive = directory / name
    expected = f"{sha256(archive)}  {name}"
    if (directory / "SHA256SUMS").read_text(encoding="utf-8").strip() != expected:
        raise ValueError("Linux archive SHA-256 does not match SHA256SUMS")
    verify_bundle_archive(archive)
    return archive


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("package", "verify-release"):
        subparser = commands.add_parser(command)
        subparser.add_argument("--pubspec", default="pubspec.yaml")
        subparser.add_argument("--source-sha", required=True)
        subparser.add_argument("--tag", required=command == "verify-release")
        if command == "package":
            subparser.add_argument("--bundle", required=True)
            subparser.add_argument("--output-dir", required=True)
        else:
            subparser.add_argument("--artifact-dir", required=True)
    args = parser.parse_args()
    if args.command == "package":
        archive = package(args.bundle, args.pubspec, args.output_dir, args.source_sha, args.tag)
    else:
        archive = verify_release(args.artifact_dir, args.pubspec, args.source_sha, args.tag)
    print(archive)


if __name__ == "__main__":
    main()
