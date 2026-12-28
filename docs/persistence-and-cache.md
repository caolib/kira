# 缓存与持久化存储指南

> 本文件说明 kira 的数据存储（内存缓存 / 持久化业务缓存 / 用户偏好 / 敏感凭据）。
> 做存储/缓存相关改动前先读此文件，避免选错后端或破坏键名约定。

## 总览：后端矩阵

| 层 | 后端 | 隔离方式 | 清理方式 |
| ---- | ---------- | ---------- | ---------- |
| 内存缓存 | 进程内 `Map` | 各自类持有 | 进程重启即失；部分带 TTL/FIFO 淘汰 |
| 持久化业务缓存 | **SharedPreferences**（JSON 字符串） | `cache_` 键前缀 | `AppStorage.cache.clear*` / 缓存管理页 |
| 用户偏好 | **SharedPreferences** | 无统一前缀，按域命名 | 不应被缓存清理误删；备份按显式白名单筛选 |
| 敏感凭据 | **应用私有 SharedPreferences（明文）**，经 `SecureCredentialStore` | 正式键沿用 `secure_mirror_` 前缀，兼容旧裸键 | 不随普通缓存清理或普通设置备份导出；全量凭据删除用 `SecureCredentialStore.deleteAll()` |
| 文件级 | `path_provider` 目录 | 目录路径 | 缓存管理页分类清理 |

**关键事实**：业务缓存、用户设置与凭据共用 SharedPreferences；`cache_` 和 `secure_mirror_` 只用于逻辑分类，后者不代表加密或独立安全后端。缓存清理需保护凭据，备份需按 `BackupSchema` 白名单筛选，不能把「不是 `cache_`」等同于「可导出」。

> `AppStorage.sharedPreferences()` 直接委托 `SharedPreferences.getInstance()`，**不要在外面再缓存这个 Future**：测试用 `setMockInitialValues` 替换平台实现时会清掉插件自己的 completer，被缓存下来的旧 Future 会解析到过期 store，甚至永远不完成（曾导致测试里书架请求数为 0 且挂到 10 分钟超时）。

## 1. 内存缓存（in-memory）

进程级、非持久化。重启即失。

### 1.1 `AppMemoryCache`（`lib/utils/app_storage.dart`）
通用 `Map` + TTL（懒删除）。入口 `AppStorage.memory`。**当前为死代码**，无业务调用——新增内存缓存可考虑用它，但需先确认是否真的需要内存层（多数场景直接用 `AppStorage.cache` 持久化即可）。

### 1.2 Reader 页面 State 持有的 Map（`lib/pages/reader_page.dart`）
- `_imageNaturalSizes`：图片原始尺寸，手写 FIFO 淘汰，上限 120 项。
- `_commentCache` / `_commentTotalCache`：按 chapterUuid 缓存评论，章节裁剪时主动清理。
- `_chain`：连续阅读章节链，按"前 1 后 1"窗口裁剪。

这些属于页面私有缓存，**不要跨页面共享**。

### 1.3 单例持有的内存副本
- `UserManager`（`lib/models/user_manager.dart`）：单例，`init()` 时从 prefs 一次性加载 60+ 字段的内存副本。
- `Services`（`lib/utils/services.dart`）：自建 service locator，缓存所有领域 singleton。
- `DownloadManager._manifest`：下载清单内存副本，启动时由 `manifest.json` 加载。
- `ApiTransport._hostWeights` / `_cookies`：host 测速权重与 cookie，**内存级、不持久化**，进程重启丢失。

### 1.4 Riverpod providers
`lib/providers/` 下均为普通 `Provider<>`（未用 `autoDispose`/`keepAlive`），因持有 factory singleton，等价进程级常驻。

## 2. 持久化业务缓存（非用户偏好）

### 2.1 核心入口：`AppStorage.cache`（`lib/utils/app_storage.dart`）

后端是 **SharedPreferences**，数据以 JSON 字符串存在 `cache_<key>` 键里。TTL 通过包一层 `{__cache_data__, __cache_expires_at__}` 实现，读取时自动检查并删除过期项。

```dart
// 写
await AppStorage.cache.put('my_key', data, ttl: Duration(hours: 1));
// 读（过期返回 null 并清理）
final raw = await AppStorage.cache.get('my_key');
// 清理
await AppStorage.cache.clearExpired();
await AppStorage.cache.clear();
```

`DataCache`（`lib/utils/data_cache.dart`）是兼容 facade，方法直接转发到 `AppStorage.cache`。`ApiClient` 注入的是 `DataCache()`，但 **`ApiTransport.cache` 字段当前未被使用**（死字段）。

### 2.2 `CachedRepository`（cache-then-API，`lib/models/cached_repository.dart`）

标准缓存模式，后端固定为 `AppStorage.cache`。子类指定 `cacheKey` / `ttl` / `serialize` / `deserialize` / `skipApiIfCacheFresh`。

```dart
Future<T> load() async {
  if (skipApiIfCacheFresh) {
    final cached = await loadFromCache();
    if (cached != null) return cached;
  }
  final data = await fetchFromApi();
  await saveToCache(data);
  return data;
}
```

- `load()`：cache-first（仅当 `skipApiIfCacheFresh` 时跳过 API）。
- `loadFromCache()`：纯缓存。
- `invalidateCache()`：删除缓存条目，强制下次走 API。
- `DualCachedRepository<A,B>`：A/B 两路独立缓存（用于 manga home 同页 HOT + COPY）。

### 2.3 `lib/repositories/` 现有 cacheKey 清单

| Repository | cacheKey | TTL | skipApiIfCacheFresh | 实际存储键 |
| ---- | ---------- | ---- | ---- | ---------- |
| MangaHomeRepository (HOT) | `manga_home_v2` | 1h | 否 | `cache_manga_home_v2` |
| MangaHomeRepository (COPY) | `manga_home_copy_v1` | 1h | 否 | `cache_manga_home_copy_v1` |
| CopyTopicRepository（专题列表） | `copy_topics_v1_<limit>_<offset>` | 1d | 是 | `cache_copy_topics_v1_*` |
| CopyTopicRepository（专题介绍） | `copy_topic_info_v1_<pathWord>` | 7d | 是 | `cache_copy_topic_info_v1_*` |
| CopyTopicRepository（专题漫画） | `copy_topic_comics_v1_<pathWord>_<limit>_<offset>` | 3d | 是 | `cache_copy_topic_comics_v1_*` |
| ComicBookshelfRepository | `bookshelf_comic_v2_<scope>_<ordering>` | 动态（书架缓存有效期） | 是 | `cache_bookshelf_comic_v2_*` |
| NovelBookshelfRepository | `bookshelf_novel_v2_<scope>_<ordering>` | 动态（书架缓存有效期） | 是 | `cache_bookshelf_novel_v2_*` |
| ComicDetailRepository | `comic_detail_$pathWord` | 6h | 是（详情） | `cache_comic_detail_<pathWord>` |
| SearchInitRepository | `search_init_v2` | 1h | 否 | `cache_search_init_v2` |

