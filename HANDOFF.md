# 应用审查修复交接 · 2026-12-28

**第三批（04、05）与第四批（06、15、16）已验证，改动留在原工作区，未提交、未推送。下一会话从第五批开始。**

先执行 `git status --short --branch`，读 `CLAUDE.md` 和 `docs/app-review-2026-12-28.md` 对应编号。交接时 `main` 指向 `e402823`，领先 `origin/main` 两个提交：第一批 01、13、14（`ae8bd4d`），第二批 02、03（`e402823`）。保留未提交改动和用户原有的未跟踪审查文档；没有提交或推送授权。

## 本批已改文件

- `lib/pages/local_comics_page.dart`：`LocalComicDetailPage` 全选只取当前组，切组清空选择，通知按组过滤；确认前固定章节 ID，避免重复删除。
- `lib/widgets/local_content_list_page.dart`：`LocalContentListPage` 在弹窗前固定作品 ID，确认和执行共用快照，操作期间锁定选择与重复提交。按最终清单统计结果，仅保留仍在库的目标供重试。
- `lib/pages/local_novels_page.dart`：`_deleteNovels` 逐本处理，单本失败继续后续项，保留原始异常和堆栈，向用户显示首个错误原因。
- `lib/l10n/app_zh.arb`、`lib/l10n/app_zh_Hant.arb` 与生成的 `lib/l10n/app_localizations.dart`、`lib/l10n/app_localizations_zh.dart`：新增 `localDeleteResult`。
- `test/pages/local_comics_page_test.dart`、`test/pages/local_novels_page_test.dart`、`test/widgets/local_content_list_page_test.dart`：新增 6 个回归用例。漫画确认删除默认组 2 章后，重建管理器读取番外全部 3 章的元数据与图片文件，并验证阅读路由；小说覆盖连续通知、失败后继续与重试；列表覆盖确认期间变更、重复提交和取消。

## 验证

- 改生产代码前新增用例 5 失败、1 通过，复现 `ConcurrentModificationError: Concurrent modification during iteration: _Set len:1` 和确认期间删除对象从 `{a,b}` 缩为 `{b}`。Windows 下带 `|` 的 `--name` 正则被批处理拆开，改为按文件跑。
- 改后 `flutter test --no-pub test/pages/local_comics_page_test.dart test/pages/local_novels_page_test.dart test/widgets/local_content_list_page_test.dart test/pages/local_bookshelf_page_test.dart test/pages/download_center_page_test.dart --reporter compact`：51 项全部通过。
- `flutter gen-l10n`、本批手写 Dart 文件格式化、`flutter analyze --no-pub`、`git diff --check`、`git diff --exit-code -- pubspec.lock` 均通过。Git 提示 `test/widgets/local_content_list_page_test.dart` 下次触碰会将 LF 转为 CRLF。
- 仅用隔离临时目录、模拟管理器和内存偏好，未访问真实下载库或原件。未跑全量测试、未冷启动或做真机验收。

## 第四批（06、15、16）已完成

- `lib/routing/main_shell_parts/main_shell_badges.dart`：免责声明改为由 `AlertDialog.scrollable` 统一滚动，正文、勾选项、同意/拒绝操作在横屏、矮窗口和大字号下均可触达。
- `lib/routing/main_shell.dart`：胶囊导航改用实际约束计算间距与图标尺寸，覆盖 320/360/400 宽、1.0/1.35/1.5 倍字号、悬浮/固定模式与自定义顺序；绕开 `google_nav_bar` 克隆 tab 时丢失 `semanticLabel` 的问题，保留 GNav 胶囊视觉并提供本地化名称、按钮角色、选中状态。
- `test/routing/main_shell_test.dart`：新增免责声明横竖屏/大字号同意与拒绝退出、导航窄屏适配和最终语义树回归用例。
- 验证：上述主壳、浮动导航、焦点测试共 35 项全部通过；`flutter analyze --no-pub`、`dart format`、`git diff --check` 与锁文件未变检查通过。未跑全量测试、未冷启动或做真机/读屏人工验收。

## 下一步

每个会话聚焦一个能独立验证的子任务，尽量 18–80 轮。接近 60–75 轮或上下文较大时，完成当前验证后更新本文件，提醒用户新开会话。批次顺序以此为准，不按审查原文第六节粗分批。先补失败用例再修，按项目规则验证；全量测试、冷启动均需用户明确同意。

1. **第五批 07、08、09、10**：先按审查原文和现有夹具补失败用例，再逐项修复并验证。
2. **第六批 11、12**：关注下载调度与暂停/恢复行为，保持与前批隔离验证。
3. 后续：第七批 17、18；第八批按审查原文第五节和已有测试评估共用逻辑复用。
