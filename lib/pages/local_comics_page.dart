import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../models/comic.dart' as comic_model;
import '../models/comic.dart' hide Theme;
import '../models/reader_settings.dart';
import '../routing/app_router.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/cover_brightness_filter.dart';
import '../utils/download_manager.dart';
import '../utils/network_error.dart';
import '../utils/reading_history.dart';
import '../utils/time_format.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/chapter_list_action_style.dart';
import '../widgets/comic_info_chips.dart';
import '../widgets/fab_frame.dart';
import '../widgets/local_content_list_page.dart';
import 'comic_detail_page.dart'
    show comicDetailUsesTwoPane, comicDetailInfoPaneWidth, chapterTileExtent;

class LocalComicsPage extends StatefulWidget {
  final bool embedded;
  final bool asSliver;
  final Widget? trailingAction;
  final DownloadManager? downloads;

  const LocalComicsPage({
    super.key,
    this.embedded = false,
    this.asSliver = false,
    this.trailingAction,
    this.downloads,
  }) : assert(!asSliver || embedded);

  @override
  State<LocalComicsPage> createState() => _LocalComicsPageState();
}

class _LocalComicsPageState extends State<LocalComicsPage> {
  late final _downloads = widget.downloads ?? DownloadManager();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LocalContentListPage(
      embedded: widget.embedded,
      asSliver: widget.asSliver,
      trailingAction: widget.trailingAction,
      title: l10n.localComicsTitle,
      emptyTitle: l10n.noLocalComicsTitle,
      emptySubtitle: l10n.noLocalComicsSubtitle,
      downloadFolderName: 'comic_downloads',
      downloadFolderPath: () => _downloads.rootPath,
      customDownloadFolderPath: () => _downloads.customSaveDirectory,
      deleteDialogTitle: l10n.deleteLocalComicsTitle,
      deleteDialogContent: l10n.deleteLocalComicsContent,
      deleteToastPrefix: l10n.deleteToastPrefix,
      deleteToastSuffix: l10n.deleteToastSuffixComic,
      heroTagPrefix: 'local_comics',
      gridAspectRatio: 0.58,
      unitLabel: l10n.chapterUnit,
      downloadManager: _downloads,
      initDownloads: _downloads.init,
      getLocalItems: () => _downloads
          .localComics()
          .map((entry) => ComicLocalContentEntry(entry))
          .toList(),
      deleteLocalItems: (pathWords) => _downloads.deleteLocalComics(pathWords),
      onOpenDetail: (context, pathWord) => context.pushNamed(
        AppRoutes.localComicDetail,
        pathParameters: {'pathWord': pathWord},
      ),
    );
  }
}

class LocalComicDetailPage extends StatefulWidget {
  final String pathWord;
  final DownloadManager? downloads;

  const LocalComicDetailPage({
    super.key,
    required this.pathWord,
    this.downloads,
  });

  @override
  State<LocalComicDetailPage> createState() => _LocalComicDetailPageState();
}

class _LocalComicDetailPageState extends State<LocalComicDetailPage> {
  static const _continueReadingNameMaxLength = 10;
  static const _nextChapterNameMaxLength = 10;
  static const _locateBottomPadding = 80.0;

  late final _downloads = widget.downloads ?? DownloadManager();
  final _readerSettings = ReaderSettings();
  final _chapterGridKey = GlobalKey();
  final Set<String> _selectedChapterIds = {};
  bool _selectionMode = false;
  bool _deleting = false;
  bool _reversed = true;
  bool _didPopAfterDeletion = false;
  bool _briefExpanded = false;
  bool _savingAutoLocate = false;
  String? _selectedGroup;
  String? _historyGroup;
  int _locateRequest = 0;
  String? _locateHighlightedId;
  Timer? _locateHighlightTimer;
  String? _lastBrowseId;
  String? _lastBrowseName;
  int _lastBrowsePage = 1;
  int _lastBrowseTotalPage = 0;
  Set<String> _readChapterUuids = const <String>{};

