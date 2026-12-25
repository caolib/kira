# 正式版发布清单

`.github/workflows/release.yml` 为 Android、Windows、iOS、Linux、macOS 各自提供独立的发布 job（`publish-android` / `publish-windows` / `publish-ios` / `publish-linux` / `publish-macos`），共用同一 job 级并发组串行读写 Release 与 `release.json`：最先完成构建的平台立即创建公开 Release 并上传初版清单，后续完成的平台追加各自安装包并单调扩展清单。任一平台失败或较慢均不阻塞其他平台发布。正式版应用内更新通过该清单判断版本及当前设备安装包；Beta 仍使用 GitHub Releases API。

## 访问入口

- 最新版：`https://github.com/caolib/kira/releases/latest/download/release.json`
- 指定版本：`https://github.com/caolib/kira/releases/download/<tag>/release.json`

每个正式 Release 保留独立附件，不批量回填历史版本，也不影响 beta、测试、独立 iOS 预发布和 `release-all.yaml` 全平台流程。最新入口跟随 GitHub 的 latest Release；如果 latest 是没有清单的历史版本或其他流程发布的版本，该入口会返回 404。

## 应用内检查与安装

- `lib/utils/app_update.dart` 的 `AppUpdateService.checkForUpdate`：正式版直接读取 latest 清单，不先请求 Releases API；开启更新镜像时依次尝试选中镜像、备用镜像、GitHub 直链，关闭时只请求直链。最终源返回 404、JSON 无法解析或协议不兼容才回退旧 API；连接错误、超时或 5xx 不降级，失败不推进检查频率计时。清单请求使用 `no-cache`，镜像服务仍可能延迟反映远端变化。
- `lib/utils/app_update_parts/release_manifest.dart` 的 `ReleaseManifest.parse` 校验 schema、版本/标签、时间、大小、SHA-256、文件名及官方仓库对应标签的下载地址；平台与架构直接读取字段，不猜文件名。正式版比较 `version`，忽略 `build_number`；优先精确匹配当前平台与架构，平台仅有一个包时允许回退该包，存在多个但无架构匹配时不任意选择。
- 正式版卡片只展示当前设备包及「更新 / 手动下载」，不列其他平台包；Release 页面入口保留。平台尚未发布时自动检查静默，手动检查提示暂无安装包。Android Beta 仍检查 `CI`，iOS Beta 检查 `ios-build`。
- Android APK / Windows Setup 下载后先检查大小及存在的 SHA-256，坏包删除并按已启用的候选源重试。旧 API 没有 digest 时只能检查大小，SHA-256 不能替代发布者签名或保证镜像清单本身可信。
- Windows 在关于页完成下载时直接启动安装器；已切走或应用不在前台时询问「稍后 / 立即安装」。选择稍后保留就绪包，重新操作前再次校验，不重复下载。安装后由新版应用下次启动清理已安装版本的缓存包。
- `windows/runner/windows_installer.cpp` 的 `CreateWindowsInstallChannel` 从历史 AppId 的安装登记精确继承当前目录和用户/全局安装模式，通过 `ShellExecuteExW` 的 `open` 启动 Inno Setup（`/SILENT /NORESTART /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS`），把主窗口传给 Shell。Inno 自己处理必要 UAC、关闭应用与安装；`scripts/build_windows.ps1` 的 `[Run]` 使用 `nowait postinstall runasoriginaluser` 重启应用。不依赖 PowerShell、额外 helper 或 PID 等待，客户端不主动退出、不等待安装结束。
- 无登记或目录不匹配的 ZIP / build 副本拒绝自动安装，保留手动入口。Shell 启动失败显示实际原因，不关闭应用；成功仅表示已交接安装器，不表示安装完成。安装器退出（包括 UAC 取消）后允许重试，不永久锁死安装状态。
- 不改既有 Release，也不再承诺线上旧版 `1.7.11` 安装包的静默重启或即时清理；验收使用新版脚本本地构建的安装包。Inno 与 Flutter 窗口的关闭、UAC 取消和原始用户重启须实机验证，脚本静态测试不能替代。

## 协议（schema_version = 1）

文件使用 UTF-8 JSON，安装包放在统一的 `assets` 数组中，不包含 `release.json` 自身、`.ipa.sha256`、`SHA256SUMS` 或 `source-commit.txt`。基础清单只有 Android/Windows，随后可以独立追加 iOS/Linux；schema_version 保持 1，消费者须按实际 `assets` 判断平台是否可用。

| 顶层字段 | 类型 | 含义 |
| --- | --- | --- |
| `schema_version` | int | 清单协议版本，当前为 1 |
| `version` | string | 指定标签快照内的应用版本，不含 `v` 与构建号 |
| `build_number` | int | 同一快照内 `pubspec.yaml` 的构建号 |
| `tag` | string | 正式 Release 标签，如 `v1.7.6` |
| `name` | string | 实际 Release 标题 |
| `published_at` | string | 实际发布时间，ISO 8601、固定 UTC+8，含 `+08:00` 偏移 |
| `release_url` | string | GitHub Release 页面完整 URL |
| `release_notes` | string | 实际 Release 的完整 Markdown 正文，保留换行 |
| `assets` | array | 本次正式发布的全部安装包 |

