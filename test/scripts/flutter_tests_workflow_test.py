import shlex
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
        self.assertNotIn("strategy", self.job)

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

    def test_full_suite_is_parallel_without_filters_or_coverage(self):
        tests = self.step("Full Flutter tests")
        self.assertEqual(tests["id"], "tests")
        self.assertNotIn("if", tests)
        self.assertEqual(self.job["timeout-minutes"], "60")
        self.assertEqual(tests["timeout-minutes"], "45")
        self.assertEqual(tests["run"].splitlines()[:2], [
            "set -euo pipefail", "mkdir -p artifacts/flutter-tests",
        ])
        self.assertEqual(shlex.split(tests["run"].replace("\\\n", " ").splitlines()[2]), [
            "flutter", "test", "--no-pub", "--concurrency", "$(nproc)",
            "--reporter", "expanded", "--file-reporter",
            "json:artifacts/flutter-tests/results.json", "2>&1", "|", "tee",
            "artifacts/flutter-tests/flutter-tests.log",
        ])
        for step in self.job["steps"]:
            self.assertNotIn("continue-on-error", step)
        self.assertNotIn("continue-on-error", self.job)

    def test_reports_are_retained_even_after_failure(self):
        upload = self.step("Retain test reports")
        self.assertEqual(upload["if"], "${{ always() }}")
        self.assertEqual(upload["uses"], "actions/upload-artifact@v6")
        self.assertEqual(upload["with"], {
            "name": "flutter-tests-${{ github.run_id }}-${{ github.run_attempt }}",
            "path": "artifacts/flutter-tests/",
            "retention-days": "14",
            "if-no-files-found": "warn",
        })

    def test_summary_identifies_source_and_verification_boundary(self):
        summary = self.step("Test status summary")
        self.assertEqual(summary["if"], "${{ always() }}")
        self.assertEqual(summary["env"], {
            "SOURCE_SHA": "${{ github.sha }}",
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
    def test_flutter_exit_code_survives_log_pipeline(self):
        script = self.step("Full Flutter tests")["run"]
        for exit_code in (0, 23):
            with self.subTest(exit_code=exit_code), tempfile.TemporaryDirectory() as directory:
                stub = (
                    "nproc() { printf '4\\n'; }\n"
                    f"flutter() {{ printf 'stub test output\\n'; return {exit_code}; }}\n"
                )
                result = subprocess.run(
                    [BASH, "-c", stub + script], cwd=directory, text=True,
                    capture_output=True, encoding="utf-8", check=False,
                )
                self.assertEqual(result.returncode, exit_code, result.stderr)
                log = Path(directory) / "artifacts/flutter-tests/flutter-tests.log"
                self.assertEqual(log.read_text(encoding="utf-8"), "stub test output\n")


if __name__ == "__main__":
    unittest.main()