HOT 首页缓存保存列表接口默认的 21 条排行，手机预览仍取 6 条，宽屏最多取三个完整行；`manga_home_v2` 避免沿用旧版仅含 6 条排行的缓存，COPY 缓存不变。

两个书架缓存不写入 `AppStorage` 的 TTL 包装，而由页面/仓库按 `bookshelf_cache_ttl_minutes`（默认 30 分钟、最小 15 分钟）比较数据内的 `cache_time`；`bookshelf_manual_refresh`（bool）、`bookshelf_refresh_pages`（int 1–3）、`bookshelf_cache_ttl_minutes`（int ≥15）以及筛选键 `local_bookshelf_show_update_only` / `local_bookshelf_show_unread` / `local_novel_bookshelf_show_update_only` / `local_novel_bookshelf_show_unread`（bool）均登记进 `BackupSchema` 的设置分类。

漫画书架用 `lib/repositories/bookshelf_repository.dart` 的 `ComicBookshelfRepository.scopeOf` 对漫画主账号来源和稳定标识取摘要，按排序分开缓存，并校验内容中的 `scope` 和 `ordering`。无可用身份时不读写，不迁移归属不明的 `cache_bookshelf_comic`。令牌只用于判断在途请求是否有效，不写入书架缓存，也不参与缓存键计算。切换账号或排序时，页面清空原列表并忽略旧响应；本机阅读历史仍跨账号共用。

漫画详情和目录按作品共用快照，`ComicDetailData.collectScope` 使用上述漫画主账号摘要。只有非空且匹配时才预览缓存的收藏状态；旧缓存缺少归属时只复用详情和目录。每次进入仍查询收藏状态，提交中的乐观状态不写入缓存。

### cacheKey 命名约定（新增 repository 必须遵守）
- 业务类 cacheKey **不带 `cache_` 前缀**（`AppPersistentCache.fullKey` 自动加）。
- 版本化用 `_v1` / `_v2` 后缀；结构变更时 bump 版本，旧 key 自动失效。
- 按实体区分用 `_$identifier` 后缀（如 `comic_detail_$pathWord`）。
- **明确设 TTL**，否则永久缓存只能靠 `invalidateCache()` 或手动清理。

### 2.4 直接写 SharedPreferences 的业务数据（不走 `AppPersistentCache`）

这些键**不带 `cache_` 前缀**，但不因此自动进入备份；仅 `BackupSchema` 明确登记的记录（如阅读历史、阅读统计）可由 `SettingsBackupService` 按分类导出，其余默认排除：

| 模块 | 前缀/键 | 文件 |
| ---- | ---------- | ---- |
| 漫画阅读历史 | `reading_history_$pathWord` / `..._group_$g` | `lib/utils/reading_history.dart` |
| 阅读统计（漫画 / 轻小说） | `reading_stats_v1` | `lib/utils/reading_stats.dart` |
| AI 章节总结 | `zhipu_chapter_summary_$chapterUuid` | `lib/utils/chapter_summary_cache.dart` |
| 远程公告已读与检查记录 | `remote_notice_seen_keys_v2` / `remote_notice_sync_state_v1` | `lib/utils/remote_notice_service.dart` |
| 分享链接已处理标记 | `shared_link_last_handled` | `lib/utils/kira_links.dart` |

新增此类"按实体 ID 索引的历史/记录"时，沿用对应前缀，并确保 `cache_management_page._categoryOf` 能识别分类。

### 阅读统计

- `lib/utils/reading_stats.dart` 的 `ReadingStats` 在单个 JSON 字符串键 `reading_stats_v1` 中保留漫画的 `comicMeta` / `daily` / `since`，另加独立的 `novelMeta` / `novelDaily` / `novelSince`；旧漫画数据与旧备份可直接读取，缺少小说字段时按空处理。
- `ReadingStats.initializeNovelsFromHistory` 在统计启用、小说统计全零时，只读取全部 `novel_reading_history_*` 断点初始化；补入书籍、累计已读卷与各书当前章节，不推算其他章节、字数、标签或每日活跃度。仅知卷而不知章节时，`chapters[volumeId]` 保留空 Map，冷启动仍保留卷数。完成标记 `novelHistoryInitialized` 是 `reading_stats_v1` 内的布尔字段（不是独立偏好键）；有非零数据时避免重复合并，但不阻止带旧标记的全零数据重新初始化。初始化与可见正文记录串行衔接，备份刷新等待初始化完成。清除小说或全部统计重置标记，下次加载可从保留的本地历史重新初始化；清除漫画不改小说标记。空历史时不重复写盘，后来恢复 / 新增本地历史后仍可在全零状态初始化。
- 小说按书籍 `pathWord` 保存书名、标签、累计字数、卷 / 原始章节身份，以及最近阅读日的原始段落字符区间。区间键为 JSON 元组 `[volumeId, entryIndex, paragraphIndex]`，值为 UTF-16 半开区间列表；只存偏移，不存正文或排版页码。当天重叠区间只扫描新增非空白字符，跨重启仍去重，隔天重读重新累计；书 / 卷 / 章始终累计去重，活跃度保存每日字数。
- 小说记录按需合并，最多每 5 秒自动落盘；漫画保留 800ms 防抖。返回、后台、备份通过 `ReadingStats.flush` 刷新。写失败保留待写状态供重试；`ReadingStats.clear(novel: true/false)` 只清对应类型，省略参数才清全部，清除 / 恢复期间阻止迟到记录复活旧数据。
- `reading_stats_v1` 以 `string` 类型归入备份「阅读统计」，不属于普通设置；统计开关与展示配置由 `lib/models/reader_settings.dart` 的 `ReaderSettings` 管理，归入「设置」。以下键均以 `reader_reading_stats_` 为前缀，实际 prefs 类型与 `BackupSchema` 保持一致：