| 安装包字段 | 类型 | 含义 |
| --- | --- | --- |
| `name` | string | 完整资产文件名 |
| `platform` | string | `android`、`windows`、`ios`、`linux` 或 `macos` |
| `arch` | string | Android：`arm64-v8a` / `armeabi-v7a` / `x86_64`；Windows / Linux：`x64`；iOS：`arm64`；macOS：`universal` |
| `size` | int | 文件大小，单位为字节 |
| `download_url` | string | GitHub 原始完整下载直链，不内置第三方镜像 |
| `sha256` | string | 64 位小写十六进制 SHA-256，不含算法前缀 |

时间转换保留实际发布时刻，例如 `2026-11-07T20:30:00Z` 表示为 `2026-11-08T04:30:00+08:00`，不是生成清单时的本地时间。

安装包元信息以远端实际上传的资产为准。优先使用 GitHub 提供的 SHA-256 digest；旧资产没有 digest 时，下载到独立临时目录，核对大小并流式计算 SHA-256。重跑时不使用重新构建的本地包代替已发布包。

## 发布与重试

1. 标签推送与手动发布都从 `refs/tags/<tag>` 读取应用源码、版本与日志；清单脚本和对应测试来自不可变的 workflow 提交。手动续发可从同一 workflow 提交读取修复后的 `scripts/ios_simulator.py`，不改标签、不跳过烟测。创建 Release 时校验应用版本并使用 `--verify-tag`，不会自动创建缺失标签。
2. 三种 Android APK 和 Windows 安装包全部构建成功后，立即创建正式 Release、上传这四个包的 `release.json`，并将同一 arm64 APK 同步到 Android `CI`。iOS 构建与该路径并行，iOS 失败也不撤回这些包。
3. 发布前由发布者独立手动确认同一源码 SHA 的全量 Flutter 测试通过，发布 workflow 不执行或核验该测试。含 `build-ios-package.yml` 的标签在静态分析、脚本校验、iOS 模拟器烟测与 IPA/SHA-256 复验通过后，才把 `kira-<pubspec 完整版本>-ios-unsigned.ipa` 追加到同一个 Release，再更新清单。`.ipa.sha256` 留在 Actions artifact。无需另发版本，不更新固定 `ios-build` 预发布；没有 iOS 构建能力的历史标签仅走 Android/Windows 路径。
4. 标签快照有 Linux 工程、`.flutter-version` 与锁定依赖构建配置时，独立调用 `build-linux.yml`；归档经源码 SHA、SHA-256 与完整 bundle 检查后，`publish-linux` 将 `kira-<pubspec 完整版本>-linux-x64.tar.gz` 追加到同一 Release 并单调扩展 `release.json`。
5. 标签快照有 `macos/Podfile`、`.flutter-version` 与锁定依赖构建配置时，独立调用 `build-macos.yml`（`macos-15` Runner）；`scripts/package_macos.py` 校验 `.app` bundle 结构/版本后用 `hdiutil` 封装为 `kira-<pubspec 完整版本>-macos-universal.dmg`，经源码 SHA、SHA-256 与 UDIF 尾部校验后由 `publish-macos` 追加到同一 Release 并单调扩展 `release.json`。缺少 `macos/Podfile` 的历史标签跳过这一阶段。
6. 重试时复用已发布的安装包，不覆盖。各平台 `publish-*` job 共用独立于工作流并发组的 `release-assets-<tag>` 并发组，保证资产追加与清单读改写串行；允许任意先后顺序。只有现有清单的元信息及所有已有资产元信息完全相同、且新增项仅为未发布平台时，才替换为严格超集清单；其他差异报错。不删除或降级已发布平台。网络、认证和权限错误不当作 Release 不存在。

安装包公开与清单上传或更新之间可能有短暂间隔。消费者应按 `assets` 中实际出现的平台展示下载项：初版清单没有 iOS/Linux，某个平台验证并上传成功后才出现。SHA-256 校验不能替代签名验证；未签名 IPA 不能直接安装，需自行重签后侧载。

## 本地验证

所有命令在仓库根目录执行，仅模拟 GitHub 操作，不创建、修改或删除真实 Release：

```sh
python -I -m unittest discover -s test/scripts -p 'generate_release_manifest_test.py' -v
python -I -m unittest discover -s test/scripts -p 'package_linux_test.py' -v
python -I -m unittest discover -s test/scripts -p 'package_macos_test.py' -v
python -I -m unittest discover -s test/scripts -p 'release_workflow_test.py' -v
bash test/scripts/sync_release_to_ci_test.sh
```
