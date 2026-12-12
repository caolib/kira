import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[2]
# Use the resolved path so Windows cannot select System32's WSL launcher instead.
BASH = shutil.which("bash")


class FlutterTestsWorkflowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # BaseLoader preserves GitHub's `on` key and expression strings.
        cls.workflow = yaml.load(
            (ROOT / ".github/workflows/flutter-tests.yml").read_text(encoding="utf-8"),
            Loader=yaml.BaseLoader,
        )
        cls.job = cls.workflow["jobs"]["test"]

    def step(self, name):
        matches = [step for step in self.job["steps"] if step.get("name") == name]
        self.assertEqual(len(matches), 1, name)
        return matches[0]

    def test_only_manual_dispatch_is_enabled(self):
        self.assertEqual(set(self.workflow["on"]), {"workflow_dispatch"})
        self.assertEqual(self.workflow["permissions"], {"contents": "read"})
        self.assertEqual(self.workflow["concurrency"], {
            "group": "flutter-tests-${{ github.ref }}",
            "cancel-in-progress": "true",
        })
        self.assertEqual(set(self.workflow["jobs"]), {"test"})
        self.assertEqual(self.job["runs-on"], "ubuntu-24.04")
        self.assertEqual(self.job["strategy"], {
            "fail-fast": "false",
            "matrix": {"shard": ["1", "2", "3", "4"]},
        })

    def test_source_is_immutable_and_setup_is_shared(self):
        checkout = self.job["steps"][0]
        self.assertEqual(checkout["uses"], "actions/checkout@v6")
        self.assertEqual(checkout["with"], {
            "ref": "${{ github.sha }}",
            "persist-credentials": "false",
        })
        setup = self.step("Set up Flutter and locked dependencies")
        self.assertEqual(setup["uses"], "./.github/actions/setup-flutter")
        self.assertIs(self.job["steps"][1], setup)

    def test_full_suite_is_sharded_without_filters_or_coverage(self):
        tests = self.step("Full Flutter tests")
        self.assertEqual(tests["id"], "tests")
        self.assertNotIn("if", tests)
        self.assertEqual(tests["env"], {
            "SHARD_INDEX": "${{ matrix.shard }}",
            "SHARD_TOTAL": "4",
        })
        self.assertEqual(self.job["timeout-minutes"], "60")
        self.assertEqual(tests["timeout-minutes"], "45")
        self.assertIn("flutter test --no-pub --concurrency \"$(nproc)\" --reporter expanded", tests["run"])
        self.assertIn('"${shard_files[@]}"', tests["run"])
        for step in self.job["steps"]:
            self.assertNotIn("continue-on-error", step)
        self.assertNotIn("continue-on-error", self.job)

    def test_reports_are_retained_even_after_failure(self):
        upload = self.step("Retain test reports")
        self.assertEqual(upload["if"], "${{ always() }}")
        self.assertEqual(upload["uses"], "actions/upload-artifact@v6")
        self.assertEqual(upload["with"], {
            "name": "flutter-tests-${{ github.run_id }}-${{ github.run_attempt }}-shard-${{ matrix.shard }}",
            "path": "artifacts/flutter-tests/",
            "retention-days": "14",
            "if-no-files-found": "warn",
        })

    def test_summary_identifies_source_and_verification_boundary(self):
        summary = self.step("Test status summary")
        self.assertEqual(summary["if"], "${{ always() }}")
        self.assertEqual(summary["env"], {
            "SOURCE_SHA": "${{ github.sha }}",
            "SHARD_INDEX": "${{ matrix.shard }}",
            "SHARD_TOTAL": "4",
            "TEST_OUTCOME": "${{ steps.tests.outcome }}",
        })
        self.assertIn('"$SOURCE_SHA"', summary["run"])
        self.assertIn('"$TEST_OUTCOME"', summary["run"])
        self.assertIn('>> "$GITHUB_STEP_SUMMARY"', summary["run"])
        self.assertIn("not device integration tests or native platform builds", summary["run"])

    @unittest.skipUnless(BASH, "Bash is required for shell contracts")
    def test_shell_steps_parse(self):
        self.assertEqual(self.workflow["defaults"]["run"]["shell"], "bash")
        for step in self.job["steps"]:
            if "run" in step:
                with self.subTest(step=step["name"]):
                    result = subprocess.run(
                        [BASH, "-n"], input=step["run"], text=True,
                        capture_output=True, encoding="utf-8", check=False,
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(BASH, "Bash is required for shell contracts")
    def test_sharding_partitions_all_files_and_preserves_exit_code(self):
        script = self.step("Full Flutter tests")["run"]
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            test_dir = root / "test" / "sub"
            test_dir.mkdir(parents=True)
            expected = {
                "test/a_test.dart": "x" * 100,
                "test/b_test.dart": "x" * 50,
                "test/sub/c_test.dart": "x" * 30,
                "test/sub/d_test.dart": "x" * 10,
                "test/sub/e_test.dart": "x" * 5,
            }
            for rel, content in expected.items():
                (root / rel).write_text(content, encoding="utf-8")
            (root / "test/helper.dart").write_text("// helper", encoding="utf-8")

            seen = []
            for shard in range(1, 5):
                stub = (
                    f"export SHARD_INDEX={shard} SHARD_TOTAL=4\n"
                    "nproc() { printf '4\\n'; }\n"
                    "flutter() { printf '%s\\n' \"$@\"; return 0; }\n"
                )
                result = subprocess.run(
                    [BASH, "-c", stub + script], cwd=directory, text=True,
                    capture_output=True, encoding="utf-8", check=False,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                log = root / f"artifacts/flutter-tests/flutter-tests-shard-{shard}.log"
                shard_files = [
                    line for line in log.read_text(encoding="utf-8").splitlines()
                    if line.endswith("_test.dart")
                ]
                self.assertTrue(shard_files, f"shard {shard} had no files")
                seen.extend(shard_files)

            self.assertEqual(sorted(seen), sorted(expected.keys()))

        for exit_code in (0, 23):
            with self.subTest(exit_code=exit_code), tempfile.TemporaryDirectory() as directory:
                (Path(directory) / "test").mkdir()
                (Path(directory) / "test/only_test.dart").write_text("void main() {}", encoding="utf-8")
                stub = (
                    "export SHARD_INDEX=1 SHARD_TOTAL=1\n"
                    "nproc() { printf '4\\n'; }\n"
                    f"flutter() {{ printf 'stub test output\\n'; return {exit_code}; }}\n"
                )
                result = subprocess.run(
                    [BASH, "-c", stub + script], cwd=directory, text=True,
                    capture_output=True, encoding="utf-8", check=False,
                )
                self.assertEqual(result.returncode, exit_code, result.stderr)
                log = Path(directory) / "artifacts/flutter-tests/flutter-tests-shard-1.log"
                self.assertEqual(log.read_text(encoding="utf-8"), "stub test output\n")


if __name__ == "__main__":
    unittest.main()