  @override
  void initState() {
    super.initState();
    _downloads.addListener(_handleChanged);
  }

  @override
  void dispose() {
    _locateHighlightTimer?.cancel();
    _downloads.removeListener(_handleChanged);
    super.dispose();
  }

  void _handleChanged() {
    if (!mounted) return;
    final info = _downloads.getLocalComicInfo(widget.pathWord);
    final chapters = _downloads.downloadedChapters(widget.pathWord);
    if (info == null || chapters.isEmpty) {
      if (_didPopAfterDeletion) return;
      _didPopAfterDeletion = true;
      Navigator.pop(context);
      return;
    }
    _selectedChapterIds.retainAll({
      for (final chapter in chapters)
        if (chapter.chapterGroup == _selectedGroup) chapter.chapterUuid,
    });
    if (_selectedChapterIds.isEmpty) {
      _selectionMode = false;
    }
    setState(() {});
  }

  Future<void> _loadHistory({
    String? group,
    bool locateAfterLoad = false,
  }) async {
    final targetGroup = group ?? _selectedGroup ?? ReadingHistory.defaultGroup;
    final record = await ReadingHistory.get(
      widget.pathWord,
      group: targetGroup,
    );
    if (!mounted || targetGroup != _selectedGroup) return;
    setState(() {
      _lastBrowseId = record?.chapterUuid;
      _lastBrowseName = record?.chapterName;
      _lastBrowsePage = record?.page ?? 1;
      _lastBrowseTotalPage = record?.totalPage ?? 0;
      _readChapterUuids = <String>{...?record?.readChapterUuids};
    });
    if (locateAfterLoad) _scheduleLastReadLocation();
  }

  void _reloadHistoryAfterReading() {
    unawaited(
      _loadHistory(
        group: _selectedGroup,
        locateAfterLoad: _readerSettings.autoLocateLastReadChapter,
      ),
    );
  }

  void _selectGroup(String group) {
    if (group == _selectedGroup) return;
    _locateRequest++;
    _locateHighlightTimer?.cancel();
    setState(() {
      _selectedGroup = group;
      _selectedChapterIds.clear();
      _historyGroup = group;
      _lastBrowseId = null;
      _lastBrowseName = null;
      _lastBrowsePage = 1;
      _lastBrowseTotalPage = 0;
      _readChapterUuids = const <String>{};
      _locateHighlightedId = null;
    });
    unawaited(
      _loadHistory(
        group: group,
        locateAfterLoad: _readerSettings.autoLocateLastReadChapter,
      ),
    );
  }

  DownloadedChapterSummary? _chapterByUuid(String id) {
    for (final entry in _downloads.downloadedChaptersGrouped(widget.pathWord)) {
      if (entry.group != _selectedGroup) continue;
      for (final chapter in entry.chapters) {
        if (chapter.chapterUuid == id) return chapter;
      }
    }
    return null;
  }