| 键后缀 | prefs 类型 | 用途 |
| ---- | ---- | ---- |
| `enabled` | `bool` | 两类共用收集开关，默认关闭 |
| `show_comics` / `show_novels` | `bool` | 两类默认显示，至少保留一类；隐藏不停止收集 |
| `show_overview` / `show_tags` / `show_activity_chart` | `bool` | 漫画组件显隐 |
| `novel_show_overview` / `novel_show_tags` / `novel_show_activity_chart` | `bool` | 小说组件显隐 |
| `chart_style` / `novel_chart_style` | `int` | 各类独立的热力图 / 条形图样式 |
| `section_order` / `novel_section_order` | `StringList` | 各类独立的组件排序 |

恢复统计后调用 `ReadingStats.reloadFromPrefs` 丢弃旧内存副本；恢复设置后重载 `ReaderSettings`。只选择其中一个备份分类时不得顺带替换另一个分类。

## 3. 用户偏好（持久化）

### 后端与基类
- 统一后端：**SharedPreferences**（版本以 `pubspec.lock` 为准）。
- `PrefsStore`（`lib/models/prefs_store.dart`）：所有领域子 store 的基类，`extends ChangeNotifier`，提供 lazy 缓存的 `SharedPreferences` 实例（`prefs` getter + `syncPrefs` 锁定实例）。
- `UserManager`（`lib/models/user_manager.dart`）：facade，单例，**不继承 `PrefsStore`**，直接读写 prefs。`init()` 加载全部字段，并调用各子 store 的 `initFromPrefs(prefs)` 把同一实例传下去。

### 子 store（均 `extends PrefsStore`，独立 singleton）
| 子 store | 文件 | 前缀示例 |
| ---- | ---- | ---- |
| GeneralSettings | `lib/models/general_settings.dart` | `auto_check_*` |
| ReaderSettings | `lib/models/reader_settings.dart` | `reader_*`、`image_viewer_*` |
| NovelReaderStatusSettings | `lib/models/novel_reader_status_settings.dart` | `novel_status_overlay*` |
| CommentSettings | `lib/models/comment_settings.dart` | `comment_*` |
| ThemeSettings | `lib/models/theme_settings.dart` | `theme_*`、`dark_mode_*`、`bottom_nav_*`、`*_font_*` |
| NetworkSettings | `lib/models/network_settings.dart` | `api_route`、`network_*` |

`CopyAccountStore` 同为 facade 子 store，但 `extends ChangeNotifier`，不走 `PrefsStore`。

`AiSettings`（`lib/api/ai_api.dart`）独立，键名混用 `zhipu_` / `ai_` 前缀；API key 与连接配置仍以明文存在 prefs，未纳入 `SecureCredentialStore`，备份归入需显式选择的敏感「AI 连接」分类。

### 键名前缀族（缓存管理页 `_looksLikeSettingKey` 用以区分设置 vs 缓存）
`theme_` `custom_theme_` `dark_mode_` `bottom_nav_` `nav_` `last_nav_` `desktop_font_` `bookshelf_` `reader_` `image_` `comment_` `auto_check_` `skipped_update_` `update_mirror_` `use_update_mirror` `disclaimer_` `startup_notice_` `api_route` `banner_` `download_` `local_bookshelf_` `backup_`（见 `lib/pages/cache_management/entry_format.dart` 的 `_looksLikeSettingKey`）。

新增用户偏好 key 时，归入上述某一前缀族，否则可能被缓存清理误判或备份遗漏。

### 新增用户偏好 setXxx 的标准做法
1. 在对应子 store 定义 `static const _keyXxx = '<prefix>_xxx';`。
2. 写 getter（`await prefs` → `getBool/getInt/...`）和 setter（`setBool/...` + `notifyListeners()`）。
3. 若通过 `UserManager` 暴露，在 facade 加转发方法。

### 漫画画面大小

- 横向滚动的图片高度比例为 50%–100%，默认 100%。`ReaderSettings` 沿用设置备份中的 `reader_horizontal_image_scale`（`double`），不迁移已有值。
- `ReaderSettings` 分别保存桌面纵向滚动列宽（`reader_desktop_scroll_image_width`，逻辑像素）和翻页画面倍率（`reader_desktop_page_image_scale`，50%–100% 的整数百分比）；两者均为 `int`，归入「设置」备份。键缺失时分别跟随窗口、以 100% 显示；恢复默认删除对应键。窄窗口只限制显示宽度，不改已存列宽；旧版超过 100% 的倍率按 100% 显示，加载时不改写记录。

### 漫画长按放大

- `ReaderSettings` 的 `reader_long_press_zoom_hold_duration_ms` 以 `int` 保存触发时长，默认沿用 250 毫秒；设置面板范围为 100–1500 毫秒，步进 50 毫秒，拖动结束才落盘并更新阅读器。滚动、翻页与双页模式共用，写入失败保留原值；随「设置」分类备份与恢复，现有子 store 重载后生效。

### 漫画双击查看大图

- `ReaderSettings` 的 `reader_double_tap_viewer_enabled` 以 `bool` 保存是否允许双击图片打开 `ReaderImageViewer`，默认 `true` 保持原行为；归入「设置」备份。关闭后阅读器图片不再注册双击手势，单击翻页/工具栏响应也不再等待双击超时。

### 漫画自定义点击区域

- `reader_tap_layouts_v1` 由 `lib/models/reader_settings.dart` 的 `ReaderSettings` 持有，实际类型为 `string`（版本化 JSON），归入设置备份。滚动与翻页布局在同一键原子保存，`null` 表示沿用该模式随阅读方向适配的默认布局；自定义布局按视口比例缩放，不随方向重排。
- `lib/models/reader_tap_layout.dart` 的 `ReaderTapNode` 使用矩形切割树；无动作明确消费单击，不回落到默认行为。草稿可暂时缺少工具栏区域，保存及加载时必须保留工具栏入口并通过同一解析校验。点击区域只选中，点击区域中央动作组件才选择动作；删除区域会立即并入未细分的同级邻区并沿用邻区动作，可撤销。取消编辑不写盘，保存失败保留原设置与草稿；恢复默认只清当前模式，随现有设置重载生效。

- 整块画布才显示竖切三等分、横切三等分、九宫格预设：仅中间区域切换工具栏，其余无动作，应用预设只改当前模式草稿。编辑拖动使用 `ReaderTapNode.resizeDividerAt`，保持其他平行分界线的位置，限制相邻区域最小尺寸；保存后仍按普通切割树序列化，不新增持久化类型。

