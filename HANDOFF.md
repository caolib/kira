# 应用审查修复交接 · 2026-12-28

**审查编号 01–18 已处理，第一至八批已提交到本地 `main`，未推送。第九批三组异步请求修复均已完成并验证，仍在工作区，未提交、未推送。以本文件为准，临时交接中的「三个代理中断、尚未验证」已过期。**

先执行 `git status --short --branch`，读 `CLAUDE.md` 和 `docs/app-review-2026-12-28.md` 第五节。开始第九批时工作区干净，`main` 指向 `98c8e60`，领先 `origin/main` 六个提交。未经明确要求不提交或推送。

- 第一批 01、13、14 在 `ae8bd4d`，第二批 02、03 在 `e402823`，第三批 04、05 和第四批 06、15、16 在 `6db7451`。
- 第五批阅读定位、切组和在线目录在 `fed5340`；第七批搜索、漫画历史和第八批漫画书架分页在 `3f4db36`；第六批下载调度和第八批删除保护在 `98c8e60`。提交钩子将版本号从 `1.7.12+755` 递增至 `1.7.12+758`，`pubspec.lock` 未变。

## 第九批已改文件

- **在线轻小说历史**：`lib/pages/browse_history_page_parts/online_novel_history_tab.dart` 的 `_applyPage` 按原始条数推进，去重、空页及偏移未前进时保留服务端总数，刷新失败保留原分页。`_resetSession`、`_clearHistory`、`_login` 使旧读取、确认、清空和登录回调失效，切号立即加载，过期重登只重试一次。测试在 `test/pages/novel_history_page_test.dart`。
- **小说书签**：`lib/pages/novel_reader_page.dart` 的 `_toggleBookmark` 统一工具栏和长按入口，新阅读会话重置操作锁，旧成功、失败和收尾不能影响新书。`_showParagraphMenu` 已校验会话与请求。测试在 `test/novel_reader_test.dart`。
- **漫画详情**：`lib/pages/comic_detail_page.dart`、`lib/pages/comic_detail/comic_detail_actions.dart`、`lib/pages/comic_detail/comic_detail_build.dart`、`lib/pages/comic_detail/comic_detail_last_browse.dart`。详情刷新、收藏请求、下一话预取分别核对序号；切号重查收藏，当前请求负责收尾，提交中的临时值不进缓存。刷新作废旧目录和预取，切组再切回同 UUID 也不覆盖当前下一话或分页缓存。测试在 `test/pages/comic_detail/auto_locate_test.dart`。
- **详情缓存**：`lib/repositories/comic_detail_repository.dart` 的 `ComicDetailData.collectScope` 复用漫画主账号摘要，令牌仅用于内存中的请求校验。无归属或账号不匹配时不预览旧收藏，不影响复用详情与目录；已同步 `docs/persistence-and-cache.md`。未改用户偏好和备份结构。

## 第九批验证结果

- 上轮干净工作区三个目标文件基线为 152 项通过。接手后历史页因两处残留 `_offset` 无法编译，改用 `_nextOffset`；书签单跑 112 项通过。漫画详情初跑原有 23 项通过、新增 7 项失败，复现过期查询覆盖、提前解锁、多发查询、切号不重查、旧预取成功或失败污染新结果。另复现跨账号缓存误用、切号后刷新标记未消失、过期重登重复请求（3 次而非 2 次）及同会话重试 `pumpAndSettle timed out`。修复后历史页 29 项、漫画详情 32 项单跑均通过。
- `flutter test --no-pub test/pages/novel_history_page_test.dart test/pages/browse_history_page_test.dart test/widgets/novel_paged_controller_test.dart test/novel_reader_test.dart test/pages/novel_reader_page_paged_test.dart test/pages/comic_detail/auto_locate_test.dart test/pages/comic_detail/reading_actions_test.dart test/pages/comic_detail_chapter_card_test.dart test/pages/bookshelf_page_test.dart --reporter compact`：修正静态分析前后两次均 **280 项全部通过**。测试环境各有 4 条 `AppLogger init failed: MissingPluginException(No implementation found for method getApplicationDocumentsDirectory on channel plugins.flutter.io/path_provider)`，未影响断言。
- 首次分析 2 条 `use_build_context_synchronously` 和 1 条 `curly_braces_in_flow_control_structures`，补显式 `mounted` 检查和花括号后 `flutter analyze --no-pub` 返回 `No issues found!`。本批 10 个 Dart 文件已格式化，复查 0 处变化。`git diff --check`、`git diff --exit-code HEAD -- pubspec.lock` 通过。
- 已有调试会话存活。编辑过程中自动重载曾报 `_refreshingComic` setter 不存在，完成刷新阶段替换后已成功重载；最终 `run-kira` 返回 `✓ 热重载 (r)完成`，最近一次重载后日志未见新错误。未跑全量测试，未冷启动或进行真机交互验收。

