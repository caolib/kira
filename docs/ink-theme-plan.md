# 漫绘全局主题开发计划

## 背景与目标

把已确认的 [「漫绘」HTML 稿](../build/previews/manga-theme-ink.html) 落到 Flutter，作为可随时切换的全局界面风格。保留 A 的章标和网点、B 的立体封面框、斜切按钮及爆炸更新标，增加 C 的随机手绘点缀。普通屏可正常使用，墨水屏沿用「减少动画」。原有「黑白」配色变体与默认界面不变。

## 并行执行方案（本轮仅写计划，等待用户明确开始）

采用 **1 个主控 + 7 个独立 Agent**。每个 Agent 有自己的 Herdr 终端、工作区根目录和 `HANDOFF.md`，不使用共享终端的后台子代理。以下工作区、派发、修改和验证均在用户要求实施后才开始。

### 分工与写入边界

| 角色 | 独占范围（含对应测试） | 交付与依赖 |
| --- | --- | --- |
| 主控 | `lib/main.dart`、跨模块集成测试、主工作区 | 锁定接口、分发只读依赖、整合和验收。持有主题选择和原主题构建逻辑，不让多个 Agent 同改入口。 |
| A 偏好与外观 | `lib/models/theme_settings.dart`、`lib/backup/backup_category.dart`、`lib/pages/appearance_page.dart`、`lib/settings/main_setting_entries.dart`、`lib/l10n/` | 独立完成 §1，含失败回退、搜索、备份往返。仅 A 运行本地化生成。 |
| B 主题与阅读隔离 | 新增 `lib/theme/ink_theme.dart`、`lib/routing/app_router.dart`、必要的阅读器主题边界 | 优先交付可编译的灰阶主题与读取接口，随后完成 §2 的 Material 控件和漫画、小说、EPUB 隔离。 |
| C 手绘与章标 | 新增 `lib/widgets/ink_illustration.dart`、`lib/widgets/ink_heading.dart`、`lib/widgets/section_header.dart`、`lib/widgets/settings_section.dart` | 先提供稳定选图、章标组件接口，再并行画图和接入通用标题；覆盖 §4 的缩放、重建和随机性测试。 |
| D 封面与角标 | `lib/widgets/comic_card_surface.dart`、`comic_cover_card.dart`、`novel_widgets.dart`、`update_badge.dart`、`lib/pages/home/home_cards.dart` | 还原硬影、爆炸标、未读标及封面 Hero；需要改书架父级裁剪时由 E 处理。`NovelEmptyView` 点缀由 D 调用 C 的组件。 |
| E 书架与弹层 | `lib/pages/bookshelf_page.dart`、`lib/pages/bookshelf/`、`lib/pages/novel_bookshelf_page.dart`、`lib/widgets/app_sheet.dart`、`ordering_tile.dart`、共用排序按钮 | 两类书架的 tab、工具栏、空状态、排序及弹层，复用 C、D，不重写手绘或角标。负责两类书架和弹层的页面回归。 |
| F 导航与低刷新 | `lib/routing/main_shell.dart`、`lib/widgets/comic_card_skeleton.dart`、其他确认需修正的浏览骨架 | 导航外观、交互与持续刷新核查；回归 `main_shell`、焦点、轮播及静态骨架。已有减动效路径不重复实现。 |
| G 状态与页面补齐 | `lib/theme/app_status_colors.dart`、`lib/theme/app_shadows.dart`、未分配的搜索/详情/个人/评论/下载/通知等显式样式调用点 | 先列出残留彩色与软影，再用 B 的主题标识适配。补充独立页面留白处的手绘，借用 C 的组件。不得批量替换颜色常量或触碰阅读内容。 |

每个文件只有一个写入者。表内省略目录的文件沿用该单元格前一个目录。新增调用点或测试先由主控登记归属；已分配文件中的跨模块需求交给原负责人。主控维护任务表（负责人、工作区、终端、基线、接口版本、交付、测试结果），Agent 不共同写一份进度文件。

### 启动、并行与合流

1. **准备同一起点。** 主控核对工作树和基线，保护用户已有变更。主工作区负责集成；各 Agent 从同一基线使用独立的本地 detached worktree，不新建任务分支，不提交或推送。每个终端从自己的工作区根目录启动，并确认 `$HC_TERMINAL_ID` 不同。预览位于被忽略的 `build/`，由主控提供主工作区中计划书和预览稿的绝对路径，供各 Agent 只读查看，不假设新工作区有预览或依赖缓存。缺少依赖时各自按项目规范安装并核对锁文件。
2. **同时派发 A–G。** 开工前确定 `ThemeSettings.interfaceStyle` 的枚举与持久化值、B 的 `InkTheme` 查询/构建及原主题恢复接口、C 的章标和手绘组件参数（稳定位置 ID、可用空间、可注入测试种子）。主题只在墨线上下文提供扩展，阅读器拿到原始 `ThemeData`，不通过全局偏好判断颜色。B、C 先交最小可用实现；其他人同时写本模块逻辑、测试或清点调用点，不等整组完工。
3. **按依赖交付。** 主控把 B 的接口快照分给 C–G，把 C 的组件快照分给 D、E、G；E 联调时再接 D 的封面和角标。依赖快照只读，测试时使用真实实现，不交付占位代码。接口变更由主控统一同步。资源不足时优先 B、C、A，余下按可用终端补位。每人完成即回传文件清单、改动、已跑命令、原样失败摘要和待联调项，不轮询或用 sleep 等待。
4. **增量整合。** 主控按文件归属接收差异和新增文件，排除借用的依赖快照、`HANDOFF.md` 和构建产物，确认未覆盖用户改动。A、B 就绪先接通入口，再合入 C、D、F、G 和依赖 C/D 的 E；能独立验证的模块随到随验。最终在主工作区按 §5 联合验收。独立环境通过不等于集成通过，未测项如实列出。