### 本机启动通知

- `GeneralSettings`（`lib/models/general_settings.dart`）持有字符串键 `startup_notice_state_v1`：缺失/未知值表示未读，`read` 表示已确认；已有 `hidden` 记录同样按已读处理，不重新自动显示。该记录仅留本机，不进入设置备份，普通缓存清理不删除。
- `showStartupNoticeIfNeeded`（`lib/widgets/startup_notice_dialog.dart`）在免责声明之后、启动更新检查之前只自动显示一次公告。从公告首帧开始倒计时 15 秒，后台/失焦暂停，倒计时结束后「我知道了」按钮才可用；确认后下次启动不再自动弹出。弹窗没有「不再显示」勾选框，也不允许遮罩、返回键或 Esc 提前结束。
- 点击「我知道了」时保存已读状态；写入失败保留公告与原状态，显示实际原因并允许重试。标题与正文在简繁 ARB 的 `startupNoticeTitle` / `startupNoticeBody` 中维护，当前提醒用户不要在公开平台宣传应用，正文使用通知中心共用的 `NoticeCard` / `NoticeHeading` 红色警告样式（`RemoteNoticeType.caution`），粗体重点同样跟随该类型的红色前景色。

- 通知中心（`lib/pages/notice_center_page.dart` 的 `NoticeCenterPage`）有独立「公告」区，已读或隐藏后仍可主动调用 `showStartupNotice` 重开。公告不接入远程通知的未读数量、单条红点或全部已读操作；远程请求加载中、空结果或失败时，公告入口仍可用。
- 已读公告普通重开可以直接确认，不改写已有记录。通知中心不提供调试按钮；测试仍可用 `preview: true` 强制 15 秒倒计时且不写入已读记录。

### 远程通知启动检查

- `RemoteNoticeService.syncOnStartup` 读取 `remote_notice_sync_state_v1`（JSON 字符串），保存最近成功获取时间 `lastSuccessAt` 与未读数量 `unreadActiveCount`；仅留本机，不纳入备份，不缓存通知正文。
- 启动检查固定间隔 6 小时，跨重启有效；进入通知中心与手动刷新始终请求，成功后同样计时，空列表也算成功。失败不推进时间、不清除红点；时间戳在未来时重新检查，避免系统时钟回拨阻断请求。
- 跳过启动检查时恢复上次未读数量；单条阅读与全部已读同步保存数量，不重置检查时间。未获取远端期间，红点可能暂时保留已过期通知的状态。读取按需访问 prefs，无需额外单例重载。

### 应用更新检查

- `UserManager.updateCheckFrequency` 保存为字符串键 `auto_check_update_frequency`（`never` / `startup` / `daily` / `weekly` / `monthly`），归入设置备份。缺失或未知值兼容读取旧布尔键 `auto_check_update`：关闭对应 `never`，其他情况默认 `startup`；初始化只读映射，不补写迁移键。
- `auto_check_update_last_success_stable` / `auto_check_update_last_success_beta` 为各渠道最近成功检查的毫秒时间戳，仅留本机，不进入备份或更新结果缓存。恢复设置不覆盖这两个记录。
- `UserManager.isUpdateCheckDue` 按启动时检查或 24 小时 / 7 天 / 30 天固定间隔判断；`AppUpdateService.checkOnStartup` 仅由启动流程调用。手动检查与主动切换渠道不受频率限制，成功后同样计时；失败不推进时间。修改频率沿用原时间，不立即检查。

### 更新安装包缓存

- `lib/utils/update_package_cache.dart` 的 `UpdatePackageCache` 只管理 `getTemporaryDirectory()/kira_updates_v1/`：按名称、原始 URL、大小、摘要和版本生成独立身份目录，下载先写 `.part`，大小 / SHA-256 校验通过后才发布最终文件。摘要计算在独立 isolate 中流式进行。
- 安装完成后由新版应用下次启动清理已安装版本的包与元信息，不依赖安装器之外的辅助进程；「稍后安装」和安装器启动失败保留已验证的包；重新使用前再次校验，损坏则删除重下。文件名拒绝目录穿越、Windows 保留名称与 ADS。文件不写 prefs、不进备份、不触及漫画/小说下载或凭据。
- 启动清理与下载串行：只删除专属身份目录中已安装版本或至少七天的遗留包，未来版本保留。清理失败记录原始异常但不阻断启动；系统也可能清理临时目录，缓存缺失时重新下载。

## 4. 敏感凭据存储

### 正式后端与兼容命名

`SecureCredentialStore`（`lib/models/secure_credential_store.dart`）统一通过 `AppStorage.sharedPreferences()` 读写**应用私有 SharedPreferences 明文记录**。不再依赖 `flutter_secure_storage`，不调用 Keystore/Keychain，也没有双写、自愈镜像或单次安全插件调用超时。

- `SecureCredentialStore` 类名和 `preferencePrefix = 'secure_mirror_'` 是历史兼容名称，**不表示加密**。旧版镜像键现在就是正式存储，不需要另换前缀或再复制一份。普通值仍为字符串；命中 Android prefs 保留前缀的字符串使用单元素 `StringList` 无损保存，读取同时兼容两种表示。
- 逻辑键包括 `user_token`、`saved_username`、`saved_password`、`saved_credentials`、`credentials_migrated_to_secure`、`copy_account_v1`、`backup_webdav_credentials_v1`、`backup_password_v1`、`backup_rollback_key_v1`。例如 token 的正式键是 `secure_mirror_user_token`。
- `logicalKeyForPreference(key)` 识别上述正式键与旧无前缀别名，返回逻辑键；它不是普通备份白名单，未知键返回 `null`。
- 旧安装若只有加密存储中的凭据、没有可读的 prefs 记录，升级后可能需要重新登录一次；**登录成功并保存后，多次冷启动必须继续恢复会话，不能每次启动都要求登录**。这里不承诺绕过服务端令牌过期、用户主动退出或清除应用数据。

主要接口保持不变：

```dart
Future<String?> readToken();      Future<void> writeToken(String? v);
Future<String?> readUsername();   Future<void> writeUsername(String? v);
Future<String?> readPassword();   Future<void> writePassword(String? v);
Future<List<SavedCredential>> readCredentials();  Future<void> writeCredentials(List<SavedCredential> v);
Future<bool> hasCredentialsRecord();  Future<bool> credentialsMigrated();
Future<String?> readCopyAccountRecord();
Future<void> writeCopyAccountRecord(String v);
Future<void> deleteAll();
```

