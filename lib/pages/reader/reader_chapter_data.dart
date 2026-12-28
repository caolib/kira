part of '../reader_page.dart';

extension _ReaderChapterData on _ReaderPageState {
  Future<dynamic> _handleVolumeMethod(MethodCall call) async {
    if (!_user.readerVolumeKey ||
        !_isPageMode ||
        _detail == null ||
        _editingTapRegions) {
      return;
    }
    if (call.method == 'volumeUp') unawaited(_prevPage());
    if (call.method == 'volumeDown') unawaited(_nextPage());
  }

  void _updateVolumeIntercept() {
    final should = _isPageMode && _user.readerVolumeKey;
    _setVolumeIntercept(should);
  }

  /// 设置变化时重建，并重新套用依赖设置的副作用（音量键拦截、停止自动滚动）。
  ///
  /// 双页模式下跨页分组由「首图单页」设置与章节页数决定：分组真的变了
  /// （例如从外部切换首图单页），必须重定位控制器，否则 PageView 会沿用
  /// 旧的滚动位置，画面停在错误的跨页、页码也对不上。
  ///
  /// 「双页」本身的开关如果是从别的入口（设置页等）改的，PageController 的
  /// 索引口径会从「页」变成「跨页」或反之，必须整段重建，不能只重定位。
  void _onUserSettingsChanged() {
    if (!mounted) return;
    final doublePage = _isDoublePageMode;
    final doublePageChanged = _lastAppliedDoublePageMode != doublePage;
    _lastAppliedDoublePageMode = doublePage;
    final coverAlone = _user.readerDoublePageCoverAlone;
    if (_lastAppliedDoublePageCoverAlone != coverAlone) {
      _lastAppliedDoublePageCoverAlone = coverAlone;
      _clearDoublePageAnchor();
    }
    if (doublePageChanged && _detail != null && _chain.isNotEmpty) {
      // 完整重建：换算页码口径 + 重建 PageController + 递增版本号。
      _onSettingsChanged();
      return;
    }
    if (!_user.readerAutoScrollEnabled && _autoScrollEnabled) {
      _setAutoScroll(false);
      // 已经开始的位移动画不会因取消下一段回调而停止。
      final position = _scrollingPosition;
      position?.jumpTo(position.pixels);
    }
    _updateVolumeIntercept();
    if (_isDoublePageMode && _detail != null) {
      final previousKey = _doublePageLayoutKey;
      _doublePageLayoutCache = null;
      _doublePageLayoutKey = null;
      _doublePageLayout();
      if (previousKey != null && _doublePageLayoutKey != previousKey) {
        _reanchorDoublePageController();
        return;
      }
    }
    _setState(() {});
  }

