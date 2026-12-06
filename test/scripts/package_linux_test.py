import hashlib
import importlib.util
import io
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/package_linux.py"
SPEC = importlib.util.spec_from_file_location("package_linux", SCRIPT)
linux = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(linux)


class PackageLinuxTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bundle = self.root / "bundle"
        self.pubspec = self.root / "pubspec.yaml"
        self.pubspec.write_text("version: 1.7.9+695\n", encoding="utf-8")
        self.tag = "v1.7.9"
        self.sha = "a" * 40
        self.dist = self.root / "dist"
        self.name = "kira-1.7.9+695-linux-x64.tar.gz"
        for name in (*linux.REQUIRED_FILES, "data/flutter_assets/AssetManifest.bin"):
            path = self.bundle / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"bundle contents")
        (self.bundle / "kira").chmod(0o755)

    def package(self):
        # Windows stat/chmod cannot represent a Linux executable's POSIX bits.
        original = tarfile.TarFile.gettarinfo

        def linux_tarinfo(file, *args, **kwargs):
            member = original(file, *args, **kwargs)
            if member.name == "./kira":
                member.mode |= 0o111
            return member

        with patch.object(tarfile.TarFile, "gettarinfo", new=linux_tarinfo):
            return linux.package(self.bundle, self.pubspec, self.dist, self.sha, self.tag)

    def verify(self):
        return linux.verify_release(self.dist, self.pubspec, self.sha, self.tag)

    def write_archive(self, entries):
        self.dist.mkdir(exist_ok=True)
        archive = self.dist / self.name
        with tarfile.open(archive, "w:gz") as bundle:
            for name, mode, kind, target in entries:
                member = tarfile.TarInfo(name)
                member.mode = mode
                if kind == "file":
                    member.size = 4
                    bundle.addfile(member, io.BytesIO(b"data"))
                else:
                    member.type = kind
                    member.linkname = target
                    bundle.addfile(member)
        return archive

    def valid_entries(self):
        return [(name, 0o755 if name == "kira" else 0o644, "file", "")
                for name in (*linux.REQUIRED_FILES, "data/flutter_assets/AssetManifest.bin")]

    def test_package_and_verify_preserve_complete_bundle_and_provenance(self):
        archive = self.package()
        self.assertEqual(archive.name, self.name)
        self.assertEqual(self.verify(), archive)
        self.assertEqual({path.name for path in self.dist.iterdir()},
                         {self.name, "SHA256SUMS", "source-commit.txt"})
        checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
        self.assertEqual((self.dist / "SHA256SUMS").read_text(), f"{checksum}  {self.name}\n")
        self.assertEqual((self.dist / "source-commit.txt").read_text(), self.sha + "\n")
        with tarfile.open(archive) as bundle:
            member = bundle.getmember("./kira")
            self.assertTrue(member.mode & 0o111)
            self.assertEqual(bundle.extractfile(member).read(), b"bundle contents")

    def test_version_handles_crlf_quotes_comments_and_build_text(self):
        for text, version in (
            ('version: 1.7.9+0695\r\n', "1.7.9+0695"),
            ('version: "1.7.9+695" # note\n', "1.7.9+695"),
            ("version: '1.7.9'  \n", "1.7.9"),
        ):
            with self.subTest(text=text):
                self.pubspec.write_bytes(text.encode())
                self.assertEqual(linux.read_version(self.pubspec, self.tag), version)

    def test_version_rejects_invalid_duplicate_and_mismatched_tags(self):
        for text in ('version: 1.7.9-beta1+1\n', 'version: "1.7.9\n',
                     'version: 1.7.9\nversion: 1.7.9\n', "name: kira\n"):
            with self.subTest(text=text):
                self.pubspec.write_text(text)
                with self.assertRaisesRegex(ValueError, "exactly one stable"):
                    linux.read_version(self.pubspec, self.tag)
        self.pubspec.write_text("version: 1.7.9+695\n")
        for tag in ("main", "v1.7.8", "v1.7.9-beta1"):
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "does not match"):
                linux.read_version(self.pubspec, tag)

    def test_package_rejects_missing_or_empty_bundle_files(self):
        for name in linux.REQUIRED_FILES:
            with self.subTest(name=name):
                path = self.bundle / name
                path.write_bytes(b"")
                with self.assertRaisesRegex(ValueError, "Missing or empty"):
                    self.package()
                path.write_bytes(b"data")
        (self.bundle / "kira").unlink()
        with self.assertRaisesRegex(ValueError, "Missing or empty"):
            self.package()

    def test_package_refuses_existing_output(self):
        self.dist.mkdir()
        sentinel = self.dist / "keep.txt"
        sentinel.write_text("keep")
        with self.assertRaisesRegex(ValueError, "must be empty"):
            self.package()
        self.assertEqual(sentinel.read_text(), "keep")

    def test_source_sha_must_be_immutable(self):
        for sha in ("main", "abc1234", "A" * 40, "g" * 40):
            with self.subTest(sha=sha), self.assertRaisesRegex(ValueError, "source commit SHA"):
                linux.package(self.bundle, self.pubspec, self.dist, sha, self.tag)
        self.assertFalse(self.dist.exists())

    def test_verify_rejects_wrong_source_and_checksum(self):
        self.package()
        source = self.dist / "source-commit.txt"
        source.write_text("b" * 40)
        with self.assertRaisesRegex(ValueError, "source commit does not match"):
            self.verify()
        source.write_text(self.sha + "\n")
        (self.dist / "SHA256SUMS").write_text("0" * 64 + "  " + self.name + "\n")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.verify()

    def test_verify_rejects_missing_or_unexpected_files_and_wrong_version(self):
        self.package()
        extra = self.dist / "old.tar.gz"
        extra.write_bytes(b"old")
        with self.assertRaisesRegex(ValueError, "exactly"):
            self.verify()
        extra.unlink()
        (self.dist / "source-commit.txt").unlink()
        with self.assertRaisesRegex(ValueError, "exactly"):
            self.verify()
        (self.dist / "source-commit.txt").write_text(self.sha)
        (self.dist / self.name).rename(self.dist / self.name.replace("+695", "+696"))
        with self.assertRaisesRegex(ValueError, "exactly"):
            self.verify()

    def test_verify_rejects_non_file_artifact_entries(self):
        self.package()
        (self.dist / "source-commit.txt").unlink()
        (self.dist / "source-commit.txt").mkdir()
        with self.assertRaisesRegex(ValueError, "regular files"):
            self.verify()

    def test_verify_rejects_tampered_archive(self):
        archive = self.package()
        with archive.open("ab") as file:
            file.write(b"tampered")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.verify()

    def test_archive_requires_executable_and_complete_assets(self):
        for removed in (*linux.REQUIRED_FILES, "data/flutter_assets/AssetManifest.bin"):
            entries = [entry for entry in self.valid_entries() if entry[0] != removed]
            with self.subTest(removed=removed), self.assertRaises(ValueError):
                linux.verify_bundle_archive(self.write_archive(entries))
        entries = self.valid_entries()
        entries[0] = ("kira", 0o644, "file", "")
        with self.assertRaisesRegex(ValueError, "not executable"):
            linux.verify_bundle_archive(self.write_archive(entries))

    def test_archive_rejects_traversal_duplicates_devices_and_escaping_links(self):
        invalid = (
            ("../outside", 0o644, "file", ""),
            ("/outside", 0o644, "file", ""),
            ("data\\outside", 0o644, "file", ""),
            ("kira", 0o755, "file", ""),
            ("device", 0o644, tarfile.CHRTYPE, ""),
            ("lib/link", 0o777, tarfile.SYMTYPE, "../../outside"),
            ("link", 0o777, tarfile.LNKTYPE, "/outside"),
            ("lib", 0o777, tarfile.SYMTYPE, "data"),
        )
        for entry in invalid:
            with self.subTest(entry=entry), self.assertRaises(ValueError):
                linux.verify_bundle_archive(self.write_archive(self.valid_entries() + [entry]))
        self.assertFalse((self.root / "outside").exists())

    def test_archive_allows_relative_resource_symlinks(self):
        entries = self.valid_entries() + [("lib/resource-link", 0o777, tarfile.SYMTYPE,
                                          "../data/flutter_assets/AssetManifest.bin")]
        linux.verify_bundle_archive(self.write_archive(entries))


if __name__ == "__main__":
    unittest.main()
