# Platform Build Notes

Windows / Android / iOS / Linux 构建配置、故障排查与验收边界。`CLAUDE.md` 只保留指针与硬性禁令；构建或平台配置变更前先读本文。

## 手动全量 Flutter 测试

- 在 GitHub Actions 选择 **Full Flutter Tests → Run workflow**，选择分支后手动运行；入口为 `.github/workflows/flutter-tests.yml`，不随推送触发，也不构建或发布安装包。同一分支再次触发会取消前一次未完成的运行。
- 使用 Ubuntu 24.04 x64，复用 `.github/actions/setup-flutter/action.yml` 的 SDK/依赖缓存、`.flutter-version` 与严格锁定依赖；按 Runner 可用 CPU 数并行跑完整 `test/`，不开覆盖率、不启动模拟器。具体耗时以 Actions 实测为准。
- 结果摘要记录源码提交与测试状态；完整文本日志与 JSON 报告保留 14 天，测试失败仍上传报告并使任务失败。
- 全量通过不代表所有平台通过：单元/Widget 测试通常模拟原生插件，不验证 Android、Windows、iOS 的原生编译、系统权限或实际渲染，也不运行 `integration_test/`。发布可让各平台共享同一源码 SHA、同一 SDK 与依赖锁的全量测试结果，但各平台仍须构建与必要烟测；不同提交的成功结果不可复用。
- 发布前先提交并推送最终代码、版本与日志，在本入口测试该提交；全量通过后再给同一 SHA 打标签发布。测试后若增加提交，须重跑。发布 workflow 不执行或核验全量测试，漏跑不会自动阻止发布；iOS 仍保留静态分析、脚本校验、模拟器烟测和原生构建。

本入口的配置与 shell 失败传播可在仓库根目录验证：

```sh
python -I -m unittest discover -s test/scripts -p 'flutter_tests_workflow_test.py' -v
```

## Windows

`windows/CMakeLists.txt` passes `/utf-8` to MSVC and silences the STL1011 experimental-coroutine assertion. Do not remove either: on non-UTF-8 system locales (Chinese code page 936) MSVC reads sources using the system code page, so UTF-8 bytes in third-party plugin sources raise C4819 — which `APPLY_STANDARD_SETTINGS`' `/WX` promotes to a hard error (`connectivity_plus` fails this way); STL1011 comes from `flutter_inappwebview_windows` and `permission_handler_windows` still using `<experimental/coroutine>` under MSVC 14.51+.

If `ephemeral/cpp_client_wrapper/*.cc` are reported missing (C1083), the Windows engine artifacts extracted incompletely: run `flutter clean` then `flutter precache --windows`.

Do not add media/video dependencies for Windows debugging: the player stack is gone, `pubspec.lock` has no `media_kit` entry, and nothing in `lib/` references it. A residual `C1041` PDB-lock error after `rm -rf build/windows/x64` is a transient MSVC parallel-compile race — just retry the build.

### Windows 更新验收

- `scripts/build_windows.ps1` 保持历史 AppId、安装目录与权限覆盖。原生桥通过 `ShellExecuteExW(open)` 启动 Inno，传主窗口、当前安装模式和目录；Inno 自己处理必要 UAC、关闭与安装，完成后由 `[Run]` 的 `runasoriginaluser` 重启。客户端不主动退出、不等待安装完成；安装器退出后允许重试。
- 更新不依赖 PowerShell 或额外 helper；安装登记键保留历史 AppId 展开后的双右括号。没有匹配登记的副本不猜安装模式，要求手动安装。
- 原生变更必须重新构建；热重载无法加载该桥。测试使用较低语义版本的安装包，先安装到已登记目录再从快捷方式运行。直接运行 `build/windows/x64/runner/Release/kira.exe` 没有匹配安装登记，只能检查 / 下载，不能完整验证原地更新。
- 依次验收普通用户安装与全局安装：当前设备单包卡片、镜像下载进度、SHA-256 失败、切离关于页后稍后 / 安装、UAC 取消、等待旧进程退出、Setup 进度、安装后唯一实例及普通用户权限、窗口位置与账号 / 阅读数据保留。验收使用本地新版脚本构建包，不修改已有 Release，也不要求旧版 `1.7.11` 的静默安装自动重启。
- `test/scripts/build_windows_test.py` 仅做静态 / 模拟构建测试，不运行真实安装器，不能替代真实 Windows / Inno 编译与上述交互验收。