### 只读加载与退出标记

- `read*` **只读、不迁移、不回写**：先读取正式记录，仅在缺失时读取同名旧裸键。正式记录里的空 token、空字符串、`[]` 和 COPY 清空记录仍是有效状态，不得用旧值覆盖。
- `writeToken(null)` 写入空字符串作为退出标记，区别于「从未保存」；`writeCredentials([])` 持久化空数组，`hasCredentialsRecord()` 区分显式清空与旧单账号缺少列表，只有后者可从记住的用户名/密码合成账号。COPY 退出/清空通过记录内的 `cleared`、`migrationHandled` 等状态表达，不能直接删键后让旧会话复活。
- 迁移标记 `credentials_migrated_to_secure == 'true'` 只阻止三个已清空保存字段（`saved_username`、`saved_password`、`saved_credentials`）重新读到旧值；不能据此屏蔽 token、COPY 或备份凭据的旧裸键。
- `UserManager.init(persistMigrations: false)` 用于备份恢复后的只读重载：读取现有有效状态，不补写凭据、不移动旧键。COPY 初始化及小说状态组件的首次继承同样受 `persistMigrations` 控制；只读继承只更新内存，不写配置或迁移哨兵，后续正常启动仍可完成持久化。
- 普通启动补推账号来源、补入当前主账号只影响内存，不因此重写原始凭据列表。只有真实去重、COPY 去重绑定调整或用户操作才保存账号变更；去重不把仅在内存补入的当前账号顺带写入列表。
- `SavedCredential` 在读取、复制与合并时保留未知字段；`SecureCredentialStore.writeCredentials` 在非空列表更新时保留无法识别的兼容条目，显式清空仍写入 `[]`。初始化和登录事务通过 `readCredentialsRecord` / `writeCredentialsRecord` 保存、恢复原始 JSON，写失败回滚不经过有损规范化。

### 显式迁移与写入失败

正常启动由 `UserManager.init()` 调用 `migrateFromSharedPreferences(prefsMap, removePref)`，只迁移旧明文记录，不读取历史加密存储：

1. 保留已存在的正式值，包括退出/清空记录；只复制缺失且未被清空标记抑制的旧值。
2. 直接复制原始字符串/JSON，保留本版本不认识的字段，不把解析后的列表重新序列化为迁移数据。
3. 正式值及迁移标记成功落盘后，才删除旧别名；写入失败保留旧值以便重试。一次迁移失败不能遮蔽已经保存的正式会话。
4. 生产迁移在串行队列内重新读取当前 prefs，避免调用方旧快照复活刚删除的账号；内存测试替身才使用传入的 `prefsMap`。

写入/删除串行执行。SharedPreferences 返回 `false` 也视为失败：尝试补偿写回该键原值，再 `reload()`，最后向调用方抛错。原生 prefs 也可能先改内存再写磁盘，因此不能只靠 reload 回滚，重试删除也不能因缓存中缺键就跳过提交。删除凭据时先删旧裸键，再删正式键；`deleteAll()` 清除两种键名的凭据，但保留迁移标记。登录事务必须继续处理写入失败与回滚，不可吞错假报成功。

### 备份、缓存与测试边界

- 新凭据仍统一接入 `SecureCredentialStore`，不要散落到普通设置键；正式凭据和旧别名均应排除普通缓存清理，账号项默认整值脱敏。
- Android 保留 `allowBackup="false"`，避免私有明文凭据随系统自动备份导出。应用自己的备份按白名单与分类选择导出（见 §7），备份文件加密能力不变。
- 测试不再用 `FLUTTER_TEST=true` 让凭据操作静默返回空值。隔离用例显式注入 `InMemorySecureCredentialStore`，其 `legacyPreferencesEnabled == false`，不会读取、迁移或删除 prefs。
- 持久化回归必须另用**默认 prefs 后端**与 Mock SharedPreferences/假平台通道，覆盖保存后重建单例、连续冷启动恢复、退出不复活旧值，以及平台写入返回 `false`/抛错。只测内存替身不足以证明不会重复掉登录。

## 5. 网络层缓存

- 主 `dio`（`lib/api/api_client.dart`）：经 `AppDio.create` 构造，拦截器注入 token/cookie/UA，`onError` 处理 401 自动登录。**无 Dio 磁盘缓存拦截器、无 `pretty_dio_logger`**。
- `commentDio`：显式 `cache-control: no-cache` / `pragma: no-cache`（禁用 HTTP 缓存）。
- host rotation：`ApiTransport.nextHost()`（`lib/api/api_transport.dart`）按 `_hostWeights` 加权选优；`_hostWeights` 内存级、不持久化。
- cookie：`ApiTransport._cookies` 内存级、不持久化，重启丢失。

## 6. 文件级缓存

| 项 | 路径/键 | 管理 |
| ---- | ---------- | ---- |
| 漫画阅读器图片 | `CacheManager(Config('readerImageCache', ...))`（`lib/pages/reader/reader_image_pipeline.dart` 的 `_readerImageCacheManager`） | 缓存管理页可清 |
| 小说在线插图 | `NovelIllustrationCache`，独立 `CacheManager` key `novelIllustrationCache`（`lib/utils/novel_illustration_cache.dart`） | 有效期 7 天、最多 300 条；缓存管理页单独清理 |
| 封面/头像图片 | `DefaultCacheManager`（默认 key `libCachedNetworkImageData`） | 缓存管理页可清 |
| 漫画下载 | 默认 `getApplicationDocumentsDirectory()/comic_downloads/`，清单 `manifest.json`；可通过 `download_save_directory` 自定义为公共目录（Android，见下） | `DownloadManager` |
| 漫画下载队列 | prefs 键 `download_queue_state_v1`：队列任务、暂停状态与批次失败快照，启动时恢复并自动续传（`main.dart` 初始化 `DownloadManager`） | `DownloadManager` |
| 字体 / 原生库 | 各自目录 | 缓存管理页可清 |

