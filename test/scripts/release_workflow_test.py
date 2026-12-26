import shlex
import unittest
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[2]
TAG_REF = "refs/tags/${{ env.RELEASE_TAG }}"
MANUAL_ONLY = "${{ github.event_name == 'workflow_dispatch' }}"
TOOLS_DIRECTORY = ".release-build-tools"
TOOLS_FILES = ["scripts/build_apk.ps1", "scripts/common.ps1"]
MANIFEST_TOOLS_DIRECTORY = ".release-manifest-tools"
MANIFEST_SCRIPT = "scripts/generate_release_manifest.py"
MANIFEST_TEST = "test/scripts/generate_release_manifest_test.py"
MANIFEST_TOOLS_STEP = "Checkout workflow release manifest tools"


class ReleaseWorkflowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # BaseLoader preserves GitHub's `on` key and expression strings.
        cls.workflow = yaml.load(
            (ROOT / ".github/workflows/release.yml").read_text(encoding="utf-8"),
            Loader=yaml.BaseLoader,
        )
        cls.jobs = cls.workflow["jobs"]

    def step(self, job, name):
        matches = [step for step in self.jobs[job]["steps"] if step.get("name") == name]
        self.assertEqual(len(matches), 1, name)
        return matches[0]

    def test_release_triggers_do_not_add_a_mutable_tools_ref_input(self):
        self.assertEqual(set(self.workflow["on"]), {"push", "workflow_dispatch"})
        self.assertEqual(self.workflow["on"]["push"]["tags"], ["v*", "!v*-beta*"])
        self.assertEqual(set(self.workflow["on"]["workflow_dispatch"]["inputs"]), {"tag_name"})
        self.assertEqual(
            self.workflow["env"]["RELEASE_TAG"],
            "${{ github.event.inputs.tag_name || github.ref_name }}",
        )
        self.assertEqual(self.workflow["concurrency"]["cancel-in-progress"], "false")

    def test_android_retains_three_abis_and_tag_based_build_command(self):
        job = self.jobs["build-android"]
        self.assertEqual(job["runs-on"], "ubuntu-latest")
        self.assertEqual(job["strategy"]["fail-fast"], "false")
        self.assertEqual(job["strategy"]["matrix"]["include"], [
            {"target-platform": "android-arm", "abi": "armeabi-v7a"},
            {"target-platform": "android-arm64", "abi": "arm64-v8a"},
            {"target-platform": "android-x64", "abi": "x86_64"},
        ])
        build = self.step("build-android", "Build APK")
        self.assertEqual(build["shell"], "pwsh")
        self.assertEqual(
            build["run"],
            "scripts/build_apk.ps1 -TargetPlatform ${{ matrix.target-platform }} -Abi ${{ matrix.abi }}",
        )

    def test_every_application_and_release_checkout_stays_on_the_tag(self):
        self.assertEqual(set(self.jobs), {
            "release-target", "build-android", "build-windows", "build-ios", "build-linux", "build-macos",
            "publish-android", "publish-windows", "publish-ios", "publish-linux", "publish-macos",
            "sync-ci-release",
        })
        self.assertEqual(self.jobs["build-ios"]["with"], {
            "source_ref": "${{ needs.release-target.outputs.source_sha }}",
            "tools_ref": "${{ github.workflow_sha }}",
        })
        target = self.jobs["release-target"]
        self.assertEqual(target["outputs"]["source_sha"], "${{ steps.capabilities.outputs.source_sha }}")
        self.assertIn('"$(git rev-parse HEAD)"', target["steps"][1]["run"])
        auxiliary = []
        for name, job in self.jobs.items():
            if name in {"build-ios", "build-linux", "build-macos"}:
                continue
            checkouts = [step for step in job["steps"] if step.get("uses", "").startswith("actions/checkout@")]
            primary = [step for step in checkouts if not step.get("with", {}).get("path")]
            with self.subTest(job=name):
                self.assertEqual(len(primary), 1)
                self.assertEqual(primary[0]["with"]["ref"], TAG_REF)
                self.assertNotIn("if", primary[0])
                self.assertIs(job["steps"][0], primary[0])
            auxiliary.extend((name, step) for step in checkouts if step not in primary)
        self.assertEqual(dict(auxiliary), {
            "build-android": self.step("build-android", "Checkout workflow build tools for manual recovery"),
            "publish-android": self.step("publish-android", MANIFEST_TOOLS_STEP),
            "publish-windows": self.step("publish-windows", MANIFEST_TOOLS_STEP),
            "publish-ios": self.step("publish-ios", MANIFEST_TOOLS_STEP),
            "publish-linux": self.step("publish-linux", MANIFEST_TOOLS_STEP),
            "publish-macos": self.step("publish-macos", MANIFEST_TOOLS_STEP),
        })
        self.assertEqual(len(auxiliary), 6)

    def test_auxiliary_checkout_is_manual_and_uses_immutable_workflow_sha(self):
        checkout = self.step("build-android", "Checkout workflow build tools for manual recovery")
        self.assertEqual(checkout["if"], MANUAL_ONLY)
        self.assertEqual(checkout["with"], {
            "ref": "${{ github.workflow_sha }}",
            "path": TOOLS_DIRECTORY,
            "persist-credentials": "false",
            "sparse-checkout": "\n".join(TOOLS_FILES) + "\n",
            "sparse-checkout-cone-mode": "false",
        })

    def test_manual_overlay_copies_only_the_two_build_scripts_before_build(self):
        overlay = self.step("build-android", "Apply manual recovery build tools")
        self.assertEqual(overlay["if"], MANUAL_ONLY)
        self.assertEqual(overlay["shell"], "bash")
        commands = [shlex.split(line) for line in overlay["run"].splitlines() if line.strip()]
        self.assertEqual(commands, [
            ["set", "-euo", "pipefail"],
            *[["cp", "--", f"{TOOLS_DIRECTORY}/{path}", path] for path in TOOLS_FILES],
        ])
        steps = self.jobs["build-android"]["steps"]
        checkout = self.step("build-android", "Checkout workflow build tools for manual recovery")
        build = self.step("build-android", "Build APK")
        self.assertLess(steps.index(checkout), steps.index(overlay))
        self.assertLess(steps.index(overlay), steps.index(build))

    def test_summary_records_actual_source_and_tools_commits_for_both_events(self):
        summary = self.step("build-android", "Record Android build sources")
        self.assertNotIn("if", summary)
        self.assertEqual(summary["shell"], "bash")
        script = summary["run"]
        for fragment in (
            'source_sha="$(git rev-parse HEAD)"',
            'tools_sha="$source_sha"',
            'if [[ "$GITHUB_EVENT_NAME" == \'workflow_dispatch\' ]]; then',
            'tools_sha="$(git -C .release-build-tools rev-parse HEAD)"',
            "Release tag snapshot (no overlay)",
            "Manual recovery: workflow commit; only scripts/build_apk.ps1 and scripts/common.ps1 overlaid",
            '"$RELEASE_TAG"', '"$source_sha"', '"$tools_sha"',
            '>> "$GITHUB_STEP_SUMMARY"',
        ):
            self.assertIn(fragment, script)
        steps = self.jobs["build-android"]["steps"]
        self.assertLess(steps.index(self.step("build-android", "Apply manual recovery build tools")), steps.index(summary))
        self.assertLess(steps.index(summary), steps.index(self.step("build-android", "Build APK")))

    def test_only_ios_jobs_require_ios_capability(self):
        target = self.jobs["release-target"]
        self.assertEqual(target["outputs"]["build_ios"], "${{ steps.capabilities.outputs.build_ios }}")
        capability = target["steps"][1]["run"]
        self.assertIn("[ -f .github/workflows/build-ios-package.yml ]", capability)
        self.assertIn('elif [ "$GITHUB_EVENT_NAME" = workflow_dispatch ]; then', capability)
        self.assertIn("printf 'build_ios=false", capability)
        self.assertIn("exit 1", capability)

        ios = self.jobs["build-ios"]
        self.assertEqual(ios["uses"], "./.github/workflows/build-ios-package.yml")
        self.assertEqual(ios["permissions"], {"contents": "read"})
        self.assertEqual(ios["needs"], "release-target")
        self.assertEqual(ios["if"], "${{ needs.release-target.outputs.build_ios == 'true' }}")

        publish = self.jobs["publish-ios"]
        self.assertEqual(publish["needs"], ["release-target", "build-ios"])
        self.assertEqual(publish["if"], "${{ success() && needs.release-target.outputs.build_ios == 'true' }}")
        for name, job in self.jobs.items():
            with self.subTest(job=name):
                self.assertNotIn("continue-on-error", job)
                for step in job.get("steps", []):
                    self.assertNotIn("continue-on-error", step)
                    if name in {"publish-android", "publish-windows", "publish-ios", "publish-linux", "publish-macos", "sync-ci-release"}:
                        self.assertNotIn("if", step)

    def test_manifest_tools_are_pinned_to_the_workflow_and_tested(self):
        tag_files = {
            "publish-android": ["docs/CHANGELOG.md", "pubspec.yaml"],
            "publish-windows": ["docs/CHANGELOG.md", "pubspec.yaml"],
            "publish-ios": ["docs/CHANGELOG.md", "pubspec.yaml"],
        }
        extra_tools = {
            "publish-ios": "scripts/package_ios.py\ntest/scripts/ios_test_support.py\n"
                           "test/scripts/package_ios_test.py\n",
        }
        for name, files in tag_files.items():
            with self.subTest(job=name):
                job = self.jobs[name]
                source = job["steps"][0]["with"]
                self.assertEqual(source["sparse-checkout"].splitlines(), files)
                self.assertEqual(source["persist-credentials"], "false")
                checkout = self.step(name, MANIFEST_TOOLS_STEP)
                self.assertEqual(checkout["with"], {
                    "ref": "${{ github.workflow_sha }}",
                    "path": MANIFEST_TOOLS_DIRECTORY,
                    "persist-credentials": "false",
                    "sparse-checkout": f"{MANIFEST_SCRIPT}\n{MANIFEST_TEST}\n" + extra_tools.get(name, ""),
                    "sparse-checkout-cone-mode": "false",
                })
                self.assertIs(job["steps"][1], checkout)
                tests = self.step(name, "Test release manifest generator")
                self.assertIs(job["steps"][2], tests)
                patterns = [Path(MANIFEST_TEST).name]
                if name == "publish-ios":
                    patterns.append("package_ios_test.py")
                self.assertEqual([shlex.split(line) for line in tests["run"].splitlines()], [
                    ["python3", "-I", "-m", "unittest", "discover",
                     "-s", f"{MANIFEST_TOOLS_DIRECTORY}/test/scripts", "-p", pattern]
                    for pattern in patterns
                ])
                self.assertEqual(job["permissions"], {"contents": "write"})

    def assert_manifest_step(self, job, name, operation, options=(), inputs=()):
        step = self.step(job, name)
        self.assertEqual(step["env"], {"GITHUB_TOKEN": "${{ secrets.GITHUB_TOKEN }}"})
        self.assertEqual(shlex.split(step["run"].replace("\\\n", " ")), [
            "python3", "-I", f"{MANIFEST_TOOLS_DIRECTORY}/{MANIFEST_SCRIPT}", operation, *options,
            "--repo", "$GITHUB_REPOSITORY", "--tag", "$RELEASE_TAG", "--pubspec", "pubspec.yaml", *inputs,
        ])

    def test_every_platform_publishes_independently_and_ci_sync_only_waits_for_android(self):
        android = self.jobs["publish-android"]
        windows = self.jobs["publish-windows"]
        self.assertEqual(android["needs"], ["release-target", "build-android"])
        self.assertNotIn("if", android)
        self.assertEqual([step["name"] for step in android["steps"][3:]], [
            "Download Android APKs", "Publish Android APKs and update release.json",
        ])
        self.assertEqual(self.step("publish-android", "Download Android APKs")["with"], {
            "pattern": "apk-*", "path": "artifacts/", "merge-multiple": "true",
        })
        self.assert_manifest_step(
            "publish-android", "Publish Android APKs and update release.json", "publish",
            ("--platform", "android"), ("--artifacts", "artifacts/", "--notes", "docs/CHANGELOG.md"),
        )

        self.assertEqual(windows["needs"], ["release-target", "build-windows"])
        self.assertNotIn("if", windows)
        self.assertEqual([step["name"] for step in windows["steps"][3:]], [
            "Download Windows installer", "Publish Windows installer and update release.json",
        ])
        self.assertEqual(self.step("publish-windows", "Download Windows installer")["with"], {
            "name": "windows-installer", "path": "artifacts/",
        })
        self.assert_manifest_step(
            "publish-windows", "Publish Windows installer and update release.json", "publish",
            ("--platform", "windows"), ("--artifacts", "artifacts/", "--notes", "docs/CHANGELOG.md"),
        )

        self.assertEqual(self.jobs["sync-ci-release"]["needs"], "publish-android")
        self.assertNotIn("if", self.jobs["sync-ci-release"])
        self.assertEqual(self.jobs["sync-ci-release"]["steps"][0]["with"]["sparse-checkout"].splitlines(), [
            "docs/CHANGELOG.md", "scripts/sync_release_to_ci.sh",
        ])
        self.assertEqual(self.step("build-windows", "Build installer")["run"], "scripts/build_windows.ps1")

    def test_ios_publish_verifies_the_sealed_artifact_before_upload(self):
        gate = "Require passing iOS verification and sealed artifact ID"
        download = "Download sealed iOS IPA and checksum"
        verify = "Verify the iOS IPA before adding it to the release"
        publish = "Publish verified IPA and update release.json"
        self.assertEqual([step["name"] for step in self.jobs["publish-ios"]["steps"][3:]], [
            gate, download, verify, publish,
        ])
        test_gate = self.step("publish-ios", gate)
        self.assertEqual(test_gate["env"], {
            "VERIFY_ANALYSIS": "${{ needs.build-ios.outputs.analysis }}",
            "VERIFY_SCRIPTS": "${{ needs.build-ios.outputs.scripts }}",
            "IPA_ID": "${{ needs.build-ios.outputs.artifact_id }}",
        })
        self.assertEqual(test_gate["run"], 'test "$VERIFY_ANALYSIS" = success && '
                         'test "$VERIFY_SCRIPTS" = success && test -n "$IPA_ID"')
        self.assertEqual(self.step("publish-ios", download)["with"], {
            "artifact-ids": "${{ needs.build-ios.outputs.artifact_id }}",
            "path": "ios-artifact/", "merge-multiple": "true",
        })
        self.assertEqual(shlex.split(self.step("publish-ios", verify)["run"]), [
            "python3", "-I", f"{MANIFEST_TOOLS_DIRECTORY}/scripts/package_ios.py", "verify-release",
            "--artifact-dir", "ios-artifact/", "--pubspec", "pubspec.yaml",
        ])
        self.assert_manifest_step(
            "publish-ios", publish, "publish", ("--platform", "ios"),
            ("--artifacts", "ios-artifact/", "--notes", "docs/CHANGELOG.md"),
        )

    def test_linux_build_is_independent_and_uses_the_immutable_application_sha(self):
        target = self.jobs["release-target"]
        self.assertEqual(target["outputs"]["build_linux"], "${{ steps.capabilities.outputs.build_linux }}")
        self.assertEqual(target["steps"][0]["with"]["sparse-checkout"].splitlines(), [
            ".github/workflows/build-ios-package.yml", ".github/actions/setup-flutter/action.yml",
            ".flutter-version", "linux/CMakeLists.txt", "macos/Podfile",
        ])
        capability = target["steps"][1]["run"]
        self.assertIn("[ -f linux/CMakeLists.txt ]", capability)
        self.assertIn("[ -f .flutter-version ]", capability)
        self.assertIn("[ -f .github/actions/setup-flutter/action.yml ]", capability)
        self.assertIn("printf 'build_linux=false", capability)
        job = self.jobs["build-linux"]
        self.assertEqual(job["needs"], "release-target")
        self.assertEqual(job["if"], "${{ needs.release-target.outputs.build_linux == 'true' }}")
        self.assertEqual(job["uses"], "./.github/workflows/build-linux.yml")
        self.assertEqual(job["permissions"], {"contents": "read"})
        self.assertEqual(job["with"], {
            "source_ref": "${{ needs.release-target.outputs.source_sha }}",
            "tag_name": "${{ github.event.inputs.tag_name || github.ref_name }}",
        })
        for name in ("publish-android", "publish-windows", "build-ios", "publish-ios", "sync-ci-release"):
            self.assertNotIn("build-linux", self.jobs[name].get("needs", []))
            self.assertNotIn("publish-linux", self.jobs[name].get("needs", []))

    def test_all_platform_publish_jobs_serialize_without_cross_dependencies(self):
        expected_concurrency = {
            "group": "release-assets-${{ github.event.inputs.tag_name || github.ref_name }}",
            "cancel-in-progress": "false",
        }
        publish_jobs = ("publish-android", "publish-windows", "publish-ios", "publish-linux", "publish-macos")
        for name in publish_jobs:
            job = self.jobs[name]
            with self.subTest(job=name):
                self.assertEqual(job["concurrency"], expected_concurrency)
                self.assertNotEqual(job["concurrency"]["group"], self.workflow["concurrency"]["group"])
                self.assertNotIn("continue-on-error", job)
                for other in publish_jobs:
                    self.assertNotIn(other, job["needs"])
        linux = self.jobs["publish-linux"]
        self.assertEqual(linux["needs"], ["release-target", "build-linux"])
        self.assertEqual(linux["if"], "${{ success() && needs.release-target.outputs.build_linux == 'true' }}")
        macos = self.jobs["publish-macos"]
        self.assertEqual(macos["needs"], ["release-target", "build-macos"])
        self.assertEqual(macos["if"], "${{ success() && needs.release-target.outputs.build_macos == 'true' }}")

    def test_linux_publish_uses_workflow_tools_and_verifies_the_sealed_artifact(self):
        job = self.jobs["publish-linux"]
        self.assertEqual(job["permissions"], {"contents": "write"})
        self.assertEqual(job["steps"][0]["with"]["sparse-checkout"].splitlines(), [
            "docs/CHANGELOG.md", "pubspec.yaml",
        ])
        checkout = self.step("publish-linux", MANIFEST_TOOLS_STEP)
        self.assertEqual(checkout["with"], {
            "ref": "${{ github.workflow_sha }}", "path": MANIFEST_TOOLS_DIRECTORY,
            "persist-credentials": "false", "sparse-checkout-cone-mode": "false",
            "sparse-checkout": f"{MANIFEST_SCRIPT}\n{MANIFEST_TEST}\n"
                               "scripts/package_linux.py\ntest/scripts/package_linux_test.py\n",
        })
        tests = self.step("publish-linux", "Test release manifest generator")["run"].splitlines()
        self.assertEqual(len(tests), 2)
        for line, filename in zip(tests, ("generate_release_manifest_test.py", "package_linux_test.py")):
            self.assertEqual(shlex.split(line), ["python3", "-I", "-m", "unittest", "discover",
                                               "-s", ".release-manifest-tools/test/scripts", "-p", filename])
        gate = self.step("publish-linux", "Require sealed Linux artifact ID")
        self.assertEqual(gate["run"], 'test -n "$LINUX_ID"')
        self.assertEqual(gate["env"], {"LINUX_ID": "${{ needs.build-linux.outputs.artifact_id }}"})
        download = self.step("publish-linux", "Download sealed Linux archive and provenance")
        self.assertEqual(download["with"], {
            "artifact-ids": "${{ needs.build-linux.outputs.artifact_id }}",
            "path": "linux-artifact/", "merge-multiple": "true",
        })
        verify = self.step("publish-linux", "Verify Linux archive before adding it to the release")
        self.assertEqual(verify["env"], {"SOURCE_SHA": "${{ needs.release-target.outputs.source_sha }}"})
        self.assertEqual(shlex.split(verify["run"].replace("\\\n", " ")), [
            "python3", "-I", ".release-manifest-tools/scripts/package_linux.py", "verify-release",
            "--artifact-dir", "linux-artifact/", "--pubspec", "pubspec.yaml",
            "--tag", "$RELEASE_TAG", "--source-sha", "$SOURCE_SHA",
        ])
        publish = "Publish verified Linux archive and update release.json"
        self.assert_manifest_step(
            "publish-linux", publish, "publish", ("--platform", "linux"),
            ("--artifacts", "linux-artifact/", "--notes", "docs/CHANGELOG.md"),
        )
        names = [step.get("name") for step in job["steps"]]
        self.assertLess(names.index(verify["name"]), names.index(publish))

    def test_reusable_linux_workflow_does_not_duplicate_release_tag_builds(self):
        workflow = yaml.load((ROOT / ".github/workflows/build-linux.yml").read_text(encoding="utf-8"),
                             Loader=yaml.BaseLoader)
        self.assertEqual(set(workflow["on"]), {"workflow_call", "workflow_dispatch"})
        self.assertEqual(workflow["permissions"], {"contents": "read"})
        self.assertEqual(set(workflow["on"]["workflow_dispatch"]["inputs"]), {"tag_name"})
        call = workflow["on"]["workflow_call"]
        self.assertEqual(set(call["inputs"]), {"source_ref", "tag_name"})
        self.assertEqual(call["outputs"]["artifact_id"]["value"], "${{ jobs.build-linux.outputs.artifact-id }}")
        job = workflow["jobs"]["build-linux"]
        self.assertEqual(job["runs-on"], "ubuntu-24.04")
        self.assertEqual(job["outputs"]["artifact-id"], "${{ steps.upload.outputs.artifact-id }}")
        steps = job["steps"]
        checkout = next(step for step in steps if step.get("uses", "").startswith("actions/checkout@"))
        self.assertEqual(checkout["with"]["ref"], "${{ inputs.source_ref || (inputs.tag_name && "
                         "format('refs/tags/{0}', inputs.tag_name)) || github.sha }}")
        self.assertEqual(checkout["with"]["persist-credentials"], "false")
        by_name = {step.get("name"): step for step in steps}
        tools = by_name["Checkout Linux package tools"]
        self.assertEqual(tools["with"]["ref"], "${{ github.workflow_sha }}")
        self.assertEqual(tools["with"]["sparse-checkout"].splitlines(),
                         ["scripts/package_linux.py", "test/scripts/package_linux_test.py"])
        self.assertEqual(by_name["Set up Flutter and locked dependencies"]["uses"], "./.github/actions/setup-flutter")
        deps = by_name["Install Linux build dependencies"]["run"]
        for package in ("libgstreamer1.0-dev", "libgstreamer-plugins-base1.0-dev"):
            self.assertIn(package, deps)
        build = by_name["Build Linux"]
        self.assertEqual(build["env"], {"COPY_AUTH_KEY": "${{ secrets.COPY_AUTH_KEY }}"})
        self.assertIn('${COPY_AUTH_KEY:+"--dart-define=COPY_AUTH_KEY=$COPY_AUTH_KEY"}', build["run"])
        package = by_name["Package Linux bundle"]["run"]
        for fragment in ("rm -rf -- dist", "package_linux.py package", "--source-sha", "--pubspec pubspec.yaml"):
            self.assertIn(fragment, package)
        upload = by_name["Upload Linux artifact"]
        self.assertEqual(upload["id"], "upload")
        self.assertEqual(upload["with"], {"name": "linux-x64", "path": "dist/",
                                          "if-no-files-found": "error", "retention-days": "30"})

    def test_macos_build_and_publish_are_independent_and_verified(self):
        target = self.jobs["release-target"]
        self.assertEqual(target["outputs"]["build_macos"], "${{ steps.capabilities.outputs.build_macos }}")
        capability = target["steps"][1]["run"]
        self.assertIn("[ -f macos/Podfile ]", capability)
        self.assertIn("printf 'build_macos=false", capability)
        build_job = self.jobs["build-macos"]
        self.assertEqual(build_job["needs"], "release-target")
        self.assertEqual(build_job["if"], "${{ needs.release-target.outputs.build_macos == 'true' }}")
        self.assertEqual(build_job["uses"], "./.github/workflows/build-macos.yml")
        self.assertEqual(build_job["permissions"], {"contents": "read"})
        self.assertEqual(build_job["with"], {
            "source_ref": "${{ needs.release-target.outputs.source_sha }}",
            "tag_name": "${{ github.event.inputs.tag_name || github.ref_name }}",
        })
        for name in ("publish-android", "publish-windows", "build-ios", "publish-ios", "build-linux", "publish-linux", "sync-ci-release"):
            self.assertNotIn("build-macos", self.jobs[name].get("needs", []))
            self.assertNotIn("publish-macos", self.jobs[name].get("needs", []))

        job = self.jobs["publish-macos"]
        self.assertEqual(job["permissions"], {"contents": "write"})
        checkout = self.step("publish-macos", MANIFEST_TOOLS_STEP)
        self.assertEqual(checkout["with"], {
            "ref": "${{ github.workflow_sha }}", "path": MANIFEST_TOOLS_DIRECTORY,
            "persist-credentials": "false", "sparse-checkout-cone-mode": "false",
            "sparse-checkout": f"{MANIFEST_SCRIPT}\n{MANIFEST_TEST}\n"
                               "scripts/package_macos.py\ntest/scripts/package_macos_test.py\n",
        })
        gate = self.step("publish-macos", "Require sealed macOS artifact ID")
        self.assertEqual(gate["run"], 'test -n "$MACOS_ID"')
        self.assertEqual(gate["env"], {"MACOS_ID": "${{ needs.build-macos.outputs.artifact_id }}"})
        download = self.step("publish-macos", "Download sealed macOS DMG and provenance")
        self.assertEqual(download["with"], {
            "artifact-ids": "${{ needs.build-macos.outputs.artifact_id }}",
            "path": "macos-artifact/", "merge-multiple": "true",
        })
        verify = self.step("publish-macos", "Verify macOS DMG before adding it to the release")
        self.assertEqual(verify["env"], {"SOURCE_SHA": "${{ needs.release-target.outputs.source_sha }}"})
        self.assertEqual(shlex.split(verify["run"].replace("\\\n", " ")), [
            "python3", "-I", ".release-manifest-tools/scripts/package_macos.py", "verify-release",
            "--artifact-dir", "macos-artifact/", "--pubspec", "pubspec.yaml",
            "--tag", "$RELEASE_TAG", "--source-sha", "$SOURCE_SHA",
        ])
        publish = "Publish verified macOS DMG and update release.json"
        self.assert_manifest_step(
            "publish-macos", publish, "publish", ("--platform", "macos"),
            ("--artifacts", "macos-artifact/", "--notes", "docs/CHANGELOG.md"),
        )

        workflow = yaml.load((ROOT / ".github/workflows/build-macos.yml").read_text(encoding="utf-8"),
                             Loader=yaml.BaseLoader)
        self.assertEqual(set(workflow["on"]), {"workflow_call", "workflow_dispatch"})
        self.assertEqual(workflow["permissions"], {"contents": "read"})
        call = workflow["on"]["workflow_call"]
        self.assertEqual(set(call["inputs"]), {"source_ref", "tag_name"})
        self.assertEqual(call["outputs"]["artifact_id"]["value"], "${{ jobs.build-macos.outputs.artifact-id }}")
        macos_job = workflow["jobs"]["build-macos"]
        self.assertEqual(macos_job["runs-on"], "macos-15")
        by_name = {step.get("name"): step for step in macos_job["steps"]}
        self.assertEqual(by_name["Set up Flutter and locked dependencies"]["uses"], "./.github/actions/setup-flutter")
        self.assertEqual(by_name["Build macOS"]["env"], {"COPY_AUTH_KEY": "${{ secrets.COPY_AUTH_KEY }}"})
        self.assertEqual(by_name["Upload macOS artifact"]["with"], {
            "name": "macos-universal", "path": "dist/",
            "if-no-files-found": "error", "retention-days": "30",
        })

    def test_beta_builds_ios_from_same_commit_independently_of_android(self):
        workflow = yaml.load(
            (ROOT / ".github/workflows/build-ci.yml").read_text(encoding="utf-8"), Loader=yaml.BaseLoader,
        )
        self.assertEqual(workflow["on"]["push"]["tags"], ["v*-beta*"])
        self.assertIn("workflow_dispatch", workflow["on"])
        ios = workflow["jobs"]["build-ios"]
        self.assertEqual(ios["uses"], "./.github/workflows/build-ios.yml")
        self.assertEqual(ios["with"], {"source_ref": "${{ github.sha }}", "note": "${{ inputs.note || '' }}"})
        self.assertEqual(ios["permissions"], {"contents": "write"})
        for job in (ios, workflow["jobs"]["build-android"]):
            self.assertNotIn("needs", job)
            self.assertNotIn("if", job)
            self.assertNotIn("continue-on-error", job)


if __name__ == "__main__":
    unittest.main()