## Android

`android/app/src/main/kotlin/io/github/caolib/kira/MainActivity.kt` 的 `allowDisplayCutout` 在启动、进入与退出阅读器时统一使用 `SHORT_EDGES`，避免横屏刘海侧（左/右随方向变化）出现系统黑边。不要在退出阅读器时恢复 `DEFAULT`；背景延伸与内容避让分开处理，`lib/routing/main_shell.dart` 的 `MainShell.build` 在 Scaffold 内消费水平安全区，保留各页面原有顶部/底部处理。验收需覆盖左右横屏和从漫画/小说阅读器返回；原生窗口改动必须重新构建安装，热重载不生效。

`scripts/build_apk.ps1` 与 `scripts/common.ps1` 的 JVM 枚举/清理仅用于非 CI 的 Windows 宿主；Ubuntu Actions 不可调用 Windows 专用 `Get-CimInstance`。正式版标签不可变：`.github/workflows/release.yml` 手动续发时仍检出目标标签的应用代码、版本和日志，仅从 `github.workflow_sha` 覆盖这两个构建脚本，并在任务摘要记录两份源码 SHA；标签推送构建不覆盖脚本。

`scripts/*.ps1` are UTF-8 **without BOM** and contain Chinese text. Windows PowerShell 5.1 (`powershell.exe`) parses them with the system ANSI codepage (GBK on zh-CN), producing mojibake and parser errors like `TerminatorExpectedAtEndOfString`. Run them with **PowerShell 7** (`pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/build_apk.ps1`), which defaults to UTF-8. Adding a UTF-8 BOM to the scripts would fix 5.1 too.

After `flutter clean`, `flutter run -d <android>` fails with `package identifier or launch activity not found`. **Run `flutter build apk --debug` once first**, then `flutter run` works again.

Why: the launcher entry lives in `<activity-alias>` (`LauncherDefault` / `LauncherAlt1` / `LauncherInk`, required by the switchable-logo feature) and `MainActivity` itself carries no LAUNCHER intent-filter. When a built APK exists Flutter reads it via `aapt dump badging`, which resolves aliases correctly; with no APK it falls back to parsing the source manifest, and `flutter_tools/lib/src/android/application_package.dart` only iterates `<activity>` — it does not recognise `<activity-alias>`.

Do **not** "fix" this by giving `MainActivity` a LAUNCHER intent-filter: that adds a second launcher icon and breaks logo switching. Disabling `MainActivity` is also wrong — an alias whose `targetActivity` is disabled stops working.

`MainActivity.setAppIcon` 只切换桌面入口，不主动结束进程。Android 12+ 用 `MainActivity.syncSplashTheme` 设置下次系统启动屏，不能在 `activity-alias` 上单独指定主题。旧 Android、iOS 和 Windows 在偏好加载后用 `lib/main.dart` 的 `StartupLogo` 显示当前图标，不为此延时；iOS 的系统 LaunchScreen 仍为静态背景。Windows 只更新运行中的窗口图标，不改写安装包和快捷方式。验收时分别检查三款图标的冷启动、深浅色与漫绘切回默认后的恢复。

## iOS

### 工具链与原生启动