  Future<void> _toggleAutoLocate() async {
    if (_savingAutoLocate) return;
    final enabled = !_readerSettings.autoLocateLastReadChapter;
    setState(() => _savingAutoLocate = true);
    try {
      await _readerSettings.setAutoLocateLastReadChapter(enabled);
      if (!mounted) return;
      if (enabled) {
        _scheduleLastReadLocation();
      } else {
        _locateRequest++;
        _locateHighlightTimer?.cancel();
        if (_locateHighlightedId != null) {
          setState(() => _locateHighlightedId = null);
        }
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'local_comic.auto_locate',
        ),
      );
      if (!mounted) return;
      showToast(
        context,
        NetworkError.message(error, l10n: AppLocalizations.of(context)),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _savingAutoLocate = false);
    }
  }

  void _scheduleLastReadLocation() {
    final id = _lastBrowseId;
    if (id == null ||
        !_readerSettings.autoLocateLastReadChapter ||
        _selectionMode ||
        _chapterByUuid(id) == null) {
      return;
    }
    final request = ++_locateRequest;
    final group = _selectedGroup;
    bool isCurrent() =>
        mounted &&
        request == _locateRequest &&
        _readerSettings.autoLocateLastReadChapter &&
        _lastBrowseId == id &&
        _selectedGroup == group &&
        !_selectionMode &&
        (ModalRoute.of(context)?.isCurrent ?? true);

    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!isCurrent()) return;
      // 下一帧再定位，等网格与底栏完成布局，避免目标卡片高度未定。
      binding.addPostFrameCallback((_) {
        if (isCurrent()) unawaited(_locateLastReadChapter(id, isCurrent));
      });
      binding.scheduleFrame();
    });
  }

  Future<void> _locateLastReadChapter(
    String id,
    bool Function() isCurrent,
  ) async {
    final gridContext = _chapterGridKey.currentContext;
    final grid = gridContext?.findRenderObject();
    if (gridContext == null || grid is! RenderSliverGrid || !grid.attached) {
      return;
    }
    final position = Scrollable.maybeOf(
      gridContext,
      axis: Axis.vertical,
    )?.position;
    if (position == null || !position.hasContentDimensions) return;

    final reversed = _reversed;
    final group = _selectedGroup;
    final chapters = _downloads
        .downloadedChaptersGrouped(widget.pathWord)
        .where((entry) => entry.group == group)
        .expand((entry) => entry.chapters)
        .toList(growable: false);
    final displayChapters = reversed
        ? chapters.reversed.toList(growable: false)
        : chapters;
    final index = displayChapters.indexWhere(
      (chapter) => chapter.chapterUuid == id,
    );
    if (index < 0) return;
    // 使用网格实际布局计算目标行，不要求离屏卡片已构建。
    final tile = grid.gridDelegate
        .getLayout(grid.constraints)
        .getGeometryForChildIndex(index);
    final gridStart = RenderAbstractViewport.of(
      grid,
    ).getOffsetToReveal(grid, 0).offset;
    final visibleExtent = (position.viewportDimension - _locateBottomPadding)
        .clamp(0.0, position.viewportDimension);
    final top = gridStart + tile.scrollOffset;
    final bottom = top + tile.mainAxisExtent;
    final current = position.pixels;
    if (top < current || bottom > current + visibleExtent) {
      final inset = ((visibleExtent - tile.mainAxisExtent) / 2).clamp(
        0.0,
        position.viewportDimension,
      );
      final offset = (top - inset).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      final duration = adaptiveDuration(
        context,
        const Duration(milliseconds: 240),
      );
      if (duration == Duration.zero) {
        position.jumpTo(offset);
      } else {
        await position.animateTo(
          offset,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
      // 手势打断滚动、切换分组或排序时，不在旧位置高亮。
      if (!gridContext.mounted ||
          !isCurrent() ||
          _reversed != reversed ||
          !identical(_chapterGridKey.currentContext, gridContext) ||
          (position.pixels - offset).abs() > 1) {
        return;
      }
    }

    _locateHighlightTimer?.cancel();
    setState(() => _locateHighlightedId = id);
    _locateHighlightTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _locateHighlightedId = null);
    });
  }

  bool get _isLastBrowseComplete {
    if (_lastBrowseTotalPage <= 0) return false;
    final unreadThreshold = _lastBrowseTotalPage <= 1
        ? 1
        : _lastBrowseTotalPage - 1;
    return _lastBrowsePage >= unreadThreshold;
  }

  String _continueReadingLabel() {
    final name = _truncateContinueReadingName(_lastBrowseName ?? '');
    if (_lastBrowseTotalPage > 1) {
      return name.isEmpty
          ? '$_lastBrowsePage/$_lastBrowseTotalPage'
          : '$name · $_lastBrowsePage/$_lastBrowseTotalPage';
    }
    return name;
  }

  String _truncateContinueReadingName(String name) =>
      _truncateChapterName(name, maxLength: _continueReadingNameMaxLength);

  String _truncateNextChapterName(String name) =>
      _truncateChapterName(name, maxLength: _nextChapterNameMaxLength);

  String _truncateChapterName(String name, {required int maxLength}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '';
    final chars = trimmed.characters;
    if (chars.length <= maxLength) return trimmed;
    return '${chars.take(maxLength).toString()}...';
  }

  /// 在已下载章节中查找当前章节的下一章，未找到返回 null
  DownloadedChapterSummary? _findNextDownloadedChapter(
    List<DownloadedChapterSummary> chapters,
  ) {
    if (_lastBrowseId == null) return null;
    final index = chapters.indexWhere(
      (item) => item.chapterUuid == _lastBrowseId,
    );
    if (index < 0 || index + 1 >= chapters.length) return null;
    return chapters[index + 1];
  }

  /// 将 group key 映射为显示名（默认分组显示「本地」，其余优先取漫画分组表）。
  String _groupDisplayName(Comic comic, String group) {
    if (group == ReadingHistory.defaultGroup) {
      return AppLocalizations.of(context)!.historyModeLocal;
    }
    final named = comic.groups?[group]?.name;
    if (named != null && named.trim().isNotEmpty) return named;
    return group;
  }

  void _openAuthorWorks(comic_model.Author author) {
    final authorPathWord = author.pathWord.trim();
    if (authorPathWord.isEmpty) {
      showToast(
        context,
        AppLocalizations.of(context)!.comicDetailAuthorUnavailable,
        isError: true,
      );
      return;
    }

    final authorName = author.name.trim().isEmpty
        ? authorPathWord
        : author.name.trim();
    context.pushNamed(
      AppRoutes.ranking,
      extra: RankingExtra(
        authorPathWord: authorPathWord,
        authorName: authorName,
      ),
    );
  }

  void _openThemeWorks(comic_model.Theme theme) {
    final themePathWord = theme.pathWord.trim();
    if (themePathWord.isEmpty) {
      showToast(
        context,
        AppLocalizations.of(context)!.comicDetailThemeUnavailable,
        isError: true,
      );
      return;
    }

    final themeName = theme.name.trim().isEmpty
        ? themePathWord
        : theme.name.trim();
    context.pushNamed(
      AppRoutes.ranking,
      extra: RankingExtra(themePathWord: themePathWord, themeName: themeName),
    );
  }

  Widget _buildGroupSegments(
    Comic comic,
    List<({String group, List<DownloadedChapterSummary> chapters})> grouped,
    ColorScheme cs, {
    bool expanded = false,
  }) {
    return SegmentedButton<String>(
      key: const ValueKey('local-comic-group'),
      showSelectedIcon: false,
      expandedInsets: expanded ? EdgeInsets.zero : null,
      segments: grouped
          .map(
            (e) => ButtonSegment(
              value: e.group,
              label: Text(
                '${_groupDisplayName(comic, e.group)}(${e.chapters.length})',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          )
          .toList(),
      selected: {_selectedGroup!},
      onSelectionChanged: (v) => _selectGroup(v.first),
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: WidgetStatePropertyAll(
          BorderSide(color: controlOutlineColor(cs)),
        ),
      ),
    );
  }

  Widget _buildChapterListActions(ColorScheme cs) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [_buildSortButton(cs), _buildAutoLocateButton(cs)],
    ),
  );

  Widget _buildSortButton(ColorScheme cs) {
    final l10n = AppLocalizations.of(context)!;
    return FilledButton.tonal(
      key: const ValueKey('local-comic-sort'),
      onPressed: () => setState(() => _reversed = !_reversed),
      style: chapterListActionStyle(cs),
      child: Tooltip(
        message: _reversed ? l10n.sortReverse : l10n.sortNormal,
        child: Icon(
          _reversed ? AppGlyph.descending : AppGlyph.ascending,
          size: AppIconSize.lg,
        ),
      ),
    );
  }

  Widget _buildAutoLocateButton(ColorScheme cs) => ListenableBuilder(
    listenable: _readerSettings,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context)!;
      final enabled = _readerSettings.autoLocateLastReadChapter;
      return Tooltip(
        message: enabled
            ? l10n.comicDetailDisableAutoLocate
            : l10n.comicDetailEnableAutoLocate,
        child: Semantics(
          toggled: enabled,
          child: FilledButton.tonal(
            key: const ValueKey('local-comic-locate'),
            onPressed: _savingAutoLocate ? null : _toggleAutoLocate,
            style: chapterListActionStyle(cs, active: enabled),
            child: Icon(
              enabled ? AppGlyph.locate : AppGlyph.locateOff,
              size: AppIconSize.lg,
            ),
          ),
        ),
      );
    },
  );

  /// 渲染当前选中分组的章节网格。
  Widget _buildSelectedGroupChapterSliver(
    List<DownloadedChapterSummary> groupChapters,
    Comic comic,
    ColorScheme cs,
    TextTheme tt,
  ) {
    final displayChapters = _reversed
        ? groupChapters.reversed.toList()
        : groupChapters;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverGrid(
        key: _chapterGridKey,
        delegate: SliverChildBuilderDelegate((_, index) {
          final chapter = displayChapters[index];
          final selected = _selectedChapterIds.contains(chapter.chapterUuid);
          final isLastRead = _lastBrowseId == chapter.chapterUuid;
          final isRead = _readChapterUuids.contains(chapter.chapterUuid);
          return _LocalChapterCard(
            summary: chapter,
            selected: selected,
            isLastRead: isLastRead,
            isLocateHighlighted:
                isLastRead && _locateHighlightedId == chapter.chapterUuid,
            isRead: isRead,
            selectionMode: _selectionMode,
            onRetry: () => _retryChapter(chapter.chapterUuid),
            onTap: () {
              if (_selectionMode) {
                setState(() {
                  if (selected) {
                    _selectedChapterIds.remove(chapter.chapterUuid);
                  } else {
                    _selectedChapterIds.add(chapter.chapterUuid);
                  }
                  if (_selectedChapterIds.isEmpty) {
                    _selectionMode = false;
                  }
                });
                return;
              }
              context
                  .pushNamed(
                    AppRoutes.reader,
                    pathParameters: {
                      'pathWord': widget.pathWord,
                      'chapterUuid': chapter.chapterUuid,
                    },
                    extra: ReaderExtra(
                      comicName: comic.name,
                      group: _selectedGroup,
                      chapterName: chapter.chapterName,
                    ),
                  )
                  .then((_) => _reloadHistoryAfterReading());
            },
            onLongPress: () => setState(() {
              _selectionMode = true;
              _selectedChapterIds.add(chapter.chapterUuid);
            }),
          );
        }, childCount: displayChapters.length),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 120,
          mainAxisExtent: chapterTileExtent(
            MediaQuery.textScalerOf(context).scale(1),
          ),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
      ),
    );
  }

  Future<void> _deleteSelected() async {
    if (_deleting || _selectedChapterIds.isEmpty) return;
    final ids = Set<String>.unmodifiable(_selectedChapterIds);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _deleting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.deleteLocalChaptersTitle),
          content: Text(l10n.deleteChaptersConfirm(ids.length)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
      if (!mounted ||
          confirmed != true ||
          !_selectedChapterIds.containsAll(ids)) {
        return;
      }

      await _downloads.deleteChapters(widget.pathWord, ids);
      if (mounted) showToast(context, l10n.deletedChaptersCount(ids.length));
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'local_comic.delete_chapters',
        ),
      );
      if (mounted) {
        showToast(
          context,
          NetworkError.message(error, l10n: l10n),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _retryChapter(String chapterUuid) async {
    final l10n = AppLocalizations.of(context)!;
    final queued = await _downloads.retryChapter(widget.pathWord, chapterUuid);
    if (!mounted) return;
    if (queued) showToast(context, l10n.retryButton);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final info = _downloads.getLocalComicInfo(widget.pathWord);
    final grouped = _downloads.downloadedChaptersGrouped(widget.pathWord);

    if (info == null || grouped.isEmpty) {
      return const Scaffold(body: Center(child: AppLoadingIndicator()));
    }

    final comic = info.comic;

    // 分组排序：默认分组固定置顶，其余按漫画分组表定义顺序，
    // 未登记在 groups 中的分组追加到末尾（按章节数倒序次要排序）。
    final groupOrder = comic.groups?.keys.toList(growable: false) ?? const [];
    int groupRank(String g) {
      if (g == ReadingHistory.defaultGroup) return -1;
      final idx = groupOrder.indexOf(g);
      return idx == -1 ? groupOrder.length : idx;
    }

    grouped.sort((a, b) {
      final ra = groupRank(a.group);
      final rb = groupRank(b.group);
      if (ra != rb) return ra.compareTo(rb);
      return b.chapters.length.compareTo(a.chapters.length);
    });

    // 初始化/校正当前选中分组：保持上次选择，否则回退到第一个分组。
    final (group: selectedGroup, chapters: selectedGroupChapters) = grouped
        .firstWhere(
          (entry) => entry.group == _selectedGroup,
          orElse: () => grouped.first,
        );
    _selectedGroup = selectedGroup;
    final nextChapter = _findNextDownloadedChapter(selectedGroupChapters);

    // 首次进入或删除导致分组变化时，按当前分组重新读取阅读记录。
    if (_historyGroup != selectedGroup) {
      _historyGroup = selectedGroup;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _historyGroup != selectedGroup ||
            _selectedGroup != selectedGroup) {
          return;
        }
        unawaited(
          _loadHistory(
            group: selectedGroup,
            locateAfterLoad: _readerSettings.autoLocateLastReadChapter,
          ),
        );
      });
    }

    final l10n = AppLocalizations.of(context)!;
    // 宽屏（横屏/宽窗口）与漫画详情页同款双栏：左侧封面信息 + 简介，
    // 右侧章节标题/分组/网格，避免宽屏下内容被整行拉满。
    final size = MediaQuery.sizeOf(context);
    final isWide = comicDetailUsesTwoPane(size);
    final authors = comic.authors
        .where((author) => author.name.trim().isNotEmpty)
        .toList();

    final infoSlivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          // 信息卡与漫画详情页同款：作者/状态/地区/主题 chips、热度、更新时间；
          // 以下载的 comic.json 实际包含的字段为准，缺失的行不显示。
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: AppRadius.mdR,
                child: SizedBox(
                  width: 120,
                  height: 160,
                  child:
                      info.coverPath != null &&
                          File(info.coverPath!).existsSync()
                      ? CoverBrightnessFilter(
                          child: Image.file(
                            File(info.coverPath!),
                            fit: BoxFit.cover,
                          ),
                        )
                      : Container(
                          color: cs.surfaceContainerHighest,
                          child: Icon(
                            AppGlyph.brokenCover,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (authors.isNotEmpty ||
                        comic.status != null ||
                        comic.region != null ||
                        comic.themes.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final author in authors)
                            AuthorChip(
                              author: author,
                              onTap: () => _openAuthorWorks(author),
                            ),
                          if (comic.status != null)
                            InfoChip(
                              icon: AppGlyph.recent,
                              label: comic.status!['display']?.toString() ?? '',
                              color: cs.primaryContainer,
                              textColor: cs.onPrimaryContainer,
                            ),
                          if (comic.region != null)
                            InfoChip(
                              icon: AppGlyph.region,
                              label: comic.region!['display']?.toString() ?? '',
                              color: cs.secondaryContainer,
                              textColor: cs.onSecondaryContainer,
                            ),
                          for (final theme in comic.themes)
                            ThemeChip(
                              theme: theme,
                              onTap: () => _openThemeWorks(theme),
                              color: cs.tertiaryContainer,
                              textColor: cs.onTertiaryContainer,
                            ),
                        ],
                      ),
                    if (comic.popular > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(AppGlyph.heat, size: 14, color: cs.primary),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            formatPopularCount(context, comic.popular),
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (comic.datetimeUpdated != null &&
                        comic.datetimeUpdated!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            AppGlyph.updated,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            TimeFormat.relativeOf(comic.datetimeUpdated!, l10n),
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      if (comic.brief != null && comic.brief!.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            // 与漫画详情页一致：竖屏默认折叠 3 行，点击展开/收起；
            // 宽屏左栏空间充裕，默认展开。
            child: Builder(
              builder: (context) {
                final expanded =
                    _briefExpanded ||
                    comicDetailUsesTwoPane(MediaQuery.sizeOf(context));
                return GestureDetector(
                  onTap: () => setState(() => _briefExpanded = !_briefExpanded),
                  child: Text(
                    comic.brief!,
                    maxLines: expanded ? null : 3,
                    overflow: expanded ? null : TextOverflow.ellipsis,
                    style: tt.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
    ];

    final chapterSlivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: grouped.length == 1
                    ? _buildGroupSegments(comic, grouped, cs, expanded: true)
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: _buildGroupSegments(comic, grouped, cs),
                      ),
              ),
              _buildChapterListActions(cs),
            ],
          ),
        ),
      ),
      _buildSelectedGroupChapterSliver(selectedGroupChapters, comic, cs, tt),
    ];

    final Widget bodyContent;
    if (isWide) {
      final leftWidth = comicDetailInfoPaneWidth(size);
      bodyContent = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: leftWidth,
            child: CustomScrollView(slivers: infoSlivers),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: cs.outlineVariant.withValues(alpha: 0.6),
          ),
          Expanded(child: CustomScrollView(slivers: chapterSlivers)),
        ],
      );
    } else {
      bodyContent = CustomScrollView(
        slivers: [...infoSlivers, ...chapterSlivers],
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(
          _selectionMode
              ? l10n.selectedCount(_selectedChapterIds.length, l10n.chapterUnit)
              : comic.name,
        ),
        actions: [
          if (!_selectionMode)
            IconButton(
              onPressed: () => context.pushNamed(
                AppRoutes.comicDetail,
                pathParameters: {'pathWord': widget.pathWord},
                extra: ComicDetailExtra(initialComic: comic),
              ),
              icon: const Icon(AppGlyph.region),
              tooltip: l10n.viewOnlineDetail,
            ),
          if (!_selectionMode)
            IconButton(
              onPressed: () => setState(() => _selectionMode = true),
              icon: const Icon(AppGlyph.checklist),
              tooltip: l10n.manageChapters,
            ),
          if (_selectionMode) ...[
            IconButton(
              onPressed: () => setState(() {
                _selectedChapterIds
                  ..clear()
                  ..addAll(
                    selectedGroupChapters.map((item) => item.chapterUuid),
                  );
              }),
              icon: const Icon(AppGlyph.selectAll),
              tooltip: l10n.selectAll,
            ),
            IconButton(
              onPressed: _deleting || _selectedChapterIds.isEmpty
                  ? null
                  : _deleteSelected,
              icon: const Icon(AppGlyph.delete),
              color: InkTheme.maybeOf(context)?.danger,
              tooltip: l10n.deleteButton,
            ),
            IconButton(
              onPressed: () => setState(() {
                _selectionMode = false;
                _selectedChapterIds.clear();
              }),
              icon: const Icon(AppGlyph.close),
              tooltip: l10n.cancelButton,
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          bodyContent,
          if (_lastBrowseId != null)
            Positioned(
              right: 16,
              bottom: 16,
              child: Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: [
                  if (nextChapter != null && _isLastBrowseComplete)
                    FabFrame(
                      child: FloatingActionButton.extended(
                        heroTag: 'local_next_chapter',
                        onPressed: () => context
                            .pushNamed(
                              AppRoutes.reader,
                              pathParameters: {
                                'pathWord': widget.pathWord,
                                'chapterUuid': nextChapter.chapterUuid,
                              },
                              extra: ReaderExtra(
                                comicName: comic.name,
                                group: selectedGroup,
                                chapterName: nextChapter.chapterName,
                              ),
                            )
                            .then((_) => _reloadHistoryAfterReading()),
                        icon: const Icon(AppGlyph.next, size: 20),
                        label: Text(
                          _truncateNextChapterName(nextChapter.chapterName),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  FabFrame(
                    child: FloatingActionButton.extended(
                      heroTag: 'local_continue_reading',
                      onPressed: () => context
                          .pushNamed(
                            AppRoutes.reader,
                            pathParameters: {
                              'pathWord': widget.pathWord,
                              'chapterUuid': _lastBrowseId!,
                            },
                            extra: ReaderExtra(
                              comicName: comic.name,
                              group: selectedGroup,
                              chapterName: _lastBrowseName ?? '',
                              initialPage: _lastBrowsePage,
                            ),
                          )
                          .then((_) => _reloadHistoryAfterReading()),
                      icon: const Icon(AppGlyph.play, size: 20),
                      label: Text(
                        _continueReadingLabel(),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LocalChapterCard extends StatelessWidget {
  final DownloadedChapterSummary summary;
  final bool selected;
  final bool isLastRead;
  final bool isLocateHighlighted;
  final bool isRead;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onRetry;

  const _LocalChapterCard({
    required this.summary,
    required this.selected,
    required this.isLastRead,
    this.isLocateHighlighted = false,
    required this.isRead,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final ink = InkTheme.maybeOf(context);
    final radius = ink == null ? AppRadius.mdR : BorderRadius.zero;
    final background = selected
        ? cs.secondaryContainer
        : isLastRead
        ? cs.primaryContainer
        : isRead
        ? Color.alphaBlend(
            cs.primary.withValues(
              alpha: brightness == Brightness.dark ? 0.16 : 0.08,
            ),
            cs.surfaceContainerLow,
          )
        : cs.surfaceContainerLow;
    final foreground = selected
        ? cs.onSecondaryContainer
        : isLastRead
        ? cs.onPrimaryContainer
        : isRead
        ? cs.onSurface.withValues(
            alpha: brightness == Brightness.dark ? 0.70 : 0.62,
          )
        : cs.onSurface;
    final subtitleColor = selected
        ? foreground.withValues(alpha: 0.8)
        : isRead && !isLastRead
        ? cs.onSurfaceVariant.withValues(
            alpha: brightness == Brightness.dark ? 0.72 : 0.62,
          )
        : cs.onSurfaceVariant;

    final isPartial = summary.isPartial;
    final statusText = '${summary.pageCount}P';
    final partialText = isPartial
        ? l10n.downloadChapterPartialFailed(summary.failedIndices.length)
        : null;
    final subtitle = partialText != null
        ? '$statusText · $partialText'
        : statusText;
    final partialColor = cs.error;

    return Stack(
      children: [
        AnimatedContainer(
          duration: adaptiveDuration(
            context,
            const Duration(milliseconds: 160),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: cs.primary.withValues(alpha: isLocateHighlighted ? 1 : 0),
              width: 2,
            ),
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? cs.primary
                  : ink?.border ??
                        cs.outlineVariant.withValues(
                          alpha: brightness == Brightness.dark ? 0.22 : 0.45,
                        ),
              width: selected
                  ? (ink == null ? 1.4 : 2)
                  : (ink == null ? 0.6 : 1),
            ),
            boxShadow: AppShadows.chapter(context),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              onLongPress: onLongPress,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        summary.chapterName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tt.bodySmall?.copyWith(
                          color: foreground,
                          fontWeight: isLastRead || selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.labelSmall?.copyWith(
                          color: isPartial ? partialColor : subtitleColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (selectionMode)
          Positioned(
            top: 6,
            right: 6,
            child: Icon(
              (selected ? AppGlyph.checkCircleFilled : AppGlyph.circle),
              size: 18,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
          ),
        if (isPartial && !selectionMode && onRetry != null)
          Positioned(
            top: 4,
            left: 4,
            child: InkWell(
              onTap: onRetry,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  AppGlyph.refresh,
                  size: 14,
                  color: cs.onErrorContainer,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
