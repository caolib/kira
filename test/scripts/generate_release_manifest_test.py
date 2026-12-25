# 在仓库根目录执行：python -I -m unittest discover -s test/scripts -p 'generate_release_manifest_test.py'
import copy
import hashlib
import importlib.util
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/generate_release_manifest.py"
SPEC = importlib.util.spec_from_file_location("release_manifest", SCRIPT)
manifest_script = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(manifest_script)


class ReleaseManifestTest(unittest.TestCase):
    def setUp(self):
        subprocess_guard = patch.object(
            manifest_script.subprocess, "run", side_effect=AssertionError("GitHub calls must be mocked"),
        )
        subprocess_guard.start()
        self.addCleanup(subprocess_guard.stop)
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = "test/repo"
        self.tag = "v1.7.6"
        self.version = "1.7.6"
        self.build = "629"
        self.ipa_name = "kira-1.7.6+629-ios-unsigned.ipa"
        self.linux_name = "kira-1.7.6+629-linux-x64.tar.gz"
        self.macos_name = "kira-1.7.6+629-macos-universal.dmg"
        self.pubspec = self.root / "pubspec.yaml"
        self.pubspec.write_text("name: kira\nversion: 1.7.6+629\n", encoding="utf-8")
        self.notes = self.root / "notes.md"
        self.notes.write_text('- 修复 "下载"\n- 路径 C:\\资料\n', encoding="utf-8")
        self.artifacts = self.root / "artifacts"
        self.artifacts.mkdir()
        self.payloads = {
            name: f"installer: {name}\n".encode()
            for name in (
                "kira-v1.7.6-629-arm64-v8a.apk",
                "kira-v1.7.6-629-armeabi-v7a.apk",
                "kira-v1.7.6-629-x86_64.apk",
                "kira-v1.7.6-629-windows-x64-setup.exe",
                self.ipa_name,
            )
        }
        for name, payload in self.payloads.items():
            (self.artifacts / name).write_bytes(payload)
        self.release = {
            "tag_name": self.tag,
            "name": f"App {self.tag}",
            "body": self.notes.read_text(encoding="utf-8"),
            "html_url": f"https://github.com/{self.repo}/releases/tag/{self.tag}",
            "published_at": "2026-11-07T20:30:00Z",
            "draft": False,
            "prerelease": False,
            "assets": [
                {
                    "name": name,
                    "state": "uploaded",
                    "size": len(payload),
                    "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{name}",
                    "digest": f"sha256:{hashlib.sha256(payload).hexdigest()}",
                }
                for name, payload in self.payloads.items()
            ],
        }
        self.output = self.root / "output/release.json"

    def build_manifest(self):
        return manifest_script.build_manifest(
            self.release, self.repo, self.tag, self.version, self.build,
        )

    def create_release(self):
        manifest_script.create_release(
            self.repo, self.tag, self.pubspec, self.artifacts, self.notes,
        )

    def publish_manifest(self):
        manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output)

    def mock_download(self, *args):
        self.assertEqual(args[:3], ("release", "download", self.tag))
        self.assertIn(f"--repo={self.repo}", args)
        name = args[args.index("--pattern") + 1]
        directory = Path(args[args.index("--dir") + 1])
        self.assertEqual(list(directory.iterdir()), [])
        (directory / name).write_bytes(self.payloads[name])

    def add_existing_manifest(self, data):
        payload = json.dumps(data, ensure_ascii=False, sort_keys=True).encode("utf-8")
        self.payloads["release.json"] = payload
        self.release["assets"].append({
            "name": "release.json",
            "state": "uploaded",
            "size": len(payload),
        })

    def add_linux(self):
        payload = b"validated Linux archive"
        self.payloads[self.linux_name] = payload
        archive = self.artifacts / self.linux_name
        archive.write_bytes(payload)
        self.release["assets"].append({
            "name": self.linux_name,
            "state": "uploaded",
            "size": len(payload),
            "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{self.linux_name}",
            "digest": f"sha256:{hashlib.sha256(payload).hexdigest()}",
        })
        return archive

    def add_macos(self):
        payload = b"validated macOS dmg"
        self.payloads[self.macos_name] = payload
        dmg = self.artifacts / self.macos_name
        dmg.write_bytes(payload)
        self.release["assets"].append({
            "name": self.macos_name,
            "state": "uploaded",
            "size": len(payload),
            "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{self.macos_name}",
            "digest": f"sha256:{hashlib.sha256(payload).hexdigest()}",
        })
        return dmg

    def mock_manifest_transfer(self, *args):
        if args[1] == "download":
            self.mock_download(*args)
        else:
            self.assertEqual(args[:3], ("release", "upload", self.tag))

    def test_manifest_has_all_installers_and_exact_metadata(self):
        with patch.object(manifest_script, "gh") as gh:
            data = self.build_manifest()
        gh.assert_not_called()
        self.assertEqual(data["schema_version"], 1)
        self.assertEqual(data["version"], self.version)
        self.assertEqual(data["build_number"], 629)
        self.assertIs(type(data["build_number"]), int)
        self.assertEqual(data["tag"], self.tag)
        self.assertEqual(data["name"], self.release["name"])
        self.assertEqual(data["published_at"], "2026-11-08T04:30:00+08:00")
        self.assertEqual(data["release_notes"], self.release["body"])
        self.assertEqual(data["release_url"], self.release["html_url"])
        self.assertEqual(len(data["assets"]), 5)
        self.assertEqual(
            {(asset["platform"], asset["arch"]) for asset in data["assets"]},
            {("android", "arm64-v8a"), ("android", "armeabi-v7a"),
             ("android", "x86_64"), ("windows", "x64"), ("ios", "arm64")},
        )
        self.assertEqual({asset["name"] for asset in data["assets"]}, set(self.payloads))
        ipa = next(asset for asset in data["assets"] if asset["name"] == self.ipa_name)
        self.assertEqual((ipa["platform"], ipa["arch"]), ("ios", "arm64"))
        for asset in data["assets"]:
            payload = self.payloads[asset["name"]]
            self.assertEqual(asset["size"], len(payload))
            self.assertEqual(asset["sha256"], hashlib.sha256(payload).hexdigest())
            self.assertEqual(asset["download_url"],
                             f"https://github.com/{self.repo}/releases/download/{self.tag}/{asset['name']}")

    def test_existing_manifest_is_not_an_installer(self):
        expected = self.build_manifest()
        self.add_existing_manifest(expected)
        self.assertEqual(self.build_manifest(), expected)

    def test_missing_ipa_is_rejected_before_hashing(self):
        self.release["assets"].pop()
        with patch.object(manifest_script, "asset_sha256") as checksum:
            with self.assertRaisesRegex(ValueError, r"Missing Release installers: .*\.ipa"):
                self.build_manifest()
        checksum.assert_not_called()

    def test_wrong_build_and_unexpected_assets_are_rejected(self):
        for name in ("kira-v1.7.6-630-arm64-v8a.apk", "checksums.txt", "../package.apk"):
            with self.subTest(name=name):
                release = copy.deepcopy(self.release)
                release["assets"][0]["name"] = name
                with self.assertRaisesRegex(ValueError, "Unexpected installer or version"):
                    manifest_script.build_manifest(release, self.repo, self.tag, self.version, self.build)

    def test_ipa_must_use_the_exact_pubspec_version(self):
        for name in ("kira-1.7.5+629-ios-unsigned.ipa", "kira-1.7.6+630-ios-unsigned.ipa",
                     "kira-v1.7.6-629-ios-unsigned.ipa", self.ipa_name + ".sha256"):
            with self.subTest(name=name):
                release = copy.deepcopy(self.release)
                release["assets"][-1]["name"] = name
                with self.assertRaisesRegex(ValueError, "Unexpected installer or version"):
                    manifest_script.build_manifest(release, self.repo, self.tag, self.version, self.build)

    def test_duplicate_assets_are_rejected(self):
        self.release["assets"].append(copy.deepcopy(self.release["assets"][0]))
        with self.assertRaisesRegex(ValueError, "Duplicate Release asset"):
            self.build_manifest()

    def test_incomplete_upload_and_invalid_size_are_rejected(self):
        for field, value in (("state", "new"), ("size", 0), ("size", True), ("size", "123")):
            with self.subTest(field=field, value=value):
                release = copy.deepcopy(self.release)
                release["assets"][0][field] = value
                with self.assertRaises(ValueError):
                    manifest_script.build_manifest(release, self.repo, self.tag, self.version, self.build)

    def test_draft_prerelease_and_wrong_tag_are_rejected(self):
        for field, value in (("draft", True), ("prerelease", True), ("tag_name", "CI")):
            with self.subTest(field=field):
                release = copy.deepcopy(self.release)
                release[field] = value
                with self.assertRaises(ValueError):
                    manifest_script.build_manifest(release, self.repo, self.tag, self.version, self.build)

    def test_noncanonical_download_and_release_urls_are_rejected(self):
        self.release["assets"][0]["browser_download_url"] = "https://mirror.example/package.apk"
        with self.assertRaisesRegex(ValueError, "Unexpected installer download URL"):
            self.build_manifest()
        self.release["html_url"] = "https://github.com/other/repo/releases/tag/v1.7.6"
        with self.assertRaisesRegex(ValueError, "Unexpected Release page URL"):
            self.build_manifest()

    def test_ipa_download_url_may_percent_encode_plus(self):
        asset = self.release["assets"][-1]
        asset["browser_download_url"] = asset["browser_download_url"].replace("+", "%2B")
        ipa = next(item for item in self.build_manifest()["assets"] if item["name"] == self.ipa_name)
        self.assertEqual(ipa["download_url"], asset["browser_download_url"])

    def test_invalid_publication_time_is_rejected(self):
        for timestamp in (None, "invalid", "2026-11-07T20:30:00"):
            with self.subTest(timestamp=timestamp):
                self.release["published_at"] = timestamp
                with self.assertRaises(ValueError):
                    self.build_manifest()

    def test_missing_digest_downloads_remote_bytes_in_isolated_directory(self):
        asset = self.release["assets"][-1]
        asset.pop("digest")
        # 本地重建包不能充当已经发布的包。
        (self.artifacts / asset["name"]).write_bytes(b"different rebuild")
        with patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
            data = self.build_manifest()
        self.assertEqual(gh.call_count, 1)
        ipa = next(item for item in data["assets"] if item["name"] == self.ipa_name)
        self.assertEqual(ipa["sha256"], hashlib.sha256(self.payloads[self.ipa_name]).hexdigest())

    def test_fallback_download_size_mismatch_fails(self):
        asset = self.release["assets"][0]
        asset["digest"] = None
        asset["size"] += 1
        with patch.object(manifest_script, "gh", side_effect=self.mock_download):
            with self.assertRaisesRegex(ValueError, "Downloaded asset size mismatch"):
                self.build_manifest()

    def test_invalid_digest_is_not_silently_ignored(self):
        for digest in ("sha256:broken", "md5:" + "0" * 32, 123, ""):
            with self.subTest(digest=digest):
                self.release["assets"][0]["digest"] = digest
                with self.assertRaisesRegex(ValueError, "Invalid GitHub asset digest"):
                    self.build_manifest()

    def test_tag_and_pubspec_must_agree_before_api_calls(self):
        for tag in ("main", "v1.7.5", "v1.7.6-beta1"):
            with self.subTest(tag=tag):
                with patch.object(manifest_script, "fetch_release") as fetch:
                    with self.assertRaisesRegex(ValueError, "does not match pubspec"):
                        manifest_script.create_release(self.repo, tag, self.pubspec, self.artifacts, self.notes)
                fetch.assert_not_called()

    def test_pubspec_requires_one_version_and_build_number(self):
        for content in ("version: 1.7.6\n", "version: 1.7.6+629\nversion: 1.7.6+630\n"):
            with self.subTest(content=content):
                self.pubspec.write_text(content, encoding="utf-8")
                with self.assertRaisesRegex(ValueError, "Expected one stable version"):
                    manifest_script.read_version(self.pubspec, self.tag)

    def test_filename_preserves_pubspec_build_text_but_manifest_build_number_is_numeric(self):
        self.pubspec.write_text("version: 1.7.6+0629\n", encoding="utf-8")
        version, build = manifest_script.read_version(self.pubspec, self.tag)
        for asset in self.release["assets"]:
            asset["name"] = asset["name"].replace("629", "0629")
            asset["browser_download_url"] = asset["browser_download_url"].replace("629", "0629")
        data = manifest_script.build_manifest(self.release, self.repo, self.tag, version, build)
        self.assertEqual(data["build_number"], 629)
        self.assertIn("kira-1.7.6+0629-ios-unsigned.ipa", {asset["name"] for asset in data["assets"]})

    def test_create_uploads_all_installers_and_verifies_existing_tag(self):
        for with_sidecar in (False, True):
            with self.subTest(with_sidecar=with_sidecar):
                if with_sidecar:
                    (self.artifacts / (self.ipa_name + ".sha256")).write_text(
                        hashlib.sha256(self.payloads[self.ipa_name]).hexdigest(), encoding="utf-8",
                    )
                with patch.object(manifest_script, "fetch_release", side_effect=[None, self.release]):
                    with patch.object(manifest_script, "gh") as gh:
                        self.create_release()
                gh.assert_called_once()
                args = gh.call_args.args
                self.assertEqual(args[:3], ("release", "create", self.tag))
                asset_end = args.index(f"--repo={self.repo}")
                self.assertCountEqual([Path(value).name for value in args[3:asset_end]], self.payloads)
                self.assertIn("--verify-tag", args)
                self.assertIn(f"--title=App {self.tag}", args)
                self.assertEqual(args[-2:], ("--notes-file", str(self.notes)))

    def test_retry_reuses_release_without_uploading_rebuilt_installers(self):
        for path in self.artifacts.iterdir():
            path.write_bytes(b"different rebuild")
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh") as gh:
                self.create_release()
        gh.assert_not_called()

    def test_invalid_local_artifacts_fail_before_create(self):
        (self.artifacts / next(iter(self.payloads))).unlink()
        with patch.object(manifest_script, "fetch_release", return_value=None):
            with patch.object(manifest_script, "gh") as gh:
                with self.assertRaisesRegex(ValueError, "Build artifacts do not match"):
                    self.create_release()
        gh.assert_not_called()

    def test_sidecar_does_not_replace_missing_ipa_and_wrong_ipa_is_rejected(self):
        (self.artifacts / self.ipa_name).rename(self.artifacts / self.ipa_name.replace("+629", "+630"))
        (self.artifacts / (self.ipa_name + ".sha256")).write_text("unused checksum", encoding="utf-8")
        with patch.object(manifest_script, "fetch_release", return_value=None):
            with patch.object(manifest_script, "gh") as gh:
                with self.assertRaisesRegex(ValueError, r"missing: .*\+629.*; unexpected: .*\+630"):
                    self.create_release()
        gh.assert_not_called()

    def test_empty_local_installer_fails_before_create(self):
        (self.artifacts / next(iter(self.payloads))).write_bytes(b"")
        with patch.object(manifest_script, "fetch_release", return_value=None):
            with patch.object(manifest_script, "gh") as gh:
                with self.assertRaisesRegex(ValueError, "non-empty files"):
                    self.create_release()
        gh.assert_not_called()

    def test_existing_release_without_ipa_is_not_modified_by_new_script(self):
        old_manifest = self.build_manifest()
        old_manifest["assets"] = [asset for asset in old_manifest["assets"] if asset["platform"] != "ios"]
        self.release["assets"].pop()
        self.add_existing_manifest(old_manifest)
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh") as gh:
                for action in (self.create_release, self.publish_manifest):
                    with self.subTest(action=action.__name__):
                        with self.assertRaisesRegex(ValueError, r"Missing Release installers: .*\.ipa"):
                            action()
        gh.assert_not_called()
        self.assertFalse(self.output.exists())

    def test_base_release_creates_with_only_android_and_windows(self):
        self.release["assets"].pop()
        (self.artifacts / self.ipa_name).unlink()
        with patch.object(manifest_script, "fetch_release", side_effect=[None, self.release]), \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.create_release(self.repo, self.tag, self.pubspec, self.artifacts,
                                           self.notes, include_ios=False)
        args = gh.call_args.args
        self.assertCountEqual([Path(path).name for path in args[3:args.index(f"--repo={self.repo}")]],
                              self.payloads.keys() - {self.ipa_name})

    def test_base_release_still_requires_every_android_and_windows_installer(self):
        (self.artifacts / self.ipa_name).unlink()
        (self.artifacts / next(iter(self.payloads))).unlink()
        with patch.object(manifest_script, "fetch_release", return_value=None), \
                patch.object(manifest_script, "gh") as gh:
            with self.assertRaisesRegex(ValueError, "Build artifacts do not match"):
                manifest_script.create_release(self.repo, self.tag, self.pubspec, self.artifacts,
                                               self.notes, include_ios=False)
        gh.assert_not_called()

    def test_attach_ios_uploads_only_the_ipa_and_checks_remote_result(self):
        base = copy.deepcopy(self.release)
        base["assets"].pop()
        ipa = self.artifacts / self.ipa_name
        with patch.object(manifest_script, "fetch_release", side_effect=[base, self.release]) as fetch, \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.attach_ios(self.repo, self.tag, self.pubspec, ipa)
        gh.assert_called_once_with("release", "upload", self.tag, str(ipa), f"--repo={self.repo}")
        self.assertEqual(fetch.call_count, 2)

    def test_attach_ios_does_not_replace_existing_ipa_or_accept_a_wrong_build(self):
        ipa = self.artifacts / self.ipa_name
        with patch.object(manifest_script, "fetch_release", return_value=self.release) as fetch, \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.attach_ios(self.repo, self.tag, self.pubspec, ipa)
            with self.assertRaisesRegex(ValueError, "Expected a non-empty IPA"):
                manifest_script.attach_ios(self.repo, self.tag, self.pubspec,
                                           self.artifacts / self.ipa_name.replace("629", "630"))
        fetch.assert_called_once()
        gh.assert_not_called()

    def test_create_failure_propagates(self):
        failure = subprocess.CalledProcessError(1, ["gh", "release", "create"])
        with patch.object(manifest_script, "fetch_release", return_value=None) as fetch:
            with patch.object(manifest_script, "gh", side_effect=failure):
                with self.assertRaises(subprocess.CalledProcessError):
                    self.create_release()
        self.assertEqual(fetch.call_count, 1)

    def test_publish_serializes_utf8_and_uploads_only_manifest(self):
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh") as gh:
                self.publish_manifest()
        data = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertEqual(data, self.build_manifest())
        self.assertIn("修复".encode("utf-8"), self.output.read_bytes())
        self.assertTrue(self.output.read_bytes().endswith(b"\n"))
        gh.assert_called_once_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}")

    def test_upload_base_manifest_before_ios_is_available(self):
        self.release["assets"].pop()
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="base")
        data = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertEqual({asset["platform"] for asset in data["assets"]}, {"android", "windows"})
        self.assertEqual(len(data["assets"]), 4)
        gh.assert_called_once_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}")

    def test_complete_manifest_replaces_only_an_equivalent_base_manifest(self):
        complete = self.build_manifest()
        base = {**complete, "assets": [asset for asset in complete["assets"] if asset["platform"] != "ios"]}
        self.add_existing_manifest(base)
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=lambda *args: (
                    self.mock_download(*args) if args[1] == "download" else None)) as gh:
            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="complete")
        self.assertEqual(json.loads(self.output.read_text(encoding="utf-8")), complete)
        self.assertEqual(gh.call_count, 2)
        gh.assert_called_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}", "--clobber")

    def test_complete_manifest_rejects_an_existing_base_with_different_metadata(self):
        base = self.build_manifest()
        base["assets"].pop()
        base["assets"][0]["sha256"] = "0" * 64
        self.add_existing_manifest(base)
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
            with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="complete")
        gh.assert_called_once()

    def test_complete_phase_requires_the_ipa(self):
        self.release["assets"].pop()
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh") as gh:
            with self.assertRaisesRegex(ValueError, r"Missing Release installers: .*\.ipa"):
                manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="complete")
        gh.assert_not_called()

    def test_base_retry_never_overwrites_a_manifest_after_ios_upload(self):
        complete = self.build_manifest()
        base = {**complete, "assets": complete["assets"][:-1]}
        for existing in (base, complete):
            with self.subTest(has_ios=existing is complete):
                self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != "release.json"]
                self.output.unlink(missing_ok=True)
                self.add_existing_manifest(existing)
                with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                        patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                    manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="base")
                gh.assert_called_once()

    def test_correct_existing_manifest_is_validated_then_skipped(self):
        self.add_existing_manifest(self.build_manifest())
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                self.publish_manifest()
        self.assertEqual(gh.call_count, 1)
        self.assertEqual(gh.call_args.args[:2], ("release", "download"))

    def test_wrong_existing_manifest_is_not_overwritten(self):
        wrong = self.build_manifest()
        wrong["build_number"] += 1
        self.add_existing_manifest(wrong)
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                    self.publish_manifest()
        self.assertEqual(gh.call_count, 1)
        self.assertNotIn("upload", gh.call_args.args)

    def test_existing_manifest_checks_json_types_not_just_numeric_equality(self):
        wrong = self.build_manifest()
        wrong["schema_version"] = True
        self.add_existing_manifest(wrong)
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh", side_effect=self.mock_download):
                with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                    self.publish_manifest()

    def test_missing_release_cannot_publish_manifest(self):
        with patch.object(manifest_script, "fetch_release", return_value=None):
            with patch.object(manifest_script, "gh") as gh:
                with self.assertRaisesRegex(ValueError, "does not exist"):
                    self.publish_manifest()
        gh.assert_not_called()
        self.assertFalse(self.output.exists())

    def test_upload_failure_propagates_without_clobber_or_delete(self):
        failure = subprocess.CalledProcessError(1, ["gh", "release", "upload"])
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh", side_effect=failure) as gh:
                with self.assertRaises(subprocess.CalledProcessError):
                    self.publish_manifest()
        self.assertNotIn("--clobber", gh.call_args.args)
        self.assertEqual(gh.call_count, 1)

    def test_existing_local_output_is_not_overwritten(self):
        self.output.parent.mkdir()
        self.output.write_text("keep this file", encoding="utf-8")
        with patch.object(manifest_script, "fetch_release", return_value=self.release):
            with patch.object(manifest_script, "gh") as gh:
                with self.assertRaises(FileExistsError):
                    self.publish_manifest()
        gh.assert_not_called()
        self.assertEqual(self.output.read_text(encoding="utf-8"), "keep this file")

    def test_api_200_parses_headers_and_json(self):
        for newline in ("\n", "\r\n"):
            with self.subTest(newline=newline):
                output = f"HTTP/2.0 200 OK{newline}Content-Type: application/json{newline}{newline}"
                result = subprocess.CompletedProcess([], 0, output + json.dumps(self.release), "")
                with patch.object(manifest_script.subprocess, "run", return_value=result):
                    self.assertEqual(manifest_script.fetch_release(self.repo, self.tag), self.release)

    def test_only_explicit_api_404_means_missing_release(self):
        result = subprocess.CompletedProcess([], 1, "HTTP/2.0 404 Not Found\n\n{}", "gh: Not Found (HTTP 404)")
        with patch.object(manifest_script.subprocess, "run", return_value=result):
            self.assertIsNone(manifest_script.fetch_release(self.repo, self.tag))
        for stdout, stderr in (("HTTP/2.0 403 Forbidden\n\n{}", "forbidden"),
                               ("", "network failure")):
            with self.subTest(stderr=stderr):
                result = subprocess.CompletedProcess([], 1, stdout, stderr)
                with patch.object(manifest_script.subprocess, "run", return_value=result):
                    with patch.object(manifest_script.sys, "stderr") as log:
                        with self.assertRaises(subprocess.CalledProcessError):
                            manifest_script.fetch_release(self.repo, self.tag)
                        log.write.assert_called_once_with(stderr)

    def test_all_phases_preserve_already_published_optional_platforms(self):
        self.add_linux()
        for phase in ("base", "complete", "linux", None):
            with self.subTest(phase=phase):
                self.output.unlink(missing_ok=True)
                with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                        patch.object(manifest_script, "gh") as gh:
                    manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase=phase)
                data = json.loads(self.output.read_text(encoding="utf-8"))
                self.assertEqual({asset["platform"] for asset in data["assets"]},
                                 {"android", "windows", "ios", "linux"})
                linux = next(asset for asset in data["assets"] if asset["name"] == self.linux_name)
                self.assertEqual((linux["platform"], linux["arch"]), ("linux", "x64"))
                self.assertEqual(linux["sha256"], hashlib.sha256(self.payloads[self.linux_name]).hexdigest())
                gh.assert_called_once_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}")

    def test_linux_phase_updates_base_without_requiring_ipa(self):
        self.release["assets"].pop()
        base = manifest_script.build_manifest(self.release, self.repo, self.tag, self.version,
                                              self.build, include_ios=False)
        self.add_existing_manifest(base)
        self.add_linux()
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=self.mock_manifest_transfer) as gh:
            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="linux")
        data = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertEqual({asset["platform"] for asset in data["assets"]}, {"android", "windows", "linux"})
        gh.assert_called_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}", "--clobber")

    def test_linux_phase_requires_linux_before_hashing_or_uploading(self):
        for with_ios in (True, False):
            with self.subTest(with_ios=with_ios):
                release = copy.deepcopy(self.release)
                if not with_ios:
                    release["assets"].pop()
                with patch.object(manifest_script, "fetch_release", return_value=release), \
                        patch.object(manifest_script, "asset_sha256") as checksum, \
                        patch.object(manifest_script, "gh") as gh:
                    with self.assertRaisesRegex(ValueError, r"Missing Release installers: .*linux-x64\.tar\.gz"):
                        manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="linux")
                checksum.assert_not_called()
                gh.assert_not_called()
                self.assertFalse(self.output.exists())

    def test_ios_and_linux_append_in_either_order_without_losing_platforms(self):
        initial = copy.deepcopy(self.release)
        final_manifests = []
        for order in (("ios", "linux"), ("linux", "ios")):
            with self.subTest(order=order):
                self.output.unlink(missing_ok=True)
                self.release = copy.deepcopy(initial)
                self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != self.ipa_name]
                archive = self.add_linux()
                self.release["assets"].pop()
                calls = []

                def transfer(*args):
                    calls.append(args)
                    if args[1] == "download":
                        return self.mock_download(*args)
                    self.assertEqual(args[:3], ("release", "upload", self.tag))
                    path = Path(args[3])
                    if path.name == "release.json":
                        existing = any(asset["name"] == path.name for asset in self.release["assets"])
                        self.assertEqual("--clobber" in args, existing)
                        self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != path.name]
                        self.add_existing_manifest(json.loads(path.read_text(encoding="utf-8")))
                    else:
                        self.assertNotIn("--clobber", args)
                        self.release["assets"].append({
                            "name": path.name, "state": "uploaded", "size": path.stat().st_size,
                            "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{path.name}",
                            "digest": f"sha256:{hashlib.sha256(path.read_bytes()).hexdigest()}",
                        })

                with patch.object(manifest_script, "fetch_release", side_effect=lambda *args: copy.deepcopy(self.release)), \
                        patch.object(manifest_script, "gh", side_effect=transfer):
                    manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="base")
                    expected_platforms = {"android", "windows"}
                    for platform in order:
                        self.output.unlink()
                        if platform == "ios":
                            manifest_script.attach_ios(self.repo, self.tag, self.pubspec, self.artifacts / self.ipa_name)
                        else:
                            manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
                        phase = "complete" if platform == "ios" else "linux"
                        manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase=phase)
                        expected_platforms.add(platform)
                        published = json.loads(self.payloads["release.json"])
                        self.assertEqual({asset["platform"] for asset in published["assets"]}, expected_platforms)
                    final_manifests.append(published)
                self.assertEqual(sum(args[1] == "upload" for args in calls), 5)
        self.assertEqual(final_manifests[0], final_manifests[1])

    def test_ios_upload_failure_does_not_prevent_linux_append(self):
        self.release["assets"].pop()
        base = manifest_script.build_manifest(self.release, self.repo, self.tag, self.version,
                                              self.build, include_ios=False)
        self.add_existing_manifest(base)
        archive = self.add_linux()
        linux_asset = self.release["assets"].pop()
        failure = subprocess.CalledProcessError(1, ["gh", "release", "upload"])
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=failure) as gh:
            with self.assertRaises(subprocess.CalledProcessError):
                manifest_script.attach_ios(self.repo, self.tag, self.pubspec, self.artifacts / self.ipa_name)
        gh.assert_called_once()
        self.assertNotIn("--clobber", gh.call_args.args)
        updated = copy.deepcopy(self.release)
        updated["assets"].append(linux_asset)
        with patch.object(manifest_script, "fetch_release", side_effect=[self.release, updated]), \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
        gh.assert_called_once_with("release", "upload", self.tag, str(archive), f"--repo={self.repo}")
        with patch.object(manifest_script, "fetch_release", return_value=updated), \
                patch.object(manifest_script, "gh", side_effect=self.mock_manifest_transfer):
            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="linux")
        self.assertNotIn("ios", {asset["platform"] for asset in json.loads(self.output.read_text(encoding="utf-8"))["assets"]})

    def test_base_create_retry_accepts_linux_without_requiring_ios_or_local_artifacts(self):
        self.release["assets"].pop()
        self.add_linux()
        for path in self.artifacts.iterdir():
            path.unlink()
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.create_release(self.repo, self.tag, self.pubspec, self.artifacts,
                                           self.notes, include_ios=False)
        gh.assert_not_called()

    def test_base_retry_does_not_clobber_any_verified_optional_subset(self):
        self.add_linux()
        complete = self.build_manifest()
        for platforms in ({"android", "windows"}, {"android", "windows", "ios"},
                          {"android", "windows", "linux"}, {"android", "windows", "ios", "linux"}):
            with self.subTest(platforms=platforms):
                self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != "release.json"]
                self.output.unlink(missing_ok=True)
                existing = {**complete, "assets": [asset for asset in complete["assets"] if asset["platform"] in platforms]}
                self.add_existing_manifest(existing)
                with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                        patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                    manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="base")
                gh.assert_called_once()
                self.assertEqual(json.loads(self.output.read_text(encoding="utf-8")), complete)

    def test_default_phase_never_replaces_an_optional_subset(self):
        self.add_linux()
        complete = self.build_manifest()
        self.add_existing_manifest({**complete, "assets": [asset for asset in complete["assets"] if asset["platform"] != "linux"]})
        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
            with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                self.publish_manifest()
        gh.assert_called_once()

    def test_manifest_cannot_drop_a_previously_published_optional_platform(self):
        self.add_linux()
        complete = self.build_manifest()
        for removed, phase in (("ios", "linux"), ("linux", "complete")):
            for action_phase in ("base", phase):
                with self.subTest(removed=removed, phase=action_phase):
                    release = copy.deepcopy(self.release)
                    name = self.ipa_name if removed == "ios" else self.linux_name
                    release["assets"] = [asset for asset in release["assets"] if asset["name"] not in (name, "release.json")]
                    self.output.unlink(missing_ok=True)
                    self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != "release.json"]
                    self.add_existing_manifest(complete)
                    release["assets"].append(copy.deepcopy(self.release["assets"][-1]))
                    with patch.object(manifest_script, "fetch_release", return_value=release), \
                            patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                        with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase=action_phase)
                    gh.assert_called_once()

    def test_extension_rejects_changed_metadata_assets_and_nonoptional_additions(self):
        self.add_linux()
        complete = self.build_manifest()
        base = {**complete, "assets": complete["assets"][:4]}
        mutations = (
            lambda data: data.update(name="different title"),
            lambda data: data.update(release_notes="different notes"),
            lambda data: data.update(published_at="2026-11-08T04:30:01+08:00"),
            lambda data: data.update(schema_version=True),
            lambda data: data.update(build_number=629.0),
            lambda data: data.update(unexpected="field"),
            lambda data: data["assets"][0].update(sha256="0" * 64),
            lambda data: data["assets"][0].update(size=True),
            lambda data: data["assets"][0].update(download_url="https://mirror.example/package.apk"),
            lambda data: data["assets"][0].update(arch="other"),
            lambda data: data["assets"].pop(0),
            lambda data: data["assets"].append(copy.deepcopy(data["assets"][0])),
            lambda data: data.update(assets=[None]),
            lambda data: data.update(assets="invalid"),
        )
        for index, mutate in enumerate(mutations):
            for phase in ("base", "complete", "linux"):
                with self.subTest(mutation=index, phase=phase):
                    self.release["assets"] = [asset for asset in self.release["assets"] if asset["name"] != "release.json"]
                    self.output.unlink(missing_ok=True)
                    existing = copy.deepcopy(base)
                    mutate(existing)
                    self.add_existing_manifest(existing)
                    with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                            patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
                        with self.assertRaisesRegex(ValueError, "refusing to overwrite"):
                            manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase=phase)
                    gh.assert_called_once()

    def test_attach_linux_uploads_only_archive_and_reads_back(self):
        archive = self.add_linux()
        (self.artifacts / (self.linux_name + ".sha256")).write_text("validated separately", encoding="utf-8")
        updated = copy.deepcopy(self.release)
        self.release["assets"].pop()
        with patch.object(manifest_script, "fetch_release", side_effect=[self.release, updated]) as fetch, \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
        gh.assert_called_once_with("release", "upload", self.tag, str(archive), f"--repo={self.repo}")
        self.assertEqual(fetch.call_count, 2)

    def test_attach_linux_never_overwrites_published_archive_with_rebuilt_bytes(self):
        archive = self.add_linux()
        archive.write_bytes(b"different rebuild")
        with patch.object(manifest_script, "fetch_release", return_value=self.release) as fetch, \
                patch.object(manifest_script, "gh") as gh:
            manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
        fetch.assert_called_once()
        gh.assert_not_called()

    def test_publish_platform_allows_any_order_and_produces_identical_manifest(self):
        self.add_linux()
        self.add_macos()
        final_manifests = []
        for order in (
            ("macos", "linux", "android", "ios", "windows"),
            ("android", "windows", "linux", "ios", "macos"),
        ):
            with self.subTest(order=order):
                remote = None
                platform_dirs = {}
                for platform in ("android", "windows", "ios", "linux", "macos"):
                    pdir = self.root / f"stage_{order[0]}_{platform}"
                    pdir.mkdir()
                    for name in manifest_script.platform_installers(self.version, self.build, platform):
                        (pdir / name).write_bytes(self.payloads[name])
                    if platform == "ios":
                        (pdir / f"{self.ipa_name}.sha256").write_text("checksum", encoding="utf-8")
                    if platform in ("linux", "macos"):
                        (pdir / "SHA256SUMS").write_text("checksum", encoding="utf-8")
                        (pdir / "source-commit.txt").write_text("sha", encoding="utf-8")
                    platform_dirs[platform] = pdir

                def fake_gh(*args):
                    nonlocal remote
                    if args[:2] == ("release", "download"):
                        return self.mock_download(*args)
                    if args[:2] == ("release", "create"):
                        self.assertIsNone(remote)
                        repo_idx = args.index(f"--repo={self.repo}")
                        uploaded = [Path(p) for p in args[3:repo_idx]]
                        remote = {
                            "tag_name": self.tag,
                            "name": f"App {self.tag}",
                            "body": self.notes.read_text(encoding="utf-8"),
                            "html_url": f"https://github.com/{self.repo}/releases/tag/{self.tag}",
                            "published_at": "2026-11-07T20:30:00Z",
                            "draft": False,
                            "prerelease": False,
                            "assets": [
                                {
                                    "name": path.name,
                                    "state": "uploaded",
                                    "size": path.stat().st_size,
                                    "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{path.name}",
                                    "digest": f"sha256:{hashlib.sha256(path.read_bytes()).hexdigest()}",
                                }
                                for path in uploaded
                            ],
                        }
                        return
                    self.assertEqual(args[:3], ("release", "upload", self.tag))
                    repo_idx = args.index(f"--repo={self.repo}")
                    uploaded = [Path(p) for p in args[3:repo_idx]]
                    for path in uploaded:
                        if path.name == "release.json":
                            existing = any(a["name"] == "release.json" for a in remote["assets"])
                            self.assertEqual("--clobber" in args, existing)
                            remote["assets"] = [a for a in remote["assets"] if a["name"] != "release.json"]
                            payload = path.read_bytes()
                            self.payloads["release.json"] = payload
                            remote["assets"].append({
                                "name": "release.json",
                                "state": "uploaded",
                                "size": len(payload),
                            })
                        else:
                            self.assertNotIn("--clobber", args)
                            remote["assets"].append({
                                "name": path.name,
                                "state": "uploaded",
                                "size": path.stat().st_size,
                                "browser_download_url": f"https://github.com/{self.repo}/releases/download/{self.tag}/{path.name}",
                                "digest": f"sha256:{hashlib.sha256(path.read_bytes()).hexdigest()}",
                            })

                seen_platforms = set()
                with patch.object(manifest_script, "fetch_release", side_effect=lambda *_: copy.deepcopy(remote)), \
                        patch.object(manifest_script, "gh", side_effect=fake_gh):
                    for platform in order:
                        self.output.unlink(missing_ok=True)
                        manifest_script.publish_platform(
                            self.repo, self.tag, self.pubspec, platform,
                            platform_dirs[platform], self.notes, self.output,
                        )
                        seen_platforms.add(platform)
                        published = json.loads(self.payloads["release.json"])
                        self.assertEqual({a["platform"] for a in published["assets"]}, seen_platforms)
                    # 重试已发布平台幂等不报错
                    self.output.unlink(missing_ok=True)
                    manifest_script.publish_platform(
                        self.repo, self.tag, self.pubspec, order[0],
                        platform_dirs[order[0]], self.notes, self.output,
                    )
                final_manifests.append(json.loads(self.payloads["release.json"]))
        self.assertEqual(final_manifests[0], final_manifests[1])
        self.assertEqual([a["platform"] for a in final_manifests[0]["assets"]],
                         ["android", "android", "android", "windows", "ios", "linux", "macos"])
        macos_asset = next(a for a in final_manifests[0]["assets"] if a["platform"] == "macos")
        self.assertEqual((macos_asset["name"], macos_asset["arch"]), (self.macos_name, "universal"))

    def test_attach_linux_rejects_wrong_version_build_name_empty_and_missing_archive(self):
        names = ("kira-1.7.5+629-linux-x64.tar.gz", "kira-1.7.6+630-linux-x64.tar.gz",
                 "kira-v1.7.6-629-linux-x64.tar.gz", self.linux_name + ".sha256",
                 "kira-1.7.6+629-linux-arm64.tar.gz")
        for name in names:
            path = self.artifacts / name
            path.write_bytes(b"archive")
            with self.subTest(name=name), \
                    patch.object(manifest_script, "fetch_release") as fetch, \
                    patch.object(manifest_script, "gh") as gh:
                with self.assertRaisesRegex(ValueError, "Expected a non-empty Linux archive"):
                    manifest_script.attach_linux(self.repo, self.tag, self.pubspec, path)
            fetch.assert_not_called()
            gh.assert_not_called()
        path = self.artifacts / self.linux_name
        for kind in ("missing", "empty", "directory"):
            if kind == "empty":
                path.write_bytes(b"")
            elif kind == "directory":
                path.unlink()
                path.mkdir()
            with self.subTest(kind=kind), patch.object(manifest_script, "fetch_release") as fetch:
                with self.assertRaisesRegex(ValueError, "Expected a non-empty Linux archive"):
                    manifest_script.attach_linux(self.repo, self.tag, self.pubspec, path)
            fetch.assert_not_called()

    def test_attach_linux_rejects_wrong_tag_before_api_call(self):
        archive = self.add_linux()
        with patch.object(manifest_script, "fetch_release") as fetch:
            with self.assertRaisesRegex(ValueError, "does not match pubspec"):
                manifest_script.attach_linux(self.repo, "v1.7.5", self.pubspec, archive)
        fetch.assert_not_called()

    def test_linux_remote_assets_reject_wrong_names_duplicates_and_incomplete_uploads(self):
        self.add_linux()
        mutations = (
            ("name", "kira-1.7.5+629-linux-x64.tar.gz"),
            ("name", "kira-1.7.6+630-linux-x64.tar.gz"),
            ("name", self.linux_name + ".sha256"),
            ("state", "new"), ("size", 0), ("size", True),
            ("browser_download_url", "https://mirror.example/linux.tar.gz"),
        )
        for field, value in mutations:
            with self.subTest(field=field, value=value):
                release = copy.deepcopy(self.release)
                release["assets"][-1][field] = value
                with self.assertRaises(ValueError):
                    manifest_script.build_manifest(release, self.repo, self.tag, self.version,
                                                   self.build, include_ios=False)
        self.release["assets"].append(copy.deepcopy(self.release["assets"][-1]))
        with self.assertRaisesRegex(ValueError, "Duplicate Release asset"):
            self.build_manifest()

    def test_linux_download_url_may_percent_encode_plus_and_old_assets_use_remote_digest_fallback(self):
        self.add_linux()
        asset = self.release["assets"][-1]
        asset["browser_download_url"] = asset["browser_download_url"].replace("+", "%2B")
        asset.pop("digest")
        (self.artifacts / self.linux_name).write_bytes(b"different rebuild")
        with patch.object(manifest_script, "gh", side_effect=self.mock_download) as gh:
            data = self.build_manifest()
        linux = next(item for item in data["assets"] if item["platform"] == "linux")
        self.assertEqual(linux["download_url"], asset["browser_download_url"])
        self.assertEqual(linux["sha256"], hashlib.sha256(self.payloads[self.linux_name]).hexdigest())
        gh.assert_called_once()

    def test_attach_linux_requires_existing_stable_release_and_all_four_base_installers(self):
        archive = self.add_linux()
        valid = copy.deepcopy(self.release)
        valid["assets"].pop()
        cases = [("missing", None), ("missing base", {**valid, "assets": valid["assets"][1:]}),
                 ("draft", {**valid, "draft": True}), ("prerelease", {**valid, "prerelease": True})]
        for name, release in cases:
            with self.subTest(name=name), patch.object(manifest_script, "fetch_release", return_value=release), \
                    patch.object(manifest_script, "gh") as gh:
                with self.assertRaises(ValueError):
                    manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
            gh.assert_not_called()

    def test_attach_linux_readback_rejects_missing_release_archive_and_base_installer(self):
        archive = self.add_linux()
        updated = copy.deepcopy(self.release)
        self.release["assets"].pop()
        for release in (None, self.release, {**updated, "assets": updated["assets"][1:]}):
            with self.subTest(release=release), \
                    patch.object(manifest_script, "fetch_release", side_effect=[self.release, release]) as fetch, \
                    patch.object(manifest_script, "gh") as gh:
                with self.assertRaises(ValueError):
                    manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
            self.assertEqual(fetch.call_count, 2)
            gh.assert_called_once_with("release", "upload", self.tag, str(archive), f"--repo={self.repo}")

    def test_linux_network_and_upload_failures_propagate_without_fallback_or_clobber(self):
        archive = self.add_linux()
        self.release["assets"].pop()
        failure = subprocess.CalledProcessError(1, ["gh"])
        for stage in ("initial fetch", "upload", "readback"):
            with self.subTest(stage=stage):
                fetch_results = [failure] if stage == "initial fetch" else [self.release, failure]
                with patch.object(manifest_script, "fetch_release", side_effect=fetch_results) as fetch, \
                        patch.object(manifest_script, "gh", side_effect=failure if stage == "upload" else None) as gh:
                    with self.assertRaises(subprocess.CalledProcessError):
                        manifest_script.attach_linux(self.repo, self.tag, self.pubspec, archive)
                if stage == "initial fetch":
                    gh.assert_not_called()
                else:
                    gh.assert_called_once_with("release", "upload", self.tag, str(archive), f"--repo={self.repo}")
                self.assertEqual(fetch.call_count, 2 if stage == "readback" else 1)

    def test_linux_manifest_upload_failure_does_not_delete_existing_manifest(self):
        self.release["assets"].pop()
        base = manifest_script.build_manifest(self.release, self.repo, self.tag, self.version,
                                              self.build, include_ios=False)
        self.add_existing_manifest(base)
        self.add_linux()
        failure = subprocess.CalledProcessError(1, ["gh", "release", "upload"])

        def transfer(*args):
            if args[1] == "download":
                return self.mock_download(*args)
            raise failure

        with patch.object(manifest_script, "fetch_release", return_value=self.release), \
                patch.object(manifest_script, "gh", side_effect=transfer) as gh:
            with self.assertRaises(subprocess.CalledProcessError):
                manifest_script.publish_manifest(self.repo, self.tag, self.pubspec, self.output, phase="linux")
        self.assertEqual(gh.call_count, 2)
        gh.assert_called_with("release", "upload", self.tag, str(self.output), f"--repo={self.repo}", "--clobber")
        self.assertEqual(json.loads(self.payloads["release.json"]), base)

    def test_cli_exposes_attach_linux_archive_and_upload_linux_phase(self):
        arguments = ("--repo", self.repo, "--tag", self.tag, "--pubspec", str(self.pubspec))
        archive = self.artifacts / self.linux_name
        with patch.object(manifest_script.sys, "stdout"), patch.object(manifest_script.sys, "stderr"):
            with patch.object(manifest_script.sys, "argv", [str(SCRIPT), "attach-linux", *arguments, "--archive", str(archive)]), \
                    patch.object(manifest_script, "attach_linux") as attach:
                manifest_script.main()
            attach.assert_called_once_with(self.repo, self.tag, str(self.pubspec), str(archive))
            with patch.object(manifest_script.sys, "argv", [str(SCRIPT), "upload", *arguments, "--phase", "linux", "--output", str(self.output)]), \
                    patch.object(manifest_script, "publish_manifest") as publish:
                manifest_script.main()
            publish.assert_called_once_with(self.repo, self.tag, str(self.pubspec), str(self.output), phase="linux")


if __name__ == "__main__":
    unittest.main()