## 第八批已改文件

- **漫画书架分页**（上次会话）：`lib/pages/bookshelf_page.dart` 的 `_load`、`_refreshLoaded`、`_loadMore` 按 `pathWord` 去重，偏移按原始条数推进，空页停止。`test/pages/bookshelf_page_test.dart` 增加分页回归，单跑 24 项通过，本次也已复跑。
- **队列删除**：`lib/pages/download_center_page.dart`、`lib/pages/download_center_page_parts/queue_view.dart` 的 `_delete` 统一单项与多选确认，确认到执行结束防重复，逐项处理并报告未删除数量和原因。选择只跟踪当前筛选下的同一次入队，跳过已完成或同键重建的任务。失败任务转为暂停后若不再可见，切到全部并只选中仍可重试的失败项。
- **本地小说分卷**：`lib/pages/local_novels_page.dart` 的 `_deleteSelected` 固定书籍和所选卷，逐卷处理，保留失败卷；删光后先显示结果再退出。简繁文案在 `lib/l10n/app_zh.arb`、`lib/l10n/app_zh_Hant.arb`，已生成 `app_localizations.dart`、`app_localizations_zh.dart`。
- **管理器**：`lib/utils/download_manager.dart`、`lib/utils/download_manager_parts/models.dart`、`lib/utils/novel_download_manager.dart` 的 `deleteQueueTask` 在执行前核对任务身份，出错将原任务以暂停状态放回队列；漫画自动退避沿用入队标识。`NovelDownloadManager.deleteLocalVolume` 不取消仅在队列、已无本地记录的分卷。`lib/utils/download_manager_parts/comic_store.dart` 的 `_removeDownloadedChapter` 写清单失败时还原该章记录。没有修改持久化格式。
- **回归测试**：`test/pages/download_center_page_test.dart`、`test/pages/local_novels_page_test.dart`、`test/utils/download_manager_test.dart`、`test/utils/novel_download_manager_test.dart` 使用内存任务、模拟偏好和临时下载目录，不操作真实库。

## 第八批验证结果

- 先复现：小说首项异常后只尝试一项，删除中仍可提交，筛选隐藏的任务仍被选中；漫画、小说清单写入失败后队列均为空（`Bad state: No element`）。补测还复现部分下载的漫画清单记录消失、失败后暂停的小说在「下载中」筛选下无法重试。修复后均通过。分卷测试改为等实际结果提示，不按固定帧数判断磁盘写入完成。
- `flutter test --no-pub test/pages/download_center_page_test.dart test/pages/local_novels_page_test.dart test/pages/local_comics_page_test.dart test/utils/download_manager_test.dart test/utils/novel_download_manager_test.dart test/utils/novel_download_store_test.dart test/utils/download_foreground_controller_test.dart test/pages/bookshelf_page_test.dart test/utils/download_manager_ios_test.dart test/utils/download_manager_migration_test.dart --reporter compact`：**194 项全部通过**。测试环境有 `AppLogger` 的 `MissingPluginException`（`path_provider` 的 `getApplicationDocumentsDirectory`、`shared_preferences` 的 `getAll`），未影响断言。Windows 上带竖线的 `--name` 命令输出解码失败，已改按文件复跑。
- `flutter gen-l10n` 成功，11 个手写 Dart 文件格式复查 0 处变化，`flutter analyze --no-pub` 返回 `No issues found!`。`git diff --check`、`git diff --exit-code -- pubspec.lock` 通过，仅有 `HANDOFF.md` 的 LF/CRLF 提示。未跑全量测试，未冷启动或进行真机验收。

## 第七批已改文件

- **17 小说搜索总数**：`lib/pages/novel_search_tab.dart` 的 `searchResultSummary` 使用 `NovelPagedController.total`，不再用去重后的可见条数。`test/novel_search_tab_test.dart` 改用 `wrapWithApp`，新增 1 项验证首批 18 条显示总数 70、跨页去重后仍为 70、换关键词从零请求并显示新总数。
- **18 漫画在线历史**：`lib/pages/browse_history_page_parts/comic_history_tab.dart` 的 `_load` 统一处理首屏、刷新和加载更多。成功才更新列表、服务端总数与 `_nextOffset`，失败保留旧分页状态；按非空 `comic.pathWord` 去重，按原始条数推进，空页终止。初始化时记录账号身份；刷新、切号和清空使旧请求失效，清空前后核对账号。
- **回归测试**：新增 `test/pages/browse_history_page_test.dart`（已随 `3f4db36` 提交）8 项，使用模拟接口、内存凭据与模拟偏好，不访问真实账号。覆盖单页与多页刷新失败、分页重试、成功刷新替换、重复和空页、迟到的分页、清空及切换账号。