  Future<void> _setVolumeIntercept(bool enabled) async {
    if (!AppPlatform.supportsReaderVolumeKeys || !_volumeChannelAvailable) {
      return;
    }
    try {
      await _ReaderPageState._volumeChannel.invokeMethod(
        enabled ? 'enable' : 'disable',
      );
    } on MissingPluginException {
      _volumeChannelAvailable = false;
    } on PlatformException catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'reader.volume_keys',
        ),
      );
      _volumeChannelAvailable = false;
    }
  }

  Future<void> _loadChapter({
    bool forceRefresh = false,
    int? initialPage,
    bool saveHistory = true,
  }) async {
    if (forceRefresh && _refreshingChapter) return;
    final uuid = _currentUuid;
    final request = ++_chapterRequest;
    bool isCurrent() => request == _chapterRequest && uuid == _currentUuid;
    final previousPage = _currentPage;
    _setState(() {
      _refreshingChapter = forceRefresh;
      if (!forceRefresh) {
        _loading = true;
        _loadError = null;
        _detail = null;
      }
      _invalidateChainLoads();
      _scrollTailIndex = -1;
    });
    try {
      final downloaded = forceRefresh
          ? null
          : await _downloads.getDownloadedChapterDetail(widget.pathWord, uuid);
      if (!mounted || !isCurrent()) return;
      final detail =
          downloaded ??
          await _api.manga.getChapterDetail(
            widget.pathWord,
            uuid,
            forceRefresh: forceRefresh,
          );
      if (!mounted || !isCurrent()) return;
      if (detail.contents.isEmpty) {
        throw StateError('Chapter has no readable pages');
      }
      // 首次加载或外部同步指定页码时跳到目标页。
      final startPage = initialPage != null
          ? initialPage.clamp(1, detail.contents.length)
          : forceRefresh
          ? previousPage.clamp(1, detail.contents.length)
          : (_isFirstLoad && widget.initialPage > 1
                ? widget.initialPage.clamp(1, detail.contents.length)
                : 1);
      _isFirstLoad = false;
      _setState(() {
        _detail = detail;
        _loading = false;
        _loadError = null;
        _refreshingChapter = false;
        _currentPage = startPage;
        _imageReloadVersions.clear();
        _imageRetryCounts.clear();
        _imageRetryTokens.clear();
        _imageNaturalSizes.clear();
        _wideImageSources.clear();
        _spreadSizePending.clear();
        _spreadSizeFailures.clear();
        _spreadReanchorPending = false;
        _doublePageLayoutCache = null;
        _doublePageLayoutKey = null;
        // 重置连续阅读链：首项即当前章节。
        _chain
          ..clear()
          ..add(detail);
        _chainIndex = 0;
        _invalidateChainLoads();
        // 整章重置：丢弃上一章遗留的滚动状态与待裁剪登记。
        _chainPrunePending = false;
        _rebuildChainStructure();
        // 双页续读：把保存的页码登记为分组锚点，该页一定成为所在跨页的首页。
        //
        // 这里不把 _currentPage 改写成跨页首页：进场时所有尺寸都是空的，
        // 分不出哪些页是横向大图。目标页本身是大图、或它前面有大图时，
        // 先入组再改写页码，等尺寸解码后重排就会落到相邻页——正好丢掉
        // 用户续读的那一页。锚点把落点交给分组模型解决。
        _doublePageAnchorChapterUuid = detail.uuid.isNotEmpty
            ? detail.uuid
            : _currentUuid;
        _doublePageAnchorImageIndex = startPage - 1;
        // 整章切换：重建图片归属注册表（供阅读统计埋点反查）
        _registerChapterStatsUrls(detail, clearFirst: true);
        _scrollModeInitialIndex = _scrollItemIndexFor(
          chainIndex: 0,
          page: startPage,
        );
        _scrollModeInitialAlignment = 0.0;
        _bumpScrollWidgetVersion();
      });
      if (_isPageMode) {
        final oldController = _pageController;
        // 历史/书签续读与刷新定位：双页模式下必须换算成跨页序号，
        // 否则会落到「原始页码当跨页序号」的位置，显示错误的相邻页。
        final initialIndex = _pageControllerIndexFor(
          _chainIndex,
          startPage - 1,
        );
        _pageController = PageController(initialPage: initialIndex);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldController.dispose();
        });
      }
      _autoAdvancingChapter = false;
      if (saveHistory) _saveReadingHistory();
      unawaited(_preloadComments());
      // 提前读取漫画名/标签，让图片加载统计埋点能尽早拿到完整 meta。
      unawaited(_comicMetaFromCache());
      // If cache has no next chapter, refresh navigation silently in background.
      if (!forceRefresh && !detail.isDownloaded && detail.next == null) {
        _refreshChapterMetadata(detail);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !isCurrent()) return;
        _preloadImages(startPage - 1);
        // Chapter switches interrupt auto-scroll; resume after rebuild if enabled.
        // Wait for first images to load before resuming to avoid scrolling blanks.
        if (_autoScrollEnabled && !_isPageMode) {
          final gen = ++_autoScrollGeneration;
          Future.delayed(const Duration(seconds: 3), () {
            if (gen != _autoScrollGeneration) return;
            if (mounted && isCurrent() && _autoScrollEnabled && !_isPageMode) {
              _continueAutoScroll();
            }
          });
        }
      });
      if (forceRefresh && mounted) {
        showToast(
          context,
          AppLocalizations.of(context)!.readerImageLinksRefreshed,
        );
      }
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'reader.load_chapter',
        ),
      );
      if (!mounted || !isCurrent()) return;
      _autoAdvancingChapter = false;
      final l10n = AppLocalizations.of(context)!;
      final message = NetworkError.message(e, l10n: l10n);
      _setState(() {
        if (!forceRefresh || _detail == null) {
          _loading = false;
          _loadError = message;
        }
        _refreshingChapter = false;
      });
      if (forceRefresh) {
        showToast(context, l10n.refreshFailedWithError(message), isError: true);
      }
    }
  }

  Future<void> _refreshChapter() async {
    final detail = _detail;
    if (_loading || _refreshingChapter || detail == null) return;
    if (detail.isDownloaded) {
      showToast(
        context,
        AppLocalizations.of(context)!.readerLocalChapterNoRefresh,
      );
      return;
    }
    await _loadChapter(forceRefresh: true);
  }

  /// Refreshes cached chapter navigation fields (next/prev) silently.
  /// Only updates UI/cache when navigation changes.
  void _refreshChapterMetadata(ChapterDetail cached) {
    final chapterUuid = cached.uuid;
    final request = _chapterRequest;
    _api.manga
        .getChapterDetail(widget.pathWord, chapterUuid, forceRefresh: true)
        .then((fresh) {
          if (!mounted ||
              request != _chapterRequest ||
              _currentUuid != chapterUuid ||
              !identical(_detail, cached)) {
            return;
          }
          // Update only when navigation changes; content changes require manual refresh.
          if (fresh.next == cached.next && fresh.prev == cached.prev) {
            return;
          }
          _setState(() {
            final updated = _detail!.copyWith(
              next: fresh.next,
              prev: fresh.prev,
            );
            _detail = updated;
            // Sync chain so continuous reading uses latest navigation.
            if (_chainIndex < _chain.length) {
              _chain[_chainIndex] = updated;
            }
            _rebuildChainStructure();
          });
        })
        .catchError((Object error, StackTrace stack) {
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'reader.refresh_chapter_metadata',
            ),
          );
        });
  }

  void _onBookmarksChanged() {
    if (mounted) _setState(() {});
  }

  void _onReadingHistoryRestored() {
    unawaited(_syncRestoredComicProgress());
  }

  Future<void> _syncRestoredComicProgress() async {
    var group = widget.group;
    if (group == null || group.trim().isEmpty) {
      group = _cachedSelectedGroup ?? ReadingHistory.defaultGroup;
    }
    final record =
        await ReadingHistory.get(widget.pathWord, group: group) ??
        await ReadingHistory.latestForComic(widget.pathWord);
    if (!mounted || record == null || record.chapterUuid.isEmpty) return;
    if (record.chapterUuid == _currentUuid && record.page == _currentPage) {
      return;
    }
    _currentUuid = record.chapterUuid;
    await _loadChapter(initialPage: record.page, saveHistory: false);
  }

  Future<void> _toggleBookmark() async {
    final detail = _detail;
    if (detail == null) return;
    final l10n = AppLocalizations.of(context)!;
    // 快照点击时的阅读位置，避免等待期间翻页导致书签记错位置。
    final chapterUuid = _currentUuid;
    final chapterName = detail.name.isNotEmpty
        ? detail.name
        : widget.chapterName;
    final page = _currentPage;
    final meta = await _comicMetaFromCache();
    if (!mounted) return;
    final added = await _bookmarks.toggle(
      pathWord: widget.pathWord,
      comicName: widget.comicName?.isNotEmpty == true
          ? widget.comicName!
          : meta.comicName,
      cover: meta.cover,
      group: meta.group,
      chapterUuid: chapterUuid,
      chapterName: chapterName,
      page: page,
    );
    if (!mounted) return;
    showToast(context, added ? l10n.bookmarkAdded : l10n.bookmarkRemoved);
  }

  /// 从漫画详情本地缓存读取漫画名、封面、标签与分组（纯缓存读取，无网络请求）。
  /// 优先使用阅读入口传入的分组，只有缺失时才回退到详情缓存。
  /// 顺带填充 [_statsComicMetaByPath]，供图片加载统计埋点复用。
  Future<({String comicName, String cover, String group, List<String> tags})>
  _comicMetaFromCache() async {
    final fallbackGroup = widget.group?.trim() ?? '';
    try {
      final data = await ComicDetailRepository(widget.pathWord).loadFromCache();
      final comic = data?.comic;
      final cachedGroup = data?.selectedGroup.trim() ?? '';
      if (cachedGroup.isNotEmpty) _cachedSelectedGroup = cachedGroup;
      final name = comic?.name ?? '';
      if (name.isNotEmpty) _cachedComicName = name;
      final cover = comic?.cover ?? '';
      if (cover.isNotEmpty) _cachedComicCover = cover;
      // 显式类别避免 ?. 链推断为 List<dynamic>
      var tags = const <String>[];
      if (comic != null) {
        tags = comic.themes
            .where((t) => t.name.isNotEmpty)
            .map((t) => t.name)
            .toList(growable: false);
      }
      // 懒填充缓存：供图片加载统计埋点复用，避免埋点时再次读盘
      if (comic != null) {
        _statsComicMetaByPath[widget.pathWord] = (name: name, tags: tags);
      }
      return (
        comicName: name,
        cover: comic?.cover ?? '',
        group: fallbackGroup.isNotEmpty ? fallbackGroup : cachedGroup,
        tags: tags,
      );
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'reader.comic_meta_from_cache',
        ),
      );
      return (
        comicName: '',
        cover: '',
        group: fallbackGroup,
        tags: const <String>[],
      );
    }
  }

  void _saveReadingHistory() {
    if (_loading || _detail == null) return;
    // 书签等入口不传 group：回退到详情缓存中的选中分组，
    // 否则历史会写入默认键，详情页按分组读取时看不到更新。
    var group = widget.group;
    if (group == null || group.trim().isEmpty) {
      group = _cachedSelectedGroup ?? ReadingHistory.defaultGroup;
    }
    ReadingHistory.save(
      pathWord: widget.pathWord,
      group: group,
      comicName: widget.comicName?.trim().isNotEmpty == true
          ? widget.comicName!.trim()
          : _cachedComicName?.trim() ?? '',
      cover: _cachedComicCover?.trim() ?? '',
      chapterUuid: _currentUuid,
      chapterName: _detail?.name ?? widget.chapterName,
      chapterListPage: widget.chapterListPage,
      page: _currentPage,
      totalPage: _detail?.contents.length ?? 0,
    );
  }

  /// 登记某章图片 URL → 归属，供图片加载统计埋点反查。
  /// 命中磁盘缓存的图片不会进入请求层，天然不计入；本地已下载章节
  /// （以文件方式渲染）也不会触发网络请求，一并跳过登记。
  /// [clearFirst] 为 true 时先清空再登记（整章切换重建注册表，长度有界）。
  void _registerChapterStatsUrls(
    ChapterDetail chapter, {
    bool clearFirst = false,
  }) {
    if (chapter.isDownloaded) return;
    if (clearFirst) _statsImageOwnerByUrl.clear();
    final pathWord = widget.pathWord;
    for (final url in chapter.contents) {
      if (url.isEmpty) continue;
      _statsImageOwnerByUrl[url] = (
        pathWord: pathWord,
        chapterUuid: chapter.uuid,
      );
    }
  }

  Future<void> _loadCachedSelectedGroup() async {
    if (_cachedSelectedGroup != null) return;
    try {
      final data = await ComicDetailRepository(widget.pathWord).loadFromCache();
      final group = data?.selectedGroup.trim() ?? '';
      if (group.isNotEmpty) _cachedSelectedGroup = group;
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'reader.load_cached_selected_group',
        ),
      );
    }
  }
}
