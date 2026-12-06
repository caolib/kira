# Reusable Widget Patterns

抽取或新建可复用组件时（组件放 `lib/widgets/`），先确认下表场景是否已有既定组件 —— 每类都有定式，不要手搓替代品。

- **Skeleton/Shimmer**: Use `ShimmerBox` + `ShimmerShell` for loading states. Prefer `ComicCoverSkeletonGrid` or `ComicRowSkeletonList` for list placeholders. `ShimmerBox` must sit inside a `ShimmerShell` to animate.
- **Error states**: Use `ErrorRetryView` (box) or `SliverErrorRetryView` (in CustomScrollView). Provide `onRetry` callback. Inline banner-style errors (retry-all + dismiss, e.g. download center) are a different pattern — keep those bespoke.
- **Bottom sheets**: Build new sheets with `showAppSheet` / `AppSheet` (`lib/widgets/app_sheet.dart`). Modal sheets are centered with a default 640 dp width limit; when passing custom route constraints to `showModalBottomSheet`, keep `AppSheet.maxWidth` unless the sheet is intentionally full-screen. Sheets that must own their frame use `AppSheet.borderRadius` + `AppSheet.backgroundColor(cs)` + `AppSheetHandle()` — never hand-roll a 36x4 handle or a raw `Radius.circular(20/24)`.
- **Section headers**: Use `SectionHeader` (`lib/widgets/section_header.dart`) for "icon + 标题 (+ 更多)" rows; pass `trailing`/`onTap` for collapsible variants.
- **小说分卷目录**：在线、下载小说与 EPUB 共用 `NovelVolumeCatalog`（`lib/widgets/novel_volume_catalog.dart`），同一 sliver 支持卷网格 / 多卷展开的章节列表，按需加载目录、复用在途请求，保留原始章节及 EPUB 段落锚点，自动定位不要求离屏行已构建。工具栏使用来源分组胶囊与漫画同款紧凑按钮，不重复分卷标题；按钮样式复用 `chapterListActionStyle`（`lib/widgets/chapter_list_action_style.dart`），边框颜色与应用 `OutlinedButton` / `SegmentedButton` 主题统一。
- **本地小说详情**：复用 `LocalNovelDetailLayout` / `LocalNovelDetailHeader`（`lib/widgets/local_novel_detail_layout.dart`）和 `NovelVolumeCatalog`；头部通过 `metadataTags` 添加与作者同款的 `InfoChip`，只展示已有信息。百分比用 `localNovelProgressPercent` 与续读按钮保持一致；`LocalNovelResumeButton.locationName` 接收位置标签，EPUB 用章节名，下载小说保留卷名。
- **作品简介**：漫画与 EPUB 复用受控 `BookBrief`（`lib/widgets/book_brief.dart`），13dp 正文、`onSurfaceVariant`，默认三行，点击正文展开 / 收起，不用评论式「展开全文」按钮。展开状态与横屏自动展开策略由页面持有；切换 EPUB 简介来源时重置状态，缺失简介不占位。
- **Collapsible content**: Use `CollapsibleContent` (`lib/widgets/collapsible_content.dart`) to preserve child state across expand/collapse. It disables hidden input/focus/semantics and settles immediately when reduced motion is enabled; use `ReaderSettingsFold` for a complete reader-settings group.
- **Cover images**: Use `CoverImage` (`lib/widgets/cover_image.dart`) for any network cover. It owns the fixed background, placeholder→image one-way fade-in, and reduced-motion handling; pass `placeholder` / `errorWidget` only when a page needs a custom tile. Never hand-write `CachedNetworkImage` fade params for covers.
- **Cover placeholders**: Use `CoverPlaceholder()` / `CoverPlaceholder.error()` for the default cover placeholder/error boxes.
- **Cover multi-selection**: Use `CoverSelectionBadge` on the cover; the card itself handles taps and selection semantics.
- **Cover Hero flight**: Use `AppHero` (`lib/widgets/app_hero.dart`) instead of raw `Hero` so the flight is skipped when「减少动画」is on.
- **Generic list pages**: Use `LocalContentListPage` with the `LocalContentEntry` interface + per-domain adapters; the comic one lives in `lib/widgets/local_content_list_page.dart`, the novel one is `NovelLocalContentEntry` in `lib/pages/local_novels_page.dart` — follow that pattern rather than widening the widget.
- **本地书架折叠区**：`LocalBookshelfPage`（`lib/pages/local_bookshelf_page.dart`）在同一个滚动视图中展示「漫画 / 轻小说 / 本地导入」，标题参考首页折叠区。`CollapsibleContent.sliver` 收起时不占滚动空间，保留已挂载内容状态。各来源列表、详情与操作仍由 `LocalComicsPage`、`LocalNovelsPage`、`EpubLibraryPage` 提供；右下角导入 FAB 随底栏避让，即使导入区收起也可使用。
- **书签组头**：漫画与轻小说共用 `BookmarkGroupHeader`（`lib/widgets/bookmark_group_header.dart`）。组头左滑露出置顶和删除，点右侧进度独立续读；不要给组内单条套这个组件，单条仍左滑直接删除。EPUB 多卷的组头由 `groupBookmarks` 的 `groupPathWord` 在展示层映射到当前 `EpubBookGroup`，不按同名猜测，也不改写存储中的各卷组。
- **Login expired**: Use `showLoginExpiredDialog(context, content: …)` from `lib/widgets/login_expired_dialog.dart` — pass the page-specific copy; do not hand-roll the AlertDialog.