- 正式版手动续发仍从不可变标签构建应用；仅从 workflow 提交单独读取 `scripts/ios_simulator.py`，不覆盖应用快照。产物附带应用与模拟器脚本各自的提交 SHA，启动烟测照常执行。
- Flutter 以 `.flutter-version` 为准；独立 Actions 使用 macOS 15 与 Xcode 26.3。Windows 只能跑 Dart/Widget 与脚本测试，不能代替 Xcode 编译或 iPhone 验收。
- 最低 iOS **14.0**，统一于 `ios/Podfile`、Runner/RunnerTests 和 Project 的三种配置。锁定的 `file_picker_darwin` 要求 14，不通过降低插件声明绕过。
- 项目在 `pubspec.yaml` 的 `flutter.config` 关闭 SwiftPM，使用 CocoaPods；Debug/Release/Profile 各自引用对应 Pods xcconfig，再引用 Generated 配置。首次 macOS 构建生成 `ios/Podfile.lock` 并保存为诊断 artifact；将真实生成的锁纳入版本控制后，后续构建按 deployment 模式检查，不在 Windows 伪造锁文件。
- 保留 `ios/Runner/AppDelegate.swift` 的 `FlutterImplicitEngineDelegate` 与 `ios/Runner/SceneDelegate.swift` 的 UIScene 集成，插件在隐式引擎初始化时注册。`flutter_foreground_task` 即使仅 Android 在 Dart 使用，也会注册 iOS 原生插件：其 BGTask 早注册必须在真正 `application(_:didFinishLaunchingWithOptions:)` 返回之前执行；与 plist 的 permitted identifier 和 `fetch` 配置一起维护。这不代表 iOS 支持持续后台下载。
- Bundle ID 为 `io.github.caolib.kira`。主图标与备用图标都需编译入包，发布 PNG 不带 alpha。`app_icon` 通道校验索引、平台切换能力与 UIKit 错误，不手改生成插件注册器。
- `ios/Runner/PrivacyInfo.xcprivacy` 声明应用实际使用的 UserDefaults（CA92.1）与沙盒文件时间戳（C617.1）。照片仅请求 add-only；局域网说明用于本地代理/服务，ATS 仅放行 local networking。清单存在不等于已通过 App Store 隐私审核。

### 发布入口与产物

- 非 beta 正式标签触发 `.github/workflows/release.yml`：与 Android、Windows 一起发布未签名 IPA，纳入正式 Release 的 `release.json`；不更新 `ios-build`。
- Beta 标签或手动运行 `build-ci.yml` 时，Android 发布到 `CI`，iOS 发布到固定预发布 `ios-build`，两个任务独立。也可手动运行 `build-ios.yml` 单独发布 iOS Beta，`note` 为可选说明。`ios-build` 同版本附件覆盖、不同版本保留，全部上传成功后才更新说明。
- 所有 iOS 发布复用 `build-ios-package.yml`。全量 Flutter 测试按上方手动入口在发布前独立完成，发布 workflow 不执行或核验；iOS 模拟器 `integration_test/ios_startup_test.dart`、静态分析、脚本校验、真机 Release 构建与 IPA 校验仍必须通过，不能跳过。模拟器烟测使用实际插件和生产启动入口验证首帧，不代替重签后的真机验收。
- 真机构建明确使用 `lib/main.dart`。当前 Flutter 的 `flutter build ipa --no-codesign` 只生成 xcarchive，不导出 IPA；`scripts/package_ios.py` 在 macOS 将完整 app 放入 `Payload/Runner.app` 后封包，检查 device iOS arm64、版本、资源和解包结构，并生成 SHA-256。
- 产物名为 `kira-<pubspec完整版本>-ios-unsigned.ipa`，同时保存 Actions artifact。iOS bundle 使用数字短版本和构建号；模拟器测试临时规范化 pubspec 版本后精确恢复，恢复失败阻止发布。
- 无 Apple 证书签名的 IPA **不能直接安装**，需使用者自行重签/侧载；不接入 TestFlight。linker 的纯 ad-hoc 签名不等于 Apple 身份签名，不可把模拟器 app 或 xcarchive 改名后当 IPA 发布。
- `COPY_AUTH_KEY` 仍是业务编译配置，不是 Apple 签名证书。日志上传须脱敏原值及编码后的 define，不上传 `Generated.xcconfig`；模拟器诊断在引入生产密钥前保存。

