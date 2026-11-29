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


if __name__ == "__main__":
    unittest.main()