### 每个终端强制遵守 `next-continue`

**主控、A–G 和所有接棒会话均适用，无例外。** 每个 Agent 的首条任务消息都附上下面的指令，填入角色、实际工作区与计划绝对路径。若无法取得独立 Herdr 终端或独立工作区，先报告主控，不以共享 `HANDOFF.md` 或关闭其他人的 pane 代替。

> 先读取并遵守 `~/.claude/commands/next-continue.md`，再读取 `【主工作区绝对路径】/docs/ink-theme-plan.md` 和本工作区项目规范。你负责【角色】，只在【工作区绝对路径】的分配范围内改动。独立计数；助手/工具轮次到 78–80，或上下文接近 180K–200K tokens，任一满足即收尾，覆盖写本工作区根目录 `HANDOFF.md`。按规则用 `herdr-app` 和 `hc` 自动交接，保持本终端完整模型 ID 和 effort，向接棒者再次传递本规则、角色、工作区及交接文件绝对路径。确认新会话已在正确工作区工作后，只关闭自己的旧 pane。交付时回报主控，不提交、不推送。

- `HANDOFF.md` 必含五节：① 总目标与验收标准；② 精确文件、符号和已完成改动；③ 已运行命令、结果及原样错误摘要；④ 未完事项和接手第一步（1–3 条）；⑤ 约束和排雷结论。注明当前角色、基线、依赖快照、允许修改的文件和主控联系方式。主控另在自己的交接中保留全体任务表，接棒后不重复派发。
- 严格按命令文件执行：从 `$HC_TERMINAL_ID` 找自己的 pane，核对模型全名和 effort，用 `herdr-app do pane.split` 新开终端，按规则处理就绪提示与 `Select model`，用 `hc send --if idle` 发送接棒任务。用 `hc get` 确认 `working`，同步终端变更给主控后才关闭自己的旧 pane；失败保留原窗口和交接文件。不得用 `herdr` 或 `hc run` 建 pane。就绪检查仅用于交接，不轮询 Agent 进度。

## 1. 外观入口与偏好

- `lib/pages/appearance_page.dart` 在外观顶部用现有 `SettingAnchor` + `SelectTile` 增加「界面风格：默认 / 漫绘」，单列、双列及动态取色开启时均可见。浅色、深色、跟随系统独立生效；保留字体、字号、深色封面亮度、导航与动效设置。
- 墨线启用时隐藏暂不生效的配色变体、主题色、动态取色、AMOLED 纯黑和普通卡片阴影设置，不改写原值，切回默认完整恢复。`lib/settings/main_setting_entries.dart` 登记入口和「漫画风、墨水屏」等搜索词；搜索被隐藏项时，优先用 `SettingSearchPrerequisite` 引导到界面风格，默认模式保持原有前置逻辑。简繁 ARB 同步，运行 `flutter gen-l10n`。
- `lib/models/theme_settings.dart` 单独持有 `interface_style`（稳定字符串 `default` / `ink`），缺失或未知值回退默认。沿用 `initFromPrefs` 和 `UserManager` 的通知转发；写入成功仅通知一次，失败保持原选择并提示原因。`lib/backup/backup_category.dart` 的 `BackupSchema._stringKeys` 登记为设置，不变更其他偏好和旧备份协议。

## 2. 全局主题与阅读边界

