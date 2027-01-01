import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../models/comic.dart' as comic_model;
import '../models/comic.dart' hide Theme;
import '../models/reader_settings.dart';
import '../routing/route_contracts.dart';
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
import 'local_comics/local_comic_groups.dart';

part 'local_comics/local_chapter_card.dart';
part 'local_comics/local_comic_chapters.dart';
part 'local_comics/local_comic_layout.dart';
part 'local_comics/local_comic_reading_actions.dart';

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

  void _toggleBrief() => setState(() => _briefExpanded = !_briefExpanded);

  void _toggleSort() => setState(() => _reversed = !_reversed);

  void _onChapterTap(
    Comic comic,
    DownloadedChapterSummary chapter, {
    required bool selected,
  }) {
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
  }

  void _onChapterLongPress(String chapterUuid) {
    setState(() {
      _selectionMode = true;
      _selectedChapterIds.add(chapterUuid);
    });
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

  void _scheduleGroupHistory(String selectedGroup) {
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
  }

  AppBar _buildAppBar(
    Comic comic,
    List<DownloadedChapterSummary> selectedGroupChapters,
    AppLocalizations l10n,
  ) {
    return AppBar(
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
                ..addAll(selectedGroupChapters.map((item) => item.chapterUuid));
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
    );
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
    final (:ordered, :selected) = resolveLocalComicGroups(
      grouped,
      registeredGroups: comic.groups?.keys ?? const [],
      selectedGroup: _selectedGroup,
    );
    _selectedGroup = selected.group;
    final nextChapter = _findNextDownloadedChapter(selected.chapters);
    _scheduleGroupHistory(selected.group);

    final l10n = AppLocalizations.of(context)!;
    final bodyContent = _buildDetailLayout(
      MediaQuery.sizeOf(context),
      cs,
      infoSlivers: _buildInfoSlivers(info, cs, tt, l10n),
      chapterSlivers: _buildChapterSlivers(
        ordered,
        selected.chapters,
        comic,
        cs,
      ),
    );
    return Scaffold(
      appBar: _buildAppBar(comic, selected.chapters, l10n),
      body: Stack(
        children: [
          bodyContent,
          if (_lastBrowseId != null)
            _buildReadingActions(comic, selected.group, nextChapter),
        ],
      ),
    );
  }
}