**自定义下载保存目录**（`DownloadManager.setSaveDirectory`，`download_manager.dart`）：
- 偏好键 `download_save_directory`（`download_` 前缀族），存绝对路径；缺省/置空 = 应用内部默认目录。
- 启动解析：自定义目录存在、可创建且可写探测通过才使用，否则回退默认（如换机恢复备份后路径失效）。
- 显式切换目录不回退默认位置。漫画、小说通过 `lib/utils/download_root.dart` 的 `DownloadRoot` 串行迁移，只接受空目标；解析已有祖先的真实路径，排除与另一类下载的默认、实际及已配置目录相同或互相包含的目标。可写探测使用独立临时目录。
- `lib/utils/download_manager_parts/comic_migration.dart` 的 `_ComicMigration` 逐部复制清单和元数据引用的文件，改写 `chapter.json` 的 `contents` 与 `comic.json` 的 `cover_path`/`comic.cover`，校验后再提交偏好。即使同卷迁移也需预留一份副本的空间。成功后仅清理已迁移的原文件及空目录；失败时保留旧库，仅回收本次新建的内容。偏好写入返回 `false` 或抛错时补偿写回旧值，补偿也失败时保留两份完整库。
- iOS 固定使用应用私有 Documents 目录，两类下载设置只读；启动忽略旧自定义目录偏好但保留键值，管理器拒绝非空外部目录。不实现外部目录长期授权；备份、日志与字体仍可通过系统文件选择器导入导出。
- iOS 容器位置改变时，`lib/utils/downloaded_file_path.dart` 的 `DownloadedFilePath.resolve` 在读取漫画页、封面与重试复用页时做受限重定位：旧容器的完整 `Documents/comic_downloads/<作品>/<章节>` 后缀必须对应当前归属目录，目标文件须存在；不按文件名搜索，不接受 URI 或目录穿越。原元数据不批量重写，真正缺失的成功页仍按损坏处理，部分失败页保持可补全。小说沿用根目录加相对路径。
- Android 侧授权:API 30+ 走 `MANAGE_EXTERNAL_STORAGE`("所有文件访问"系统开关页,**不是**应用内运行时弹窗);API ≤29 期望退化到 `WRITE_EXTERNAL_STORAGE` 的运行时授权。两者都**必须**声明在 `android/app/src/main/AndroidManifest.xml` 的 `<uses-permission>` —— `permission_handler` 的 `determinePermissionStatus`/`requestPermissions` 会先查 manifest,缺声明时直接判定 `denied` 并 `continue`,不会调用 `launchSpecialPermission`,表现为点"保存位置"立刻提示"未授予存储权限"、无任何系统页或弹窗。选目录用 `file_picker`(`lib/utils/download_directory.dart`)。
  - 已知缺口:Android 10(API 29)下 `Permission.storage` 仅在 `WRITE_EXTERNAL_STORAGE` 已声明**且** `Environment.isExternalStorageLegacy()` 为真时才请求;当前未声明 `requestLegacyExternalStorage`,该分支 manifest names 为空,同样静默失败(API 24-28 不受影响)。

`_ReaderImageFileService`（`lib/pages/reader/reader_image_cache.dart`）按响应 `Cache-Control: max-age` 解析有效期，默认 7 天，`no-cache` 立即过期。

`NovelIllustrationCache.instance` 延迟创建独立 manager，按 URL 复用磁盘文件；同一 manager 的多个服务实例共享在途请求，完成/失败后释放字节。网络 miss 使用调用方的小说无凭据内容客户端，不复用漫画 fileService；缓存命中与写入前验证图片编码尺寸，坏项删除后重取，写入失败不阻断在线显示。清理递增 generation 并串行执行磁盘操作，旧在途请求不能回写已清缓存。在线插图缓存不纳入设置备份，清理不删除 `novel_text_cache_v1` 或 `novel_downloads`。

## 7. 备份/恢复（设置迁移）

`SettingsBackupService`（`lib/utils/settings_backup.dart`）通过 `BackupSchema`（`lib/backup/backup_category.dart`）执行**键名与类型白名单**，不是导出所有非缓存键：

- 分类包括设置、阅读历史、阅读统计、书签、账号和 AI 连接。默认只选择「设置」；账号与 AI 连接是敏感分类，须显式选择（兼容 API 的 `includeSensitive: true` 会加入这两类）。
- `SharedBackupPreferences` 从 `SecureCredentialStore` 读取有效主账号凭据，映射回备份协议的逻辑键 `user_token`、`saved_username`、`saved_password`、`saved_credentials`；`user_account_id` 与其他主账号资料也在账号白名单中。导出不会迁移或补写原记录。
- `secure_mirror_*` **物理键不直接导出**；普通设置备份也不导出上述主账号凭据。不能因为物理前缀未被登记，就认为显式选择「账号」时也不会导出主账号。
- 独立 `copy_account_v1` 记录、WebDAV 凭据、备份口令、回滚密钥及迁移标记均不在白名单；它们的正式键和旧裸键都不直接导出。`cache_*`、下载路径/队列、AI 会话/总结、其他未登记键同样排除。
- 导入只事务性替换选中的分类，不清空所有非缓存键。主账号凭据仍经 `SecureCredentialStore` 写入/清除，其他未选分类与独立 COPY 记录不得被改写。
- 恢复先暂停并排空运行时写入，再保存加密回滚日志、替换分类、重载内存，最后清除日志作为提交点；失败回滚，启动时可恢复未完成事务。`BackupCodec` 的 PBKDF2 / AES-GCM 备份文件加密与加密日志保持不变，`crypto`、`cryptography`、`cryptography_flutter` 仍有用途。
- 分类替换采用差异写入：只删除所选分类中备份缺失的键，新增/变化值直接覆盖，相同标量或同序字符串列表跳过，未选分类不动。主账号凭据仍经过凭据 writer 清理旧别名、写入退出/清空记录；账号列表使用原始记录替换，不合并被替换账号的兼容条目。回滚与启动恢复强制重写原值，不能把平台缓存中的相同值当成已落盘的证据。
- `SettingsBackupService.restore` 输出暂停、快照、回滚日志保存、差异写入、重载与日志清除的耗时，以及成功写入/删除和跳过数量；失败时包含回滚阶段耗时。控制台输出分段计时，本地日志 source 为 `backup.restore`，普通恢复为 info，耗时至少 2 秒或失败为 warning，仍遵循用户的日志开关与级别。计时上下文不含偏好值、凭据或路径。

### WebDAV 自动同步失效边界

`lib/backup/backup_settings.dart` 的 `BackupSettings.autoSyncRevision` 由备份页和自动同步服务共享，仅在内存中维护。写入连接、凭据、WebDAV 总开关、自动同步开关或时间窗口、分类、加密设置时立即使旧检查失效；写入期间不启动新检查。设备 ID、上传记录与同步结果的更新不改变版本。

