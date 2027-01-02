import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/chapter.dart';
import '../models/comic.dart' hide Theme;
import '../models/reader_settings.dart';
import '../models/update_timeline.dart';
import '../models/user_manager.dart';
import '../repositories/bookshelf_repository.dart';
import '../repositories/comic_chapter_pages.dart';
import '../repositories/comic_detail_repository.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/bookmark_store.dart';
import '../utils/cover_brightness_filter.dart';
import '../utils/download_manager.dart';
import '../utils/json_helpers.dart';
import '../utils/kira_links.dart';
import '../utils/network_error.dart';
import '../utils/novel_download_manager.dart';
import '../utils/reading_history.dart';
import '../utils/share_origin.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_hero.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/book_brief.dart';
import '../widgets/book_detail_header.dart';
import '../widgets/book_detail_layout.dart';
import '../widgets/chapter_list_action_style.dart';
import '../widgets/comic_card_surface.dart';
import '../widgets/comic_group_selector.dart';
import '../widgets/comic_hero_tags.dart';
import '../widgets/cover_image.dart';
import '../widgets/download_settings_sheet.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/ink_illustration.dart';
import '../widgets/update_timeline_sheet.dart';
import 'comic_comments_sheet.dart';
import 'comic_detail/auto_locate_button.dart';
import 'comic_detail/chapter_grid_viewport.dart';
import 'comic_detail/metadata.dart';
import 'comic_detail/reading_actions.dart';
import 'comic_detail/reading_labels.dart';
import 'detail_bookmark_group.dart';

export '../widgets/book_detail_layout.dart'
    show chapterTileExtent, comicDetailInfoPaneWidth, comicDetailUsesTwoPane;

part 'comic_detail/comic_detail_actions.dart';
part 'comic_detail/comic_detail_auto_locate.dart';
part 'comic_detail/comic_detail_build.dart';
part 'comic_detail/comic_detail_chapter_card.dart';
part 'comic_detail/comic_detail_last_browse.dart';
part 'comic_detail/comic_detail_reading_actions.dart';
part 'comic_detail/comic_detail_slivers.dart';

class ComicDetailPage extends StatefulWidget {
  final String pathWord;
  final Comic? initialComic;
  final String? heroTagBase;
  final String? lastBrowseId;
  final String? lastBrowseName;
  const ComicDetailPage({
    super.key,
    required this.pathWord,
    this.initialComic,
    this.heroTagBase,
    this.lastBrowseId,
    this.lastBrowseName,
  });

  static Route<void> route({
    required String pathWord,
    Comic? initialComic,
    String? heroTagBase,
    String? lastBrowseId,
    String? lastBrowseName,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: ComicHeroTags.transitionDuration,
      reverseTransitionDuration: ComicHeroTags.reverseTransitionDuration,
      pageBuilder: (context, animation, secondaryAnimation) => ComicDetailPage(
        pathWord: pathWord,
        initialComic: initialComic,
        heroTagBase: heroTagBase,
        lastBrowseId: lastBrowseId,
        lastBrowseName: lastBrowseName,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (animation.status == AnimationStatus.reverse) {
          return Opacity(opacity: 0, child: child);
        }
        return child;
      },
    );
  }

  @override
  State<ComicDetailPage> createState() => _ComicDetailPageState();
}

enum _RefreshStage { idle, detail, collect }

