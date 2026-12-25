import hashlib
import importlib.util
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/package_macos.py"
SPEC = importlib.util.spec_from_file_location("package_macos", SCRIPT)
macos = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(macos)


class PackageMacosTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.app = self.root / "kira.app"
        self.pubspec = self.root / "pubspec.yaml"
        self.pubspec.write_text("version: 1.7.11+734\n", encoding="utf-8")
        self.tag = "v1.7.11"
        self.sha = "a" * 40
        self.dist = self.root / "dist"
        self.name = "kira-1.7.11+734-macos-universal.dmg"
        self._build_valid_app()

    def _build_valid_app(self, *, short_version="1.7.11", build_number="734"):
        info_path = self.app / "Contents" / "Info.plist"
        info_path.parent.mkdir(parents=True, exist_ok=True)
        info_path.write_bytes(
            plistlib.dumps({
                "CFBundlePackageType": "APPL",
                "CFBundleExecutable": "kira",
                "CFBundleIdentifier": "io.github.caolib.kira",
                "CFBundleShortVersionString": short_version,
                "CFBundleVersion": build_number,
            })
        )
        executable = self.app / "Contents" / "MacOS" / "kira"
        executable.parent.mkdir(parents=True, exist_ok=True)
        executable.write_bytes(b"mach-o binary")
        for framework in ("App.framework", "FlutterMacOS.framework"):
            (self.app / "Contents" / "Frameworks" / framework).mkdir(parents=True, exist_ok=True)
        asset = (
            self.app / "Contents" / "Frameworks" / "App.framework"
            / "Resources" / "flutter_assets" / "AssetManifest.bin"
        )
        asset.parent.mkdir(parents=True, exist_ok=True)
        asset.write_bytes(b"manifest")

    @staticmethod
    def _fake_dmg_bytes(body=b"compressed-dmg"):
        return body + macos.UDIF_MAGIC + (b"\x00" * (macos.UDIF_TRAILER_SIZE - len(macos.UDIF_MAGIC)))

    def package(self):
        def fake_create_dmg(app_bundle, output_dmg, volume_name="Kira"):
            Path(output_dmg).write_bytes(self._fake_dmg_bytes())

        with patch.object(macos, "create_dmg", side_effect=fake_create_dmg):
            return macos.package(self.app, self.pubspec, self.dist, self.sha, self.tag)

    def verify(self):
        return macos.verify_release(self.dist, self.pubspec, self.sha, self.tag)

    def test_package_and_verify_preserve_dmg_and_provenance(self):
        dmg = self.package()
        self.assertEqual(dmg.name, self.name)
        self.assertEqual(self.verify(), dmg)
        self.assertEqual(
            {path.name for path in self.dist.iterdir()},
            {self.name, "SHA256SUMS", "source-commit.txt"},
        )
        checksum = hashlib.sha256(dmg.read_bytes()).hexdigest()
        self.assertEqual((self.dist / "SHA256SUMS").read_text(), f"{checksum}  {self.name}\n")
        self.assertEqual((self.dist / "source-commit.txt").read_text(), self.sha + "\n")

    def test_version_handles_quotes_comments_and_rejects_mismatched_tags(self):
        self.pubspec.write_text('version: "1.7.11+734" # release\n', encoding="utf-8")
        self.assertEqual(macos.read_version(self.pubspec, self.tag), "1.7.11+734")
        for tag in ("main", "v1.7.10", "v1.7.11-beta1"):
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "does not match"):
                macos.read_version(self.pubspec, tag)

    def test_app_bundle_validation_rejects_missing_parts_and_version_mismatch(self):
        macos.verify_app_bundle(self.app, version="1.7.11+734")
        with self.assertRaisesRegex(ValueError, "CFBundleShortVersionString"):
            macos.verify_app_bundle(self.app, version="1.7.12+734")
        with self.assertRaisesRegex(ValueError, "CFBundleVersion"):
            macos.verify_app_bundle(self.app, version="1.7.11+735")
        (self.app / "Contents" / "MacOS" / "kira").write_bytes(b"")
        with self.assertRaisesRegex(ValueError, "Missing or empty macOS executable"):
            macos.verify_app_bundle(self.app, version="1.7.11+734")
        (self.app / "Contents" / "MacOS" / "kira").write_bytes(b"mach-o binary")
        (self.app / "Contents" / "Frameworks" / "App.framework" / "Resources" / "flutter_assets" / "AssetManifest.bin").unlink()
        with self.assertRaisesRegex(ValueError, "no Flutter assets"):
            macos.verify_app_bundle(self.app, version="1.7.11+734")

    def test_package_refuses_existing_output_and_mutable_source_sha(self):
        for sha in ("main", "abc1234", "A" * 40, "g" * 40):
            with self.subTest(sha=sha), self.assertRaisesRegex(ValueError, "source commit SHA"):
                macos.package(self.app, self.pubspec, self.dist, sha, self.tag)
        self.dist.mkdir()
        (self.dist / "keep.txt").write_text("keep")
        with self.assertRaisesRegex(ValueError, "must be empty"):
            self.package()

    def test_verify_rejects_wrong_source_checksum_or_invalid_udif_trailer(self):
        dmg = self.package()
        (self.dist / "source-commit.txt").write_text("b" * 40)
        with self.assertRaisesRegex(ValueError, "source commit does not match"):
            self.verify()
        (self.dist / "source-commit.txt").write_text(self.sha + "\n")
        (self.dist / "SHA256SUMS").write_text("0" * 64 + "  " + self.name + "\n")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.verify()
        dmg.write_bytes(b"not-a-dmg" * 80)
        checksum = hashlib.sha256(dmg.read_bytes()).hexdigest()
        (self.dist / "SHA256SUMS").write_text(f"{checksum}  {self.name}\n")
        with self.assertRaisesRegex(ValueError, "UDIF koly"):
            self.verify()

    def test_verify_rejects_extra_or_missing_files_and_non_files(self):
        self.package()
        extra = self.dist / "extra.txt"
        extra.write_text("x")
        with self.assertRaisesRegex(ValueError, "exactly"):
            self.verify()
        extra.unlink()
        (self.dist / "source-commit.txt").unlink()
        (self.dist / "source-commit.txt").mkdir()
        with self.assertRaisesRegex(ValueError, "regular files"):
            self.verify()


if __name__ == "__main__":
    unittest.main()