`lib/backup/backup_auto_sync.dart` 的 `BackupAutoSyncService.checkNow` 在各异步阶段核对版本，失效后不再下载、发起恢复或记录同步结果。`lib/backup/backup_controller.dart` 的 `BackupController.restore` 在进入事务前做最后校验；已经开始的恢复仍按原有事务规则完成或回滚，不中途取消。

### WebDAV 备份保留规则

- `BackupSettings.retentionLimitKey`、`BackupSettings.selectedCategoriesKey` 与 `BackupSettings.autoAllowUnencryptedSensitiveKey` 均为本机偏好（`backup_*` 前缀），不随备份迁移；清除 WebDAV 连接时保留。`selectedCategoriesKey` 缺省默认全选 6 个分类，显式空列表表示全不选，未知枚举名自动忽略，本地手动、WebDAV 手动与定时备份共用；`autoAllowUnencryptedSensitiveKey` 缺省为 `false`，仅用于本机定时备份未加密上传敏感项的持久化确认（未确认前定时任务继续跳过敏感分类）。
- `retentionLimitKey` 缺失或为 0 表示不限，调整上限不删除文件。
- 应用内手动上传与定时上传的备份共用上限。只有上传成功后，才按当前 WebDAV 目录中应用生成的文件名识别备份、按创建时间删除最旧的。已改名的文件、其他命名的文件、临时文件及子目录不参与轮换，也不会下载以检查内容。本地文件不扫描、不计数、不删除。
- 始终保留刚上传的备份；若设备时钟回拨，不替删其他设备更新的备份。
- 远端列表支持多选，手动删除前一次确认。删除中断时，已删除的文件不回滚，未删除的仍可重试。

### 导入 / 清除后必须重载内存单例

导入只改 prefs,而多数单例用 `_loaded` / `_initialized` / 内存 `_cache` 守卫只在进程内加载一次——不重载就会「导入成功但不生效,重启才恢复」。

`reloadRuntimeSettings()`（`lib/utils/settings_reload.dart`）按分类重载 `UserManager`、`DownloadManager`、`AiSettings`、`AppLogger`、`ReadingStats`、`FontManager`、`BookmarkStore` 与 `NovelBookmarkStore`，并重新加载选中字体。普通重载各步骤独立容错；备份事务用 `strict: true` 把重载失败反馈给回滚流程。指定分类时账号初始化使用 `persistMigrations: false`，不能在恢复其他设置时顺带迁移或改写凭据。

调用点:`general_page`(导入 / 重置应用)、`cache_management`(删除单条 / 批量 / 分区)。

**新增一次性加载的单例时必须同步登记进去**,否则该设置又会变成「要重启才生效」。此类单例应提供 `reloadFromPrefs()` 之类的重载入口,而不是仅暴露 `@visibleForTesting` 的 reset 方法。

## 8. 新增存储的决策流程

1. **进程级临时数据** → 用页面 State Map 或 `Services` 单例；无需持久化。
2. **可丢弃的业务缓存（首页/详情/列表）** → 继承 `CachedRepository`，设 `cacheKey` + **明确 TTL**，走 `AppStorage.cache`（`cache_` 前缀）。
3. **按实体索引的历史/记录** → 直接写 SharedPreferences，沿用对应前缀（`reading_history_` 等），不带 `cache_` 前缀。
4. **用户偏好设置** → 加到对应子 store，归入前缀族，setter 调 `notifyListeners()`。
5. **敏感凭据** → 用 `SecureCredentialStore`（已接入 `UserManager.init()` 迁移，见 §4）。
6. **大文件（下载/图片/字体）** → 文件系统 + `path_provider`。

## 9. 轻小说与 EPUB 存储