class _ComicDetailPageState extends State<ComicDetailPage> {
  final _api = ApiClient();
  late final _repo = ComicDetailRepository(widget.pathWord);
  final _downloads = DownloadManager();
  final _readerSettings = ReaderSettings();
  final _chapterGridKey = GlobalKey();
  late final _chapterControlsKey = GlobalKey();
  final _comicInfoKey = GlobalKey();
  final _detailScrollController = ScrollController();
  bool _showBackToTop = false;
  bool _savingAutoLocate = false;
  int _locateRequest = 0;
  String? _locateHighlightedId;
  Timer? _locateHighlightTimer;
  Comic? _comic;
  List<Chapter> _chapters = [];
  // 按钮立即跟随用户选择，目录、分页和续读数据则属于最后一次加载成功的组。
  String? _chapterListGroup;
  String _selectedGroup = 'default';
  bool get _hasCurrentChapterList => _chapterListGroup == _selectedGroup;
  String? _chapterError;
  final Set<String> _selectedChapterIds = {};
  bool _loadingComic = true;
  _RefreshStage _refreshStage = _RefreshStage.idle;
  bool get _refreshingComic => _refreshStage != _RefreshStage.idle;
  int _comicRequest = 0;
  String? _comicError;
  int _chapterRequest = 0;
  bool _loadingChapters = false;
  bool _keepShowingCachedChapters = false;
  int _chapterTotal = 0;
  int _chapterPage = 0; // Current page index (0-based)
  static const _pageSize = ComicChapterPages.pageSize;
  bool _briefExpanded = false;
  bool _reversed = false;
  final _user = UserManager();
  late ({String? scope, String? token}) _collectAccount;
  ({String? scope, String? token}) get _currentAccount =>
      (scope: ComicBookshelfRepository.scopeOf(_user), token: _user.token);
  int _collectRequest = 0;
  bool _collectStateLoading = true;
  // 乐观状态只用于按钮展示，目录刷新时仍缓存已确认的值。
  bool _confirmedCollected = false;
  bool? _pendingCollect;
  bool get _collecting => _pendingCollect != null;
  bool get _isCollected => _pendingCollect ?? _confirmedCollected;
  bool _selectionMode = false;
  Chapter? _nextBrowseChapter;
  int? _nextBrowseChapterListPage;
  int _nextBrowseRequest = 0;
  // Local reading history takes precedence over bookshelf record.
  late final String? _officialLastBrowseId;
  late final String? _officialLastBrowseName;
  bool _usingLocalHistory = false;
  String? _lastBrowseId;
  String? _lastBrowseName;
  int? _lastBrowseChapterListPage;
  int _lastBrowsePage = 1;
  int _lastBrowseTotalPage = 0;
  Set<String> _readChapterUuids = const <String>{};

  /// extension part 文件里的成员不是 State 子类成员，不能直接调用受保护的
  /// [setState]，统一经由这个转发方法。
  void _setState(VoidCallback fn) => setState(fn);

  final _readingActionsKey = GlobalKey();
  double _readingActionsHeight = 0;

  final _bookmarkStore = BookmarkStore();

  /// 这部漫画是否已出现在书签页（只有分组也算）。
  bool _bookmarkGrouped = false;

  @override
  void initState() {
    super.initState();
    _comic = widget.initialComic;
    _loadingComic = widget.initialComic == null;
    _officialLastBrowseId = widget.lastBrowseId;
    _officialLastBrowseName = widget.lastBrowseName;
    _lastBrowseId = widget.lastBrowseId;
    _lastBrowseName = widget.lastBrowseName;
    _collectAccount = _currentAccount;
    _user.addListener(_onAccountChanged);
    _downloads.addListener(_handleDownloadChanged);
    _bookmarkStore.addListener(_handleBookmarkChanged);
    _detailScrollController.addListener(_updateBackToTopVisibility);
    unawaited(_loadBookmarkGroup());
    unawaited(_initializePage());
  }