- `lib/main.dart` 的 `_buildTheme` 保留原主题构建路径；新增 `lib/theme/ink_theme.dart`，用专用灰阶 `ColorScheme` 和 `ThemeExtension` 集中定义纸面、墨色、实底、线框和硬影。浅色用白纸近黑墨；深色用 `#171717` 底、`#D2D2D2` 主字、`#ABABAB` 次字、`#B5B5B5` 实底、`#898989` 边框、`#525252` 硬影，界面不使用刺眼纯白。按当前主题上下文识别风格，不靠颜色猜测。
- 在主题层覆盖页面、卡片、搜索框、标签、按钮、选择控件、菜单、对话框、底部弹层和提示条。`lib/theme/app_status_colors.dart`、`app_shadows.dart` 及显式着色调用点同步适配，核对搜索、详情、个人页、设置、评论、下载、通知等界面；成功、警告、错误和选中态用图标、文字或轮廓区分，不能只靠灰度。默认模式保留现有状态色与阴影。
- 不在根节点加灰阶滤镜。封面、横幅、头像、原图、插图和真实颜色样本保持内容原色，继续尊重 `CoverBrightnessFilter`。漫画、小说（含 EPUB）和独立看图通过 `ReaderTheme` 保留正文和图片的原主题，保持 `NovelReaderPalette.applyTo` 的原输入。阅读工具栏、听书控制条和看图操作通过 `ReaderToolbarStyle` 取用界面主题，不把漫绘配色应用到画布或正文。阅读设置、目录、书签菜单和朗读等弹层跟随应用界面风格。`showAppSheet` 统一从 `ReaderTheme.panelContextOf` 获取弹层上下文，直接打开的菜单和对话框使用同一入口。配色预览继续使用实际阅读色，不改变阅读参数或翻页行为。

## 3. 按预览还原关键界面

- **首页和书架**：`lib/widgets/section_header.dart`、`lib/pages/bookshelf_page.dart` 的分区标题和选中标签使用反白章标、短网点带和墨线。`lib/widgets/comic_card_surface.dart` 统一直角封面框与右下约 3px 无模糊实影；检查 `home/home_cards.dart`、`comic_cover_card.dart`、`novel_widgets.dart` 及独立封面入口，避免双框。保留单行书名、原有列数、`AppHero` 与点击区域，不照搬 HTML 示例数据或重排页面。
- **角标和操作**：`lib/widgets/update_badge.dart` 用微倾的双层爆炸形标「更新」，反差矩形标「未读」，漫画与轻小说共用。预留尖角和阴影空间，避免滚动裁剪及遮挡；不改 `resolveBookshelfReadState`。在 `lib/pages/bookshelf/bookshelf_toolbar.dart`、`lib/pages/novel_bookshelf_page.dart` 共用斜切硬影排序按钮。沿用 `showAppSheet`、`AppSheetHeader` 和 `OrderingTile`，用章标标题和带勾选的硬影选中行，保留关闭、拖拽、筛选与排序逻辑。
- **导航**：`lib/routing/main_shell.dart` 保留 GNav 胶囊、横向滑切、浮动/固定及所有标签模式。墨线下改用轮廓、实影和反白选中项，经典导航同步配色；不改路由、返回、焦点和安全区逻辑。

## 4. 随机手绘与低刷新

- 在 `lib/widgets/` 中用轻量 `CustomPainter` 复用预览的猫咪、爪印、流星，并扩充探头猫、睡猫、纸飞机、书本、墨笔等线稿。书架工具栏、首页分区、排序弹层保留特色点位，向搜索/详情分区、设置和空状态的实际留白延伸。每处最多一幅，不铺满背景，不插进封面或每张卡片。
- **随机但不闪动**：每次启动生成一次随机种子，结合页面和稳定位置标识选图、决定可选点位是否出现。相邻位置尽量错开，同一位置在滚动复用、刷新、切换明暗或重建时图案不跳变。无定时器、不写偏好；空间不足先隐藏，绘制不抢手势或读屏焦点。
- 风格不强制降动效。复用 `lib/utils/adaptive_motion.dart`、`AppHero` 和 `ShimmerShell`。`CrossfadeCarousel` 已在减少动画时停自动播放，保留手动操作并回归测试；对 `lib/widgets/comic_card_skeleton.dart` 等仍无条件持续刷新的浏览占位补静态路径。不改设备刷新率、不引入原生依赖。

## 5. 验证与验收

- 偏好、外观和搜索：扩展 `test/models/theme_settings_test.dart`、`test/pages/appearance_page_test.dart`、`test/settings/setting_search_index_test.dart` 等，验证默认与未知值、动态取色共存、即时切换/恢复、单次通知、失败回退、默认 prefs 重载。新增 `test/backup/` 往返用例，经真实 setter 写入并导出、解析、恢复、重载。
- 主题和组件：在 `test/theme/`、`test/widgets/` 覆盖明暗灰阶及对比度、非墨线回退、两种角标、排序、窄屏/大字号、固定种子下手绘稳定性、减少动画和阅读器隔离。用 `test/test_helpers.dart` 的 `wrapWithApp` 和凭据隔离。回归两类书架、弹层、轮播及 `main_shell` 滑切和焦点测试。
- 只格式化本次改动的 Dart 文件，运行 `flutter analyze --no-pub` 和相关 `flutter test --no-pub … --reporter compact`，不跑全量。若失败，先在干净工作区复核再判定回归。
- 对照 HTML 在 Android 窄屏和 Windows 宽屏检查首页、书架、排序弹层的浅色和深色，并走通外观切换 → 搜索/详情 → 漫画和小说阅读器 → 返回 → 切回默认。检查装饰不遮挡、状态可辨、阅读界面不变。已有运行实例看热重载和运行日志；未运行先征得同意再冷启动，未实测平台和墨水屏真机单列说明。