## 第七批验证结果

- 先复现：搜索摘要找不到总数 70；漫画历史请求偏移为 `[0, 0, 0]`，修复后为 `[0, 0, 1]`。另复现多页刷新失败丢失进度、重复卡片、空页仍能继续加载、旧分页混入新列表。用可控响应让分页在清空成功后才返回，复现了记录重新出现；切号首次通知漏发新请求，确认框期间换号还能发出清空请求。修复后上述用例均通过。
- `flutter test --no-pub test/novel_search_tab_test.dart test/widgets/novel_paged_controller_test.dart test/widgets/result_scroll_listener_test.dart test/pages/browse_history_page_test.dart test/pages/novel_history_page_test.dart test/models/browse_history_mode_settings_test.dart test/novel_pages_test.dart --reporter compact`：**124 项全部通过**。有两条 `AppLogger init failed: MissingPluginException(No implementation found for method getApplicationDocumentsDirectory on channel plugins.flutter.io/path_provider)`，以及 `test/novel_pages_test.dart` 的「首页排序竞态」点击「更新」未命中文字的警告，断言均通过。
- 仅格式化本批 4 个 Dart 文件，复查 0 处变化。`flutter analyze --no-pub` 返回 `No issues found!`；`git diff --check`、`git diff --exit-code -- pubspec.lock` 通过，Git 提示本文件下次写入时 LF 将转为 CRLF。未跑全量测试、未冷启动或进行真机验收。

## 第六批已改文件

- **11 全局暂停**：`lib/utils/download_manager.dart`、`lib/utils/download_manager_parts/queue_runner.dart` 的 `_runChapterScheduler` 将任务领取与退避检查合并。暂停或执行名额用尽时只等待显式唤醒；有空位时按最早重试时间设定定时器，提前唤醒即取消。移除了 `_waitForNextEligible` 和多等待点列表。
- **12 单章暂停与恢复**：除上述两文件外，修改 `lib/utils/download_manager_parts/` 下的 `models.dart`、`image_pipeline.dart`、`task_control.dart`、`delete_migrate.dart`。`_runs` 保留已启动章节和待领页，`_activeKeys` 只记录占用名额的章节。暂停后等在途图片和评论结束再让位，剩余任务无需等用户恢复即可前进。恢复必须重新取得名额，不重拉详情、不清空已下载图片。评论随首图启动，等待中的暂停章节可删除。未改持久化格式。
- **回归测试**：`test/utils/download_manager_test.dart` 新增 6 项，使用临时目录、模拟偏好和可控的详情、图片、评论请求。全局暂停用微任务预算保护，防止调度器空转导致测试本身无法超时。

## 第六批验证结果

- 先复现：全局暂停后最后一章完成、退避到期后单章恢复分别触发 1002、1001 个微任务（预算 1000）；两章暂停和批量暂停时后续任务超时；详情加载中暂停仍请求两章评论。修复后上述用例和空闲名额按时领取重试任务的用例均通过。另检查了暂停章保留进度、续传无重复图片、名额用尽时不抢跑以及删除暂停章。
- `flutter test --no-pub test/utils/download_manager_test.dart test/utils/download_manager_ios_test.dart test/utils/download_manager_migration_test.dart test/utils/download_foreground_controller_test.dart test/utils/settings_reload_test.dart test/models/download_activity_snapshot_test.dart test/pages/download_center_page_test.dart test/pages/local_comics_page_test.dart test/widgets/download_settings_sheet_test.dart --reporter compact`：最终 **125 项全部通过**。仍有两条 `AppLogger init failed: MissingPluginException(No implementation found for method getApplicationDocumentsDirectory on channel plugins.flutter.io/path_provider)` 测试环境警告，未导致断言失败。
- 调试时修正了测试空列表类型、`DateTime` 比较断言和单独运行暂停用例时的绑定初始化；一次失败测试残留的临时模拟漫画已清理。静态分析首次报 `unnecessary_await_in_return`，调整评论回退后 `flutter analyze --no-pub` 返回 `No issues found!`。仅格式化本批 7 个 Dart 文件，`git diff --check`、`git diff --exit-code -- pubspec.lock` 通过。未跑全量测试、未冷启动或进行真机验收。

## 第五批已改文件