  @override
  void dispose() {
    _user.removeListener(_onAccountChanged);
    _bookmarkStore.removeListener(_handleBookmarkChanged);
    _downloads.removeListener(_handleDownloadChanged);
    _locateHighlightTimer?.cancel();
    _detailScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadBookmarkGroup() async {
    await _bookmarkStore.ensureLoaded();
    _handleBookmarkChanged();
  }

  void _handleBookmarkChanged() {
    if (!mounted) return;
    setState(() => _bookmarkGrouped = _bookmarkStore.hasGroup(widget.pathWord));
  }

  Future<void> _toggleBookmarkGroup() => toggleDetailBookmarkGroup(
    context,
    hasGroup: _bookmarkStore.hasGroup(widget.pathWord),
    bookmarkCount: () => _bookmarkStore.bookmarks
        .where((bookmark) => bookmark.pathWord == widget.pathWord)
        .length,
    addGroup: () => _bookmarkStore.addGroup(
      pathWord: widget.pathWord,
      comicName: _comic?.name ?? '',
      cover: _comic?.cover ?? '',
    ),
    removeGroup: () => _bookmarkStore.removeGroup(widget.pathWord),
  );

  Future<void> _initializePage() async {
    final locateOnEntry = _readerSettings.autoLocateLastReadChapter;
    final chapterRequest = _chapterRequest;
    unawaited(_initializeDownloads());
    await _loadFromCache();
    if (!mounted || _comicRequest != 0) return;
    await _loadLocalHistory();
    if (!mounted || _comicRequest != 0) return;
    // 命中详情快照就先定位。后台刷新不能二次滚动，也不重置高亮计时。
    final locatedFromCache =
        locateOnEntry &&
        chapterRequest == _chapterRequest &&
        (_lastBrowseChapterListPage == null ||
            _lastBrowseChapterListPage == _chapterPage) &&
        _scheduleLastReadLocation();
    await _loadComic(
      chapterRequest: chapterRequest,
      locateAfterLoad: locateOnEntry && !locatedFromCache,
    );
  }

  Future<void> _initializeDownloads() async {
    try {
      await _downloads.init();
      if (mounted) setState(() {});
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'comic_detail.initialize_downloads',
        ),
      );
    }
  }

  void _handleDownloadChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLocalHistory({bool locateAfterLoad = false}) async {
    final group = _selectedGroup;
    final record = await ReadingHistory.get(widget.pathWord, group: group);
    if (!mounted || group != _selectedGroup) return;
    setState(() => _applyHistory(record));
    if (locateAfterLoad) _scheduleLastReadLocation();
    // 首次进入时快照可能并非目标页，等定位好目录再决定是否预取。
    await _syncNextBrowseChapter(cacheOnly: _comicRequest == 0);
  }

  void _applyHistory(ReadingRecord? record) {
    final useOfficial = _selectedGroup == ReadingHistory.defaultGroup;
    _usingLocalHistory = record != null;
    _lastBrowseId =
        record?.chapterUuid ?? (useOfficial ? _officialLastBrowseId : null);
    _lastBrowseName =
        record?.chapterName ?? (useOfficial ? _officialLastBrowseName : null);
    _lastBrowseChapterListPage = record?.chapterListPage;
    _lastBrowsePage = record?.page ?? 1;
    _lastBrowseTotalPage = record?.totalPage ?? 0;
    _readChapterUuids = <String>{...?record?.readChapterUuids};
    _nextBrowseChapter = null;
    _nextBrowseChapterListPage = null;
    ++_nextBrowseRequest;
  }

  Future<void> _loadFromCache() async {
    final request = _chapterRequest;
    final cached = await _repo.loadFromCache();
    if (cached == null || request != _chapterRequest) return;

    final comic = cached.comic;
    final cachedGroup = cached.selectedGroup;
    final selectedGroup = _resolveSelectedGroup(
      comic,
      preferredGroup: cachedGroup,
    );
    final canReuseCachedChapters = cachedGroup == selectedGroup;
    final cachedChapters = canReuseCachedChapters
        ? cached.chapters
        : <Chapter>[];

    if (!mounted) return;
    setState(() {
      _comic = comic;
      _selectedGroup = selectedGroup;
      _chapters = cachedChapters;
      _chapterListGroup = canReuseCachedChapters ? cachedGroup : null;
      _chapterTotal = canReuseCachedChapters ? cached.chapterTotal : 0;
      _chapterPage = canReuseCachedChapters ? cached.chapterPage : 0;
      if (_collectRequest == 0 &&
          cached.collectScope != null &&
          cached.collectScope == _collectAccount.scope) {
        _confirmedCollected = cached.isCollected;
      }
      _loadingComic = false;
    });
  }

  Future<void> _saveCache() async {
    final comic = _comic;
    if (comic == null) return;
    await _repo.saveView(
      ComicDetailData(
        comic: comic,
        selectedGroup: _chapterListGroup ?? _selectedGroup,
        chapterPage: _chapterPage,
        chapterTotal: _chapterTotal,
        chapters: _chapters,
        isCollected: _confirmedCollected,
        collectScope: _collectAccount.scope,
      ),
    );
  }

  String _resolveSelectedGroup(Comic comic, {String? preferredGroup}) {
    final groups = comic.groups;
    if (groups != null && groups.isNotEmpty) {
      if (preferredGroup != null && groups.containsKey(preferredGroup)) {
        return preferredGroup;
      }
      return groups.keys.first;
    }
    return 'default';
  }

  Future<void> _loadComic({
    int? chapterRequest,
    bool locateAfterLoad = false,
    bool forceRefresh = false,
  }) async {
    if (!mounted) return;
    final request = ++_comicRequest;
    // 从刷新开始就作废旧查询；已发出的手动收藏不能被刷新取消或覆盖。
    final collectRequest = _collecting ? null : ++_collectRequest;
    chapterRequest ??= _chapterRequest;
    setState(() {
      _refreshStage = _comic == null
          ? _RefreshStage.idle
          : _RefreshStage.detail;
      _loadingComic = _comic == null;
    });

    try {
      final data = forceRefresh
          ? await _repo.forceRefreshApi()
          : await _repo.load();
      if (!mounted || request != _comicRequest) return;
      if (_comicError != null) setState(() => _comicError = null);
      final comic = data.comic;
      final selectedGroup = _resolveSelectedGroup(
        comic,
        preferredGroup: _selectedGroup,
      );

      final groupRemoved = _selectedGroup != selectedGroup;
      setState(() {
        _comic = comic;
        _loadingComic = false;
        if (groupRemoved) {
          _selectedGroup = selectedGroup;
          _chapterListGroup = null;
          _chapters = [];
          _chapterPage = 0;
          _chapterTotal = 0;
          _applyHistory(null);
        }
      });

      // 后台刷新详情时，不能用旧请求覆盖用户刚选的分组或分页。
      if (groupRemoved || chapterRequest == _chapterRequest) {
        await _loadChapterPage(
          group: selectedGroup,
          page: forceRefresh && _chapterListGroup == selectedGroup
              ? _chapterPage
              : null,
          forceRefresh: forceRefresh,
          locateAfterLoad: locateAfterLoad,
        );
      }
      if (!mounted || request != _comicRequest) return;
      if (collectRequest != null && _isCurrentCollect(collectRequest)) {
        // 刷新进入收藏阶段后，由当前账号的最新查询收尾。
        if (_refreshingComic) _refreshStage = _RefreshStage.collect;
        await _loadCollectState(collectRequest);
      } else if (_refreshingComic) {
        setState(() => _refreshStage = _RefreshStage.idle);
      }
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'comic_detail.load',
        ),
      );
      if (!mounted || request != _comicRequest) return;
      setState(() {
        _loadingComic = false;
        _refreshStage = _RefreshStage.idle;
        if (collectRequest == _collectRequest) _collectStateLoading = false;
        _comicError = NetworkError.message(
          e,
          l10n: AppLocalizations.of(context)!,
        );
      });
      if (forceRefresh && _comic != null) {
        showToast(context, _comicError!, isError: true);
        // 详情和目录是独立接口，详情失败也允许修复眼前的历史页。
        if (chapterRequest == _chapterRequest) {
          await _loadChapterPage(
            page: _hasCurrentChapterList ? _chapterPage : null,
            forceRefresh: true,
          );
        }
      }
    }
  }

  bool _isCurrentCollect(int request) =>
      mounted &&
      request == _collectRequest &&
      _collectAccount == _currentAccount;

  void _onAccountChanged() {
    final account = _currentAccount;
    if (!mounted || account == _collectAccount) return;
    _collectAccount = account;
    _pendingCollect = null;
    _confirmedCollected = false;
    unawaited(_loadCollectState(++_collectRequest));
  }

  Future<void> _loadCollectState(int request) async {
    setState(() => _collectStateLoading = true);
    try {
      final query = await _api.manga.getComicQuery(widget.pathWord);
      if (!_isCurrentCollect(request)) return;
      setState(() => _confirmedCollected = query['collect'] != null);
      await _saveCache();
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'comic_detail.load_collect_state',
        ),
      );
    } finally {
      if (_isCurrentCollect(request)) {
        setState(() {
          _collectStateLoading = false;
          if (_refreshStage == _RefreshStage.collect) {
            _refreshStage = _RefreshStage.idle;
          }
        });
      }
    }
  }

  /// 指定分页时只换页；入页和切组时按目标组自己的历史定位。
  Future<void> _loadChapterPage({
    int? page,
    String? group,
    bool locateAfterLoad = false,
    bool forceRefresh = false,
  }) async {
    if (!mounted) return;
    final request = ++_chapterRequest;
    ++_nextBrowseRequest;
    bool isCurrent() => mounted && request == _chapterRequest;
    final targetGroup = group ?? _selectedGroup;
    setState(() {
      if (_selectedGroup != targetGroup) {
        _selectedGroup = targetGroup;
        _locateRequest++;
        _locateHighlightTimer?.cancel();
        _locateHighlightedId = null;
      }
      _chapterError = null;
      _loadingChapters = true;
      _keepShowingCachedChapters =
          _hasCurrentChapterList && (page == null || forceRefresh);
      _selectionMode = false;
      _selectedChapterIds.clear();
    });

    try {
      // 新组目录与历史一起生效，迟到的响应不能覆盖当前选择。
      final record = page == null
          ? await ReadingHistory.get(widget.pathWord, group: targetGroup)
          : null;
      final pages = _repo.chapters(targetGroup);
      final total =
          await pages.total ?? _comic?.groups?[targetGroup]?.count ?? 0;
      if (!isCurrent()) return;
      final requested = page == null
          ? _resolveHistoryChapterPage(targetGroup, record, total)
          : _normalizeChapterListPage(page, total);
      final pageChanged =
          _chapterListGroup != targetGroup || _chapterPage != requested;
      final previousOffset = pageChanged && _detailScrollController.hasClients
          ? _detailScrollController.offset
          : null;
      final first = await pages.load(
        requested,
        isCurrent: isCurrent,
        forceRefresh: forceRefresh,
      );
      if (!isCurrent() || first == null) return;
      // 详情可能比目录旧；仅在目标页确实消失时回退到新的末页。
      final targetPage = first.total == 0
          ? 0
          : _normalizeChapterListPage(requested, first.total);
      final result = targetPage == requested || first.total == 0
          ? first
          : await pages.load(
              targetPage,
              isCurrent: isCurrent,
              forceRefresh: true,
            );
      if (!isCurrent() || result == null) return;
      setState(() {
        _chapters = result.list;
        _chapterListGroup = targetGroup;
        _chapterTotal = result.total;
        _chapterPage = targetPage;
        _selectedGroup = targetGroup;
        if (page == null) {
          _applyHistory(record);
        } else {
          ++_nextBrowseRequest;
        }
        _loadingChapters = false;
        _keepShowingCachedChapters = false;
        _selectionMode = false;
        _selectedChapterIds.clear();
      });
      if (locateAfterLoad) {
        _scheduleLastReadLocation();
      } else {
        _returnToChapterListStart(previousOffset);
      }
      await _saveCache();
      if (isCurrent()) {
        await _syncNextBrowseChapter(
          cacheOnly:
              forceRefresh ||
              (result.cached && result.list.length == _pageSize),
        );
      }
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'comic_detail.load_chapters',
        ),
      );
      if (!mounted || request != _chapterRequest) return;
      final locateCachedPage = locateAfterLoad && _loadingChapters;
      final message = NetworkError.message(
        e,
        l10n: AppLocalizations.of(context)!,
      );
      final showRetry = !_hasCurrentChapterList || _chapters.isEmpty;
      setState(() {
        _loadingChapters = false;
        _keepShowingCachedChapters = false;
        if (showRetry) _chapterError = message;
      });
      if (!showRetry) {
        showToast(context, message, isError: true);
      }
      if (locateCachedPage) _scheduleLastReadLocation();
    }
  }

  int get _totalPages =>
      _hasCurrentChapterList ? (_chapterTotal / _pageSize).ceil() : 0;

  /// 优先使用阅读记录中的章节列表页；旧记录再按章节名估算分页。
  int _resolveHistoryChapterPage(
    String group,
    ReadingRecord? record,
    int total,
  ) {
    final recordedPage = record?.chapterListPage;
    if (recordedPage != null) {
      return _normalizeChapterListPage(recordedPage, total);
    }

    // 旧记录没有页码时，优先使用实际包含该 UUID 的页，而非从话名推算。
    final id =
        record?.chapterUuid ??
        (group == ReadingHistory.defaultGroup ? _officialLastBrowseId : null);
    if (_chapterListGroup == group && _chapterByUuid(id) != null) {
      return _normalizeChapterListPage(_chapterPage, total);
    }
    final name =
        record?.chapterName ??
        (group == ReadingHistory.defaultGroup ? _officialLastBrowseName : null);
    if (name == null || total <= _pageSize) return 0;
    final match = RegExp(r'第(\d+)[话集章回卷]').firstMatch(name);
    if (match == null) return 0;

    final num = int.parse(match.group(1)!);
    return _normalizeChapterListPage(((num - 1) / _pageSize).floor(), total);
  }

  int _normalizeChapterListPage(int page, int total) {
    if (page <= 0) return 0;
    if (total <= 0) return page;
    final totalPages = (total / _pageSize).ceil();
    if (page >= totalPages) return totalPages - 1;
    return page;
  }

  Chapter? _chapterByUuid(String? uuid) {
    if (uuid == null || uuid.isEmpty) return null;
    for (final chapter in _chapters) {
      if (chapter.uuid == uuid) return chapter;
    }
    return null;
  }

  List<Chapter> get _displayChapters {
    if (!_hasCurrentChapterList) return const [];
    return _reversed ? _chapters.reversed.toList() : _chapters;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    _syncReadingActionsAfterLayout();

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(_comic?.name ?? ''),
        actions: [
          if (_comic != null &&
              _downloads.downloadedChapterIds(widget.pathWord).isNotEmpty)
            IconButton(
              key: const ValueKey('comic_downloads_action'),
              icon: const Icon(AppGlyph.downloadCenter),
              tooltip: AppLocalizations.of(context)!.downloadCenterTitle,
              onPressed: () => context
                  .pushNamed(AppRoutes.downloadCenter)
                  .then((_) => _handleDownloadChanged()),
            ),
          IconButton(
            key: const ValueKey('comic_detail_bookmark'),
            icon: Icon(
              _bookmarkGrouped ? AppGlyph.bookmarkAdded : AppGlyph.bookmarkAdd,
            ),
            tooltip: _bookmarkGrouped
                ? AppLocalizations.of(context)!.bookmarkRemove
                : AppLocalizations.of(context)!.bookmarkAdd,
            onPressed: _toggleBookmarkGroup,
          ),
          Builder(
            builder: (buttonContext) => IconButton(
              icon: const Icon(AppGlyph.share),
              tooltip: AppLocalizations.of(context)!.comicDetailShare,
              onPressed: () => _shareComic(buttonContext),
            ),
          ),
        ],
      ),
      body: _loadingComic
          ? const Center(child: AppLoadingIndicator())
          : _comic == null
          ? ErrorRetryView(
              icon: AppGlyph.errorOutline,
              message: _comicError,
              onRetry: _loadComic,
            )
          : Stack(
              children: [
                _buildBody(cs),
                if (_canShowLastBrowseAction || _showBackToTop)
                  _buildReadingActions(),
              ],
            ),
    );
  }
}