### 功能与验收边界

- iOS 两类下载固定使用私有目录，仅保证前台下载与持久队列重启续传；容器路径变化后，漫画通过 `lib/utils/downloaded_file_path.dart` 的 `DownloadedFilePath.resolve` 在当前下载目录内重定位，小说按当前根目录和相对路径读取。系统挂起、强杀期间不保证下载或定时备份运行；回前台重新触发备份调度检查。
- 阅读器保留触摸翻页、常亮与安全区，不展示 Android 音量拦截或 Monet 设置。WebP 保存先转 PNG，普通图片保存系统照片库而非命名相册；iPad 分享传有效 popover 锚点。
- 注册 `kira` URL scheme，使用 Flutter/GoRouter 默认深链处理。HTTPS 落地页是否直接拉起应用还取决于网站；未配置 AASA/Associated Domains，不承诺 Universal Links。
- EPUB 系统打开需分别验收冷启动和后台唤醒：Android 文件管理器传入带读取授权的 `application/epub+zip` 文档，iOS「文件」传入 EPUB URL。另用测试文件检查链接授权跨冷启动，以及仅在勾选后删除原件；平台插件模拟测试不替代该验收。
- EPUB 原书排版需在 Android 和 iOS 实际 WebView 上验收：断网打开本地 CSS、字体和图片，检查固定页横竖屏适配、RTL 翻页与缩放拖动、混合卷在 Kira 与原书视图之间双向切页、目录跳转以及按页或按段续读。Dart 侧的 WebView 接口模拟不验证系统 WebView 的渲染与手势。
- iOS 保留检查更新、更新卡片、红点、检查频率与镜像设置：稳定版读取最新正式版的 `release.json`，缺失或协议不可解析时才回退 GitHub `releases/latest`；beta 检查固定 `ios-build`（`releases/tags/ios-build`）。更新判断与卡片列表仅接受 `.ipa`，排除 APK 和校验文件，并提供手动下载；不显示自动下载并安装的「更新」按钮，下载后自行重签安装。Android beta 仍检查 `CI`，自动安装行为不变。

首轮交付前至少检查 Actions 默认测试路径；重签后依次验收：冷启动和离线重启、COPY/WebView 登录、首次照片允许/拒绝与 WebP 保存、iPad 分享、图标切换、漫画/小说下载暂停续传、阅读位置恢复和 `kira://open/comic/...` 深链。模拟器新系统的通过不能代替 iOS 14 真机验证。

## Linux（实验性）