- `novel_reading_history_<pathWord>`：本地卷、原始章节索引、段落位置；不使用漫画历史前缀，备份归入阅读历史。
- `comic_bookmark_groups_v1` / `novel_bookmark_groups_v1`：作品的书签组元数据。组内布尔字段 `pinned` 记录置顶状态，旧组缺少该字段时视为未置顶。状态随「书签」分类备份和恢复，删掉最后一条书签仍保留组头及其置顶状态。EPUB 多卷只登记一个代表卷的空组；书签页通过 `groupBookmarks` 的 `groupPathWord` 把已有各卷组在展示层映射为同一作品组头（包括旧版重复组头），不重写、合并或删除存储条目。作品级置顶、取消置顶、删除与撤销按映射后的组执行，涵盖所属卷组，其他作品与阅读历史不受影响。
- `novel_bookmarks_v1`：用户手动添加的轻小说书签，全量 JSON 列表（上限 500）；独立于 `novel_reading_history_`，不随缓存或阅读历史清理。按书、卷、原始章节索引和段落索引去重，精确保存段落 alignment；不保存正文地址/会话。通过 `NovelBookmarkStore` 串行读写，备份归入书签；EPUB 顶部书签只新增一个代表卷的空组，不创建段落条目；作品级删除/撤销仍可一次处理所属多个卷组，写入失败沿用两键补偿，不留下部分结果。恢复时暂停写入并由 `reloadRuntimeSettings()` 重载内存。
- `reader_novel_detail_list_layout` / `reader_novel_auto_locate_last_read_chapter`：`ReaderSettings` 持有的独立 `bool` 偏好，分别默认 `true` / `false`，记录小说详情列表布局与自动定位；在线、下载小说和 EPUB 共用，不与漫画自动定位开关联动。按真实 `bool` 类型进入「设置」备份，恢复由现有 `UserManager` 子 store 重载生效。卷排序、展开状态与目录在途请求只留在页面，不持久化。
- `reader_novel_settings_v1`：字号（10–48）、行距/段距、正文字体选择（空串跟随应用字体，`system` 为系统默认，其余为本地字体名）、预设/自定义 ARGB 背景与文字色和常亮偏好；对白总开关、共用的引号选择和浅深色对白样式保存在同一 JSON（`dialogueEnabled`、`dialogueQuotes`、`lightDialogueStyle`、`darkDialogueStyle`）。总开关缺失时默认开启，旧记录已保存的 `false` 保持关闭。引号列表缺失时使用 `「」` 和 `『』`；空列表表示不匹配。备份归入设置；配对区间仅存在章节身份的弱引用内存缓存，不写入正文缓存或偏好。
- `novel_status_overlay*`（`lib/models/novel_reader_status_settings.dart`）：轻小说阅读器状态组件的独立配置（开关/时间/网络/电量/章节名/页码/帧率段位、顺序、六位摆放、不透明度、前景/背景色）。与漫画侧 `reader_status_overlay*` 互不影响；首次初始化（无任何 `novel_status_overlay*` 键）时一次性继承漫画现值并由哨兵键 `novel_status_overlay_seeded` 固化。经 `UserManager.init` 加载与 `reloadRuntimeSettings()` 重载，备份归入设置。
- 阅读历史和阅读设置每次读取当前 prefs，无一次性数据快照，恢复备份后无需注册额外单例重载。EPUB 的全局「原书排版」开关保存于同一设置 JSON 的 `epubOriginalLayout`，缺失时默认关闭；关闭时，仅无法可靠重排的固定页回退原书视图。
- `cache_novel_*`：按主机/账号指纹区分的元数据缓存，明确 TTL。
- 应用支持目录 `novel_text_cache_v1`：整卷正文和对应目录的文件快照；缓存管理可单独清理，保留阅读历史。
- 应用文档目录 `novel_downloads`（非 iOS 可改到自定义目录，键 `download_novel_save_directory`）：**永久下载**，与上面的可清理正文缓存是两套存储。带版本清单 `manifest_v1.json`，每卷保存同一版本的原始 TXT + 目录快照、书籍/卷元数据与插图 URL 映射。**启动只做轻量探测**：读两级清单 JSON，对每个被索引文件做「存在且长度相符」检查（不读正文、不算摘要、不解析文本），据此区分「已完成 / 部分完成 / 待修复」；缺失或长度不符立即标为「待修复」。摘要与正文合法性在真正读取该卷时（`readVolumeSnapshot`/`readImageBytes`）惰性校验，不符则降级。这样启动耗时不随离线库体积增长。删除只作用于被索引、被探测过的文件。
- `download_novel_queue_state_v1`：小说未完成下载队列（版本、暂停标记、任务列表）。完整成功后只删除任务记录，本地文件保留；启动时依据探测结果清理遗留完成记录，缺失/损坏转待修复，失败/暂停/部分完成任务保留。只持久化稳定来源标识（`CopyAccountSession.id`，游客为 `guest`）与主机，**不保存 token**；账号或线路变化后未完成任务暂停。`download_novel_concurrency` 控制并发（1–4）。管理器初始化与续传在首帧之后后台进行，不阻塞 `runApp`。
- 清理边界：清正文缓存不动已下载内容；清下载不动阅读进度/历史/书签。退出账号不删除本机已下载内容。
- 本地 EPUB 使用应用私有文档目录 `epub_library_v1`，由 `EpubLibrary` 管理，与可清理缓存、下载目录独立。按原始文件 SHA-256 分目录保存解析数据，暂存成功后发布。复制条目保留 `source.epub`；链接仅在 `book.json` 保存 Android 持久 SAF URI、iOS 安全书签或 Windows 原路径，不保留 `source.epub`。链接读取正文与删除原件前均校验读权限与内容摘要；列表不访问外部文件。新导入在 `book.json` 记录系列、原始出版日期、出版社与纯文本简介；日期仅保留元数据，界面不展示。出版社和简介分别最多保留 512 / 4096 个 Unicode 码点，不执行或加载简介中的 HTML 资源。旧卷缺字段或已有侧车缺新字段时，只在工作 isolate 读取原副本的包元数据，把缺失字段补到可重建的 `series_v1.json`（最多 32 KiB）；用显式 `null` 记录无值，成功后不再探测，不读正文、不重算哈希，也不改旧记录和原文件。进度和书签沿用原有可备份的小说键。设置备份不含书籍、链接或文件权限，删除导入书不清除阅读记录。`LocalBookshelfState` 以本机 prefs 键 `local_bookshelf_collapsed_sections_v1` 保存折叠区枚举名列表，不进入备份分类。「书架 → 本地」的三个折叠区共享入口，但存储仍分别由漫画下载清单、小说下载清单与 `EpubLibrary` 管理，不合并、不按同名跨来源去重；`lib/providers/local_bookshelf_providers.dart` 的 `localBookshelfTotalProvider` 汇总下载清单与 EPUB 分组，不为下载数量额外扫描文件或读取每部漫画元数据。
- `local_bookshelf_epub_groups_v1`：`lib/repositories/epub_grouping_store.dart` 的 `EpubGroupingStore` 保存手动 EPUB 作品名、按原始 SHA-256 书籍 ID 排列的卷序与独立卷标记，prefs 实际类型为 `string`（版本化 JSON），归入备份「设置」，不属于缓存。手动覆盖优先，其余书籍才使用 `groupEpubBooks`；不修改 `book.json`、原件、断点或书签。读取不清理尚未导入或已删除的文件关联，支持备份先恢复、相同字节文件后重导；新卷不会按手动书名自动加入。写入串行，失败补偿原值；备份恢复通过 `SettingsBackupRuntime` 暂停并排空写入，`reloadRuntimeSettings` 验证当前数据并通知书架、计数、详情、历史与书签展示更新，不回写偏好。
- EPUB 新导入的 `index.json` 同时保存原书页与现有正文索引的映射；旧可重排书开启原书排版后惰性读取原文件。含固定页的书首次读取正文时，在工作 isolate 生成 `fixed_content_v1`（页到段落映射及提取的插画），暂存校验后发布，随该卷删除，不进入备份；原索引、正文快照、断点和书签不迁移。WebView 文档按当前章页生成。Windows 在用户临时目录为当前清洗后的 HTML 单独暂存一个文件，离开章页、失败或重试时清理，不进入书库或备份；移动端不写渲染文件。链接原件仅在应用私有暂存目录读取与校验，结束后清理，不发布整书副本。
- `secure_mirror_copy_account_v1`：`SecureCredentialStore` 在私有 prefs 中保存的独立拷贝会话及迁移/退出标记，兼容读取旧裸键 `copy_account_v1`。不导出到普通设置或账号分类备份；退出附加账号不得清除其他凭据键。通过认证但尚无资料的账号使用随机 `local:` 标识；`account_id` 固定后不随资料补全或 Token 更新变化。主账号的同一标识以 `user_account_id` 保存，归入敏感账号备份分类；它不是 Token 或 Token 指纹。
- 详细阅读/鉴权/下载边界见 [轻小说](novel.md)。
