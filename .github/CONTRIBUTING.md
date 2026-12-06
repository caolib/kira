# 贡献指南

感谢关注并参与 kira 的开发。参与本项目讨论与协作即表示同意遵守项目的[行为准则](CODE_OF_CONDUCT.md)。

## 基本流程

1. **检索或发起讨论**：编写代码前，请先检索已有 [Issues](https://github.com/caolib/kira/issues)。若存在相同或相关的议题，请在原 Issue 下补充讨论；若尚无记录，请按模板新建 Issue 说明问题背景或功能设想，待与维护者确认方案后再开始实现。
2. **安全问题分流**：若发现潜在的安全漏洞，请勿通过公开 Issue 或 Pull Request 提交，参阅[安全策略](SECURITY.md)通过私密渠道上报。
3. **聚焦单一议题**：每个 Pull Request 应仅服务于所关联的 Issue，不混入无关重构、全局格式化或非必要的依赖变动。

## 维护范围与限制

以下改动超出项目维护边界，原则上不予合并：

- **业务域范围**：本项目仅维护**漫画（拷贝漫画、热辣漫画）**与**轻小说**两个业务域，不接受恢复已移除的动漫功能，亦不接受接入其他无关第三方内容源。
- **目标平台边界**：**Android** 与 **Windows** 为正式维护平台；**iOS** 为尽力维护（不保证所有功能均正常可用）；其他平台（如 macOS、Linux）可能提供安装包，但不纳入维护范围且不保证正常使用。请勿在 `pubspec.yaml` 中添加 `platforms:` 限制键，亦请勿引入破坏既有构建流程的非必要原生依赖。
- **锁文件与版本信息**：除非议题本身明确涉及依赖升级，否则不得改写 `pubspec.lock`；普通 Pull Request 请勿手动修改 `pubspec.yaml` 中的版本号/构建号或 `docs/CHANGELOG.md`。
- **未经讨论的大规模改动**：未在 Issue 中事先达成共识的新功能、交互重排或架构级重构。

## 开发环境配置

### 环境要求

- **Flutter SDK**：版本以仓库根目录 [`.flutter-version`](../.flutter-version) 为准（已包含对应版本的 Dart SDK）。
- **Android**：JDK 17 与 Android SDK。
- **Windows**：Visual Studio（勾选「使用 C++ 的桌面开发」工作负载）。
- **iOS（尽力维护）**：macOS、Xcode 与 CocoaPods；构建配置与验收边界见[平台构建说明](../docs/platform-build.md#ios)。

### 获取代码与安装依赖

```sh
git clone https://github.com/caolib/kira.git
cd kira
flutter pub get --enforce-lockfile
```

依赖源固定为官方 `pub.dev`，请勿设置 `PUB_HOSTED_URL`。安装依赖时须携带 `--enforce-lockfile` 参数，避免直接运行 `flutter pub get` 重新解析依赖并改写锁文件。

### 调试运行

Android 首次运行或执行 `flutter clean` 后，因启动入口通过 `<activity-alias>` 声明，需先执行一次 Debug 构建，再启动调试：

```sh
flutter build apk --debug
flutter run -d <设备ID>
```

Windows、Android 与 iOS 构建配置及常见编译问题排查详见[平台构建说明](../docs/platform-build.md)。

## 开发规范

- **代码风格**：使用 2 空格缩进；仅对本次修改的 Dart 文件执行格式化，不对未改动文件做批量重排。
- **本地化（l10n）**：不得硬编码用户可见的界面文案。新增或调整文案时，须同步更新 `lib/l10n/app_zh.arb`（简体中文模板）与 `lib/l10n/app_zh_Hant.arb`（繁体中文镜像），核对占位符一致后执行 `flutter gen-l10n`，并将生成文件一并纳入提交。
- **代码生成**：若修改了使用 `json_serializable` 注解的模型类，需运行 `dart run build_runner build` 更新对应的 `.g.dart` 文件。
- **异常处理与敏感信息**：禁止使用空 `catch` 吞没异常；提交前请检查代码、测试数据、日志及截图，确保不包含签名材料（如 `key.properties`、keystore）、账号凭据、Cookie、令牌或代理密钥。

## 提交与验证

提交 Pull Request 前，请在仓库根目录完成以下检查：

```sh
dart format <本次改动的 Dart 文件路径>
flutter analyze --no-pub
flutter test --no-pub
git diff --exit-code -- pubspec.lock
```

- **静态分析与测试**：`flutter analyze --no-pub` 须无 error 与 warning，`flutter test --no-pub` 须全部通过。可在非平台原生层验证的功能或缺陷修复，应按 `lib/` 目录结构在 `test/` 下补充对应的 `*_test.dart` 用例。
- **标题与提交规范**：提交信息与 Pull Request 标题采用 `<emoji> <type>: <中文摘要>` 格式，例如 `✨ feat: 阅读器支持双页并排阅读`、`🐛 fix: 修复登录过期提示缺失`。
- **填写模板**：按 [Pull Request 模板](PULL_REQUEST_TEMPLATE.md) 完整填写关联 Issue、改动前后说明、测试验证结果、本地化状态；涉及界面变更时，请提供相同设备、主题与示例内容下的改动前后对比截图。