- Linux x86_64 构建由 `.github/workflows/build-linux.yml` 提供，使用 Ubuntu 24.04 Runner；Flutter 版本以应用快照的 `.flutter-version` 为准，依赖使用 `pubspec.lock` 严格锁定，可选注入 `COPY_AUTH_KEY`。
- 正式版由 `.github/workflows/release.yml` 调用 Linux 构建，并通过独立的 `append-linux` job 追加 tar.gz 到同一 GitHub Release、更新 `release.json`。Linux 构建或追加失败不阻塞 Android、Windows、iOS 发布，也不撤回已发布的包；iOS 与 Linux 追加 job 共用并发组，串行更新清单。
- 也可单独在 Actions 手动运行 Linux 工作流：留空 `tag_name` 时构建选中的提交，填写 `vX.Y.Z` 时补建已有正式标签。独立运行只保存 Actions Artifact，不修改 Release；要补发正式版附件，手动运行正式发布工作流并指定目标标签。
- 标签须与 `pubspec.yaml` 版本一致，比较时忽略 `+构建号`。历史标签须已有 Linux 工程、`.flutter-version` 与 Flutter 构建配置；缺少这些配置时正式续发跳过 Linux。应用代码与依赖保持标签快照，包装/校验工具取不可变的工作流提交，两份源码 SHA 记录在任务摘要中。
- 产物名为 `kira-<pubspec完整版本>-linux-x64.tar.gz`，包含完整 Flutter Linux bundle。Actions Artifact（`linux-x64`，保留 30 天）另附 `SHA256SUMS` 和 `source-commit.txt`；正式 Release 仅上传 tar.gz，校验值进入 `release.json`。
- `scripts/package_linux.py` 的 `package` / `verify_release` 检查版本、SHA-256、源码 SHA、可执行入口、必要动态库与 Flutter 资源；追加前按构件 ID 下载并重新验证，不解压或执行下载包。续发不覆盖已发布的 Linux 安装包。
- 解压后运行 `./kira`，无需安装 Flutter SDK；须保留完整的 `lib/` 和 `data/` 目录。仍需发行版提供兼容的 GTK、glibc 等运行时依赖，不保证所有发行版、显示后端及平台插件的兼容性；在线听书依赖 GStreamer 运行时及插件（如 `gstreamer1.0-plugins-base`、`gstreamer1.0-plugins-good`）。构建机需安装 `libgstreamer1.0-dev` 与 `libgstreamer-plugins-base1.0-dev` 供 audioplayers Linux 插件编译。
- PR #41 贡献者报告已在 Arch Linux / Niri / Wayland 环境验证启动、缩放、登录、漫画及轻小说等核心功能；Niri 1.5 倍缩放下 XWayland 内容偏小，原生 Wayland 正常。该报告不代替后续版本的构建与运行验收。

### 可选无窗口装饰模式

Linux 端默认保留 GTK Runner 原有的窗口装饰行为。对于 Niri 等由窗口管理器负责窗口操作的桌面环境，可以通过环境变量主动请求无装饰窗口：

```bash
KIRA_NO_CSD=1 ./kira
```

仅在 `KIRA_NO_CSD` 的值为 `1` 时启用，未设置或使用其他值时均保留原有行为。

启用后，Linux Runner 不再创建自定义 GTK HeaderBar，并通过 `gtk_window_set_decorated()` 请求关闭窗口装饰。窗口装饰的最终表现取决于 GTK 后端和窗口管理器；使用者需要确保能够通过桌面环境提供的快捷键等方式操作和关闭窗口。

如需恢复默认窗口装饰，取消该环境变量并重新启动应用即可。

## macOS（实验性）

- macOS 通用二进制（arm64 + x86_64）DMG 由 `.github/workflows/build-macos.yml` 在 `macos-15` Runner 构建，Flutter 版本以 `.flutter-version` 为准，依赖严格锁定，可选注入 `COPY_AUTH_KEY`。
- 正式版由 `.github/workflows/release.yml` 在标签快照包含 `macos/Podfile` 时独立触发 `build-macos` 与 `publish-macos`，将 `kira-<pubspec完整版本>-macos-universal.dmg` 追加到同一 Release 并单调更新 `release.json`（`platform: "macos"`, `arch: "universal"`），不阻塞其他平台发布。
- 最低系统版本为 **macOS 11.0**（由 `gal` 2.3.3 的 podspec 决定），统一于 `macos/Podfile` 与 `macos/Runner.xcodeproj/project.pbxproj`；Bundle ID 为 `io.github.caolib.kira`。
- `macos/Runner/Release.entitlements` 与 `DebugProfile.entitlements` 关闭 App Sandbox（非 App Store 直接分发）并声明网络客户端与用户文件读写权限，以支持联网、文件选择、持久化自定义下载目录、系统字体扫描与 Finder 打开下载目录。
- 产物未经 Apple Developer ID 签名与公证，用户首次打开需在系统「隐私与安全性」中放行或移除隔离属性；应用内更新仅支持检查与手动下载 DMG。
- 尚未实现的 macOS 原生能力：双击系统 `.epub` 直接拉起导入（仅支持应用内导入/链接）、阅读器亮度/音量键与 Monet 动态取色。
