"""Windows installer regressions: fake build tools and inspect the native protocol.

Never compile Flutter, launch the app, install anything, or terminate processes.
"""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PWSH = shutil.which("pwsh")


def section(source, name):
    match = re.search(rf"(?ms)^\[{name}\]\n(.*?)(?=^\[|\Z)", source)
    if match is None:
        raise AssertionError(f"Missing [{name}] section")
    return match.group(1)


@unittest.skipUnless(PWSH, "PowerShell 7 is required")
class BuildWindowsTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="kira-build-windows-test-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        scripts = self.root / "scripts"
        scripts.mkdir()
        for name in ("build_windows.ps1", "common.ps1"):
            shutil.copyfile(ROOT / "scripts" / name, scripts / name)
        (self.root / "pubspec.yaml").write_text(
            "name: kira\nversion: 1.7.11+702\n", encoding="utf-8")
        compiler = self.root / "compiler"
        compiler.mkdir()
        (compiler / "Languages").mkdir()
        self.languages = compiler / "Languages"
        (compiler / "fake-iscc.ps1").write_text(r'''
param([string]$IssPath)
$source = Get-Content -LiteralPath $IssPath -Raw
Set-Content -LiteralPath "$PSScriptRoot/../compiled.iss" -Value $source -Encoding utf8
if ($env:KIRA_FAKE_ISCC -eq 'fail') {
    $global:LASTEXITCODE = 29
    return
}
if ($source -notmatch '(?m)^OutputDir=(.+)$') { throw 'Missing OutputDir' }
$output = $Matches[1].Trim()
if ($source -notmatch '(?m)^OutputBaseFilename=(.+)$') { throw 'Missing name' }
Set-Content -LiteralPath (Join-Path $output ($Matches[1].Trim() + '.exe')) -Value 'fake setup'
$global:LASTEXITCODE = 0
''', encoding="utf-8")
        self.launcher = self.root / "launch.ps1"
        self.launcher.write_text(r'''
$ErrorActionPreference = 'Stop'
$global:LASTEXITCODE = 0
function global:Get-Command {
    param($Name, $ErrorAction)
    if ($Name -ne 'iscc.exe') { throw 'Unexpected command lookup' }
    if ($env:KIRA_FAKE_ISCC -eq 'missing') { return }
    [pscustomobject]@{ Source = "$PSScriptRoot/compiler/fake-iscc.ps1" }
}
function global:Start-Process { throw 'Must not launch anything' }
function global:Stop-Process { throw 'Must not terminate anything' }
function global:flutter {
    Set-Content -LiteralPath "$PSScriptRoot/flutter-args.txt" -Value ($args -join '|')
    if ($env:KIRA_FAKE_FLUTTER -eq 'fail') {
        $global:LASTEXITCODE = 23
        return
    }
    $directory = Join-Path (Get-Location) 'build/windows/x64/runner/Release'
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $directory 'kira.exe') -Value 'fake app'
    $global:LASTEXITCODE = 0
}
& "$PSScriptRoot/scripts/build_windows.ps1"
exit $LASTEXITCODE
''', encoding="utf-8")

    def run_build(self, *, flutter="success", iscc="success"):
        env = os.environ.copy()
        env.pop("COPY_AUTH_KEY", None)
        env.update(CI="true", KIRA_FAKE_FLUTTER=flutter, KIRA_FAKE_ISCC=iscc)
        return subprocess.run(
            [PWSH, "-NoProfile", "-File", str(self.launcher)], cwd=ROOT, env=env,
            text=True, encoding="utf-8", errors="replace", capture_output=True,
            timeout=30)

    def generated(self):
        result = self.run_build()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((self.root / "flutter-args.txt").read_text().strip(),
                         "build|windows|--release")
        self.assertTrue((self.root / "build/windows/installer/"
                         "kira-v1.7.11-702-windows-x64-setup.exe").is_file())
        return (self.root / "compiled.iss").read_text(encoding="utf-8-sig")

    def test_preserves_existing_app_identity_default_directory_and_scope_override(self):
        setup = section(self.generated(), "Setup")
        for line in (
            "AppId={{8C5A1F2E-7E4B-4F3A-9A1D-KIRA-COMIC-READER}}",
            "DefaultDirName={autopf}\\{#MyAppName}",
            "PrivilegesRequired=lowest",
            "PrivilegesRequiredOverridesAllowed=dialog",
            "ArchitecturesInstallIn64BitMode=x64compatible",
        ):
            self.assertIn(line, setup)

    def test_silent_update_relaunches_with_install_directory_as_working_directory(self):
        source = self.generated()
        run = section(source, "Run")
        self.assertIn('Filename: "{app}\\{#MyAppExeName}"', run)
        self.assertIn('WorkingDir: "{app}"', run)
        self.assertIn("Flags: nowait postinstall runasoriginaluser", run)
        self.assertNotIn("skipifsilent", run)
        self.assertNotIn("ShouldLaunchApplication", source)
        # Inno treats every line starting '[' as a section, even within [Code].
        self.assertNotRegex(section(source, "Code"), r"(?m)^\s*\[")
        setup = section(source, "Setup")
        self.assertIn("CloseApplications=yes", setup)
        self.assertIn("RestartApplications=yes", setup)
        self.assertIn("CloseApplicationsFilter={#MyAppExeName}", setup)

    def test_uninstall_only_offers_comic_cleanup_and_defaults_to_keep(self):
        source = self.generated()
        uninstall = source.split("procedure CurUninstallStepChanged", 1)[1]
        self.assertNotRegex(source, r"(?i)anime|动漫")
        self.assertIn("SuppressibleMsgBox", uninstall)
        self.assertIn("MB_YESNO or MB_DEFBUTTON2, IDNO", uninstall)
        self.assertEqual(uninstall.count("DelTree("), 1)
        self.assertIn("if DirExists(ComicDir) then DelTree(ComicDir", uninstall)
        self.assertIn("if CurUninstallStep = usPostUninstall", uninstall)

    def test_installer_has_no_redundant_pid_wait_protocol(self):
        source = self.generated()
        for text in ('InitializeSetup', 'KIRAUPDATEPID', 'KIRAUPDATECREATED',
                     'OpenProcess@', 'WaitForSingleObject@', 'ShouldLaunchApplication'):
            self.assertNotIn(text, source)
        self.assertIn('procedure CurUninstallStepChanged', section(source, 'Code'))

    def test_optional_chinese_language_file(self):
        source = self.generated()
        self.assertNotIn('Name: "chinesesimplified"', section(source, "Languages"))
        (self.languages / "ChineseSimplified.isl").write_text("fixture", encoding="utf-8")
        source = self.generated()
        self.assertIn('Name: "chinesesimplified"', section(source, "Languages"))

    def test_flutter_failure_is_propagated_without_compiling_installer(self):
        result = self.run_build(flutter="fail")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("exit code: 23", result.stdout + result.stderr)
        self.assertFalse((self.root / "compiled.iss").exists())

    def test_iscc_failure_is_propagated_without_setup_artifact(self):
        result = self.run_build(iscc="fail")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("exit code: 29", result.stdout + result.stderr)
        self.assertFalse((self.root / "build/windows/installer/"
                          "kira-v1.7.11-702-windows-x64-setup.exe").exists())

    def test_missing_iscc_fails_before_flutter(self):
        result = self.run_build(iscc="missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ISCC.exe", result.stdout + result.stderr)
        self.assertFalse((self.root / "flutter-args.txt").exists())


class NativeWindowsInstallProtocolTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        runner = ROOT / "windows/runner"
        cls.native = (runner / "windows_installer.cpp").read_text(encoding="utf-8")
        cls.window = (runner / "flutter_window.cpp").read_text(encoding="utf-8")
        cls.main = (runner / "main.cpp").read_text(encoding="utf-8")
        cls.utils = (runner / "utils.cpp").read_text(encoding="utf-8")
        cls.cmake = (runner / "CMakeLists.txt").read_text(encoding="utf-8")

    def test_channel_name_method_arguments_and_void_result(self):
        for text in ('"io.github.caolib.kira/install_windows"',
                     'call.method_name() != "installWindows"',
                     'flutter::EncodableValue("path")',
                     "std::get_if<flutter::EncodableMap>", "std::get_if<std::string>",
                     "result->NotImplemented();", "result->Success();"):
            self.assertIn(text, self.native)
        self.assertIn("IsAbsolutePath(path)", self.native)
        self.assertIn("MB_ERR_INVALID_CHARS", self.native)
        self.assertIn("GetFileAttributesW(path.c_str())", self.native)
        self.assertIn("FILE_ATTRIBUTE_DIRECTORY", self.native)

    def test_only_successful_inno_launch_is_acknowledged_without_closing_app(self):
        launch = self.native.index('if (!ShellExecuteExW(&execute))')
        failure, success = self.native[launch:].split('installer_process = std::shared_ptr<void>', 1)
        self.assertIn('ReplyWindowsError(*result, GetLastError()', failure)
        self.assertIn('return;', failure)
        self.assertNotIn('result->Success', failure)
        self.assertIn('result->Success();', success)
        for text in ('execute.hwnd = window', 'execute.lpVerb = L"open"',
                     'SEE_MASK_FLAG_NO_UI', 'SEE_MASK_NOCLOSEPROCESS'):
            self.assertIn(text, self.native)
        self.assertNotRegex(self.native, r'TerminateProcess|ExitProcess|taskkill|PostMessageW|WaitFor')

    def test_exited_or_cancelled_installer_permits_retry_without_blocking_wait(self):
        check = self.native.split('if (installer_process)', 1)[1].split('std::wstring path;', 1)[0]
        self.assertIn('GetExitCodeProcess(installer_process.get(), &exit_code)', check)
        self.assertIn('exit_code == STILL_ACTIVE', check)
        self.assertIn('ERROR_BUSY', check)
        self.assertIn('installer_process.reset();', check)
        self.assertNotIn('installation_started', self.native)
        self.assertIn('if (handle != nullptr) CloseHandle(handle);', self.native)

    def test_exact_scope_registry_match_not_elevation_or_directory_guess(self):
        for text in ("HKEY_CURRENT_USER", "HKEY_LOCAL_MACHINE", "KEY_WOW64_64KEY",
                     "KEY_WOW64_32KEY", 'L"InstallLocation"',
                     "GetFinalPathNameByHandleW", "CompareStringOrdinal",
                     "ERROR_DUP_NAME", "ERROR_NOT_FOUND",
                     "candidate_all_users != all_users", 'L"/ALLUSERS"',
                     'L"/CURRENTUSER"', "GetExecutableDirectory(error)",
                     "ShellExecuteExW(&execute)"):
            self.assertIn(text, self.native)
        self.assertIn("{8C5A1F2E-7E4B-4F3A-9A1D-KIRA-COMIC-READER}}_is1", self.native)
        self.assertNotRegex(self.native, r"TokenElevation|IsUserAnAdmin|FOLDERID_ProgramFiles")
        self.assertIn('L" /DIR=\\\"" + directory + L"\\\""', self.native)

    def test_registry_key_matches_effective_historical_inno_app_id(self):
        script = (ROOT / 'scripts/build_windows.ps1').read_text(encoding='utf-8')
        encoded_id = re.search(r'(?m)^AppId=(.+)$', script).group(1)
        # Only opening '{{' is escaped by Inno. Both closing braces are literal.
        effective_id = encoded_id.replace('{{', '{')
        native_key = re.search(r'L"(\{[^"\n]+_is1)"', self.native).group(1)
        self.assertEqual(native_key, effective_id + '_is1')
        self.assertTrue(native_key.endswith('}}_is1'))
        self.assertNotEqual(native_key, effective_id[:-1] + '_is1')

    def test_native_delegates_installation_and_restart_to_inno(self):
        for flag in ('/SILENT', '/SUPPRESSMSGBOXES', '/SP-', '/NORESTART',
                     '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'):
            self.assertIn(flag, self.native)
        for text in ('/KIRAUPDATEPID', '/KIRAUPDATECREATED', 'GetProcessTimes',
                     'PowerShell', 'LaunchWindowsUpdateSupervisor', 'Sleep('):
            self.assertNotIn(text, self.native.replace('PowerShell or separate elevated helper', ''))
        self.assertNotIn('/VERYSILENT', self.native)

    def test_channel_lifetime_and_executable_relative_data(self):
        self.assertIn("CreateWindowsInstallChannel(", self.window)
        self.assertIn("flutter_controller_->engine()->messenger(), GetHandle()", self.window)
        destruction = self.window.split("void FlutterWindow::OnDestroy()", 1)[1]
        self.assertLess(destruction.index("windows_install_channel_.reset();"),
                        destruction.index("flutter_controller_ = nullptr;"))
        self.assertIn(r'flutter::DartProject project(executable_directory + L"\\data")', self.main)
        self.assertNotIn('project(L"data")', self.main)
        self.assertIn("GetModuleFileNameW(nullptr", self.utils)
        self.assertNotIn("GetCurrentDirectory", self.utils)

    def test_native_source_and_required_libraries_keep_strict_msvc_settings(self):
        self.assertIn('"windows_installer.cpp"', self.cmake)
        self.assertNotIn('"windows_update_helper.cpp"', self.cmake)
        self.assertIn('"shell32.lib"', self.cmake)
        self.assertIn('"advapi32.lib"', self.cmake)
        self.assertIn("apply_standard_settings(${BINARY_NAME})", self.cmake)
        self.assertNotRegex(self.cmake, r"/WX-|/W[0-3](?:\s|\")|/wd")


if __name__ == "__main__":
    unittest.main()