- **07 小说章首定位**：`lib/pages/novel_reader/novel_reader_document.dart` 的 `NovelReaderDocument.itemFor` 将章首隐藏空行映射到首个可见段，中间空行仍向前找，保留全空章占位。`NovelReaderParagraph` 和 `NovelReaderStack` 传递首个可见段的原始下标，标题尊重 `showTitle`，不重编号。
- **08 漫画切组**：`lib/pages/comic_detail_page.dart`、`lib/pages/comic_detail/comic_detail_build.dart`、`lib/pages/comic_detail/comic_detail_slivers.dart`、`lib/pages/comic_detail/comic_detail_last_browse.dart`。切组、翻页共用请求序号，按目标组历史选页，成功后一起应用分组、章节和历史；失败保留原组，点回原组可取消，忽略旧响应与失效的下一话预取。
- **09 漫画刷新与切章**：`lib/pages/reader_page.dart`、`lib/pages/reader/reader_chapter_data.dart`、`lib/pages/reader/reader_chain.dart`、`lib/pages/reader/reader_page_mode.dart`、`lib/pages/reader/reader_double_page.dart`。整章请求校验 UUID 和序号；连续阅读跨章也使旧刷新失效。重载使前后拼接、延迟解锁及过期回翻降级失效，拼接前复核链端。切章加载中不混用旧详情保存历史或书签。书签分组优先使用入口显式参数。
- **10 小说在线目录**：`lib/repositories/novel_reader_source.dart`、`lib/pages/novel_reader_page.dart`、`lib/pages/novel_reader_page_parts/continuous.dart`、`docs/novel.md`。在线分卷列表独立于下载正文加载，保留远端已移除的本机可读卷，失败回退快照。目录就绪后按合并卷序导航，并重新允许滑动拼接，避免读者提前滑到卷尾后无法继续。本地详情入口沿用下载目录，缺卷仍可在线读；显式只读本地来源不联网。
- **回归测试**：`test/novel_reader_test.dart`、`test/repositories/novel_reader_source_test.dart`、`test/pages/comic_detail/auto_locate_test.dart`、`test/pages/reader/reader_scroll_navigation_test.dart`。使用模拟接口、可控异步响应、临时下载目录和内存偏好，不访问真实账号或下载库。

## 第五批验证结果

- 先补失败用例：章首期望第一段却得到第三段；切组失败仍选番外、快速切组漏发后一请求；旧刷新覆盖新章及书签名、弹出过期错误、旧拼接把 5 页变为 9 页；在线目录只返回旧卷。补充复现了点回原组丢失当前分页，以及分卷请求未返回就滑到卷尾导致无法再拼接。上述场景修复后通过。
- `flutter test --no-pub test/novel_reader_test.dart test/repositories/novel_reader_source_test.dart test/pages/comic_detail/auto_locate_test.dart test/pages/reader/reader_scroll_navigation_test.dart test/pages/reader/reader_double_page_test.dart test/pages/novel_reader_page_paged_test.dart test/pages/novel_reader_paginator_test.dart test/pages/novel_reader_viewport_test.dart test/pages/novel_reader_contents_sheet_test.dart test/pages/comic_detail_chapter_card_test.dart --reporter compact`：**285 项全部通过**。仍有两条 `AppLogger init failed: MissingPluginException(No implementation found for method getApplicationDocumentsDirectory on channel plugins.flutter.io/path_provider)` 测试环境警告，未导致断言失败。
- 格式化后分析报 3 处 `curly_braces_in_flow_control_structures`，补花括号后 `flutter analyze --no-pub` 返回 `No issues found!`，相关漫画详情、滚动导航、双页三个测试文件再跑 **64 项全部通过**。已格式化本批 17 个 Dart 文件，`git diff --check` 和 `git diff --exit-code -- pubspec.lock` 通过。
- 调试时 Windows 批处理拆分了带 `|` 的 `--name`，改用字符组或按文件运行。图片、队列和日志夹具出现过超时，已停止对应任务并修好夹具，最终命令正常退出。未跑全量测试、未冷启动或进行真机验收。

## 下一步

每个会话聚焦一个可独立验证的子任务，尽量 18–80 轮；接近 60–75 轮或上下文较大时，先完成当前验证，更新本文件并提醒用户新开会话。以这里的批次顺序为准。先补失败用例再修，按项目规范验证；全量测试、冷启动均需用户明确同意。

1. 第九批三个线索已闭环，当前没有待修的已复现失败。新会话先核对 `git status --short --branch` 和 `git diff --stat`，预期工作区为上列 10 个 Dart 文件、`docs/persistence-and-cache.md` 和本文件。不要重复套用临时交接的残留补丁。
2. 如继续审查，建议只复核第九批差异，重点看切号与刷新交错、确认期间账号切回、缓存预览归属。新问题先写独立复现；未经明确要求不提交、不推送。
3. 如需人工验收，获准后再验证在线历史重登与清空、快速切组和收藏、切书后书签。全量测试和冷启动另需明确同意。
