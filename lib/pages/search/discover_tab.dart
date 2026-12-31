part of '../search_page.dart';

/// 「发现」标签页：按题材 tag / 大分类浏览漫画，可切换 HOT / COPY 两个源。
///
/// 没有搜索框——关键字搜索走的是另一个接口（见 [_SearchTab]）。
/// 数据源独立于首页，用 [UserManager.discoverSource] 单独持久化。
class _DiscoverTab extends StatefulWidget {
  const _DiscoverTab({required this.api, required this.initRepository});

  final ApiClient api;
  final SearchInitRepository initRepository;

  @override
  State<_DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends State<_DiscoverTab>
    with AutomaticKeepAliveClientMixin, BranchDeferredInit {
  final _user = UserManager();
  final _scrollController = ScrollController();

  // 请求与界面都使用同一个源快照，不在设置通知到达前混用新旧源。
  late String _source = _user.discoverSource;
  late SearchInitRepository _initRepo = _repositoryForSource(_source);
  late final _copyFilterRepo = CopyFilterRepository(api: widget.api);
  late final _popularListRepos = {
    'hot': DiscoverPopularListRepository(api: widget.api),
    'copy': DiscoverPopularListRepository(source: 'copy', api: widget.api),
  };

  List<m.Theme> _tags = [];
  List<Comic> _comics = [];
  m.CopyFilterOptions _copyFilters = m.CopyFilterOptions.empty;

  String? _selectedTag;
  String? _selectedTop;
  String _ordering = ApiOrdering.popular;
  bool _tagsExpanded = false;
  bool _loadingMore = false;
  bool _searching = false;
  bool _canScrollUp = false;
  bool _metadataLoading = false;
  bool _tagsFailed = false;
  bool _copyFiltersFailed = false;
  Object? _metadataError;
  bool _listFailed = false;
  Object? _listError;
  bool _loadMoreFailed = false;
  Object? _loadMoreError;
  bool _hasMore = false;
  int _offset = 0;
  int _total = 0;

  // 元数据不受筛选变化影响；列表的每次首屏请求则使旧首屏和分页一起失效。
  int _metadataEpoch = 0;
  int _listEpoch = 0;

  bool get _isCopySource => _source == 'copy';
  bool get _hasResults => _comics.isNotEmpty;
  bool get _metadataFailed => _tagsFailed || _copyFiltersFailed;
  bool get _canLoadMore =>
      _hasResults &&
      _hasMore &&
      !_searching &&
      !_loadingMore &&
      !_listFailed &&
      !_loadMoreFailed;

  /// 切到「搜索」再切回来时保留筛选、漫画列表与滚动位置。
  @override
  bool get wantKeepAlive => true;

  bool get _canResetFilters =>
      _selectedTop != null ||
      _selectedTag != null ||
      _ordering != ApiOrdering.popular;

  @override
  void initState() {
    super.initState();
    _user.addListener(_onUserChanged);
    deferInitialLoadToBranchActivation();
  }

  @override
  void onBranchFirstActivated() {
    // 仅首次激活的初始化允许读默认列表缓存；切源/重置/刷新都直连。
    unawaited(_reload(useListCache: true));
  }

  @override
  void dispose() {
    _user.removeListener(_onUserChanged);
    _scrollController.dispose();
    super.dispose();
  }

  SearchInitRepository _repositoryForSource(String source) =>
      widget.initRepository.source == source
      ? widget.initRepository
      : SearchInitRepository(source: source, api: widget.api);

  bool _isCurrentMetadata(int epoch, String source) =>
      mounted &&
      epoch == _metadataEpoch &&
      source == _source &&
      source == _user.discoverSource;

  bool _isCurrentList(int epoch, String source) =>
      mounted &&
      epoch == _listEpoch &&
      source == _source &&
      source == _user.discoverSource;

  void _onUserChanged() {
    if (!mounted) return;
    final source = _user.discoverSource;
    if (source != _source) unawaited(_switchSource(source));
  }

  /// 先同步页面快照再启动请求，避免设置异步落盘/通知期间刷新到旧源。
  Future<void> _selectSource(String source) async {
    if (source == _source) return;
    final saveSource = _user.setDiscoverSource(source);
    unawaited(_switchSource(source));
    try {
      await saveSource;
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'discover_tab.set_source',
        ),
      );
    }
  }

  Future<void> _switchSource(String source, {bool forceRefresh = false}) {
    setState(() {
      _source = source;
      _initRepo = _repositoryForSource(source);
      _tags = [];
      _copyFilters = m.CopyFilterOptions.empty;
      _selectedTag = null;
      _selectedTop = null;
      _ordering = ApiOrdering.popular;
      _tagsExpanded = false;
    });
    final reload = _reload(forceRefresh: forceRefresh);
    unawaited(_scrollToTop());
    return reload;
  }

  /// 列表与筛选元数据并行更新，刷新手势会等到两者都完成。
  Future<void> _reload({
    bool forceRefresh = false,
    bool keepResults = false,
    bool useListCache = false,
  }) async {
    await Future.wait<void>([
      _loadMetadata(forceRefresh: forceRefresh),
      _loadComics(
        forceRefresh: forceRefresh,
        keepResults: keepResults,
        useListCache: useListCache,
      ),
    ]);
  }

  Future<void> _refresh() {
    final source = _user.discoverSource;
    if (source != _source) {
      return _switchSource(source, forceRefresh: true);
    }
    return _reload(forceRefresh: true, keepResults: true);
  }

  /// 重置仍然展示「全部 + 热度」列表，不再退回只有题材的空白态。
  void _resetFilters() {
    setState(() {
      _selectedTop = null;
      _selectedTag = null;
      _ordering = ApiOrdering.popular;
    });
    unawaited(_loadComics());
    unawaited(_scrollToTop());
  }

  Future<void> _loadMetadata({bool forceRefresh = false}) async {
    final epoch = ++_metadataEpoch;
    final source = _source;
    final repository = _initRepo;
    setState(() {
      _metadataLoading = true;
      _tagsFailed = false;
      _copyFiltersFailed = false;
      _metadataError = null;
    });
    try {
      await Future.wait<void>([
        _loadInit(repository, epoch, source, forceRefresh: forceRefresh),
        if (source == 'copy')
          _loadCopyFilters(epoch, source, forceRefresh: forceRefresh),
      ]);
    } finally {
      if (_isCurrentMetadata(epoch, source)) {
        setState(() => _metadataLoading = false);
      }
    }
  }

  Future<void> _loadInit(
    SearchInitRepository repository,
    int epoch,
    String source, {
    required bool forceRefresh,
  }) async {
    try {
      final data = forceRefresh
          ? await repository.forceRefreshApi()
          : await repository.load();
      if (!_isCurrentMetadata(epoch, source)) return;
      setState(() => _tags = data.tags);
    } catch (e, stack) {
      if (!_isCurrentMetadata(epoch, source)) return;
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'discover_tab.load_init',
        ),
      );
      // 刷新可能使尚未显示的缓存回包失效；失败后在当前代次恢复缓存。
      if (_tags.isEmpty) {
        try {
          final cached = await repository.loadFromCache();
          if (!_isCurrentMetadata(epoch, source)) return;
          if (cached != null) setState(() => _tags = cached.tags);
        } catch (cacheError, cacheStack) {
          if (!_isCurrentMetadata(epoch, source)) return;
          unawaited(
            AppLogger.instance.recordWarning(
              cacheError,
              stackTrace: cacheStack,
              source: 'discover_tab.restore_tags_cache',
            ),
          );
        }
      }
      setState(() {
        _tagsFailed = true;
        _metadataError = e;
      });
    }
  }

  Future<void> _loadCopyFilters(
    int epoch,
    String source, {
    required bool forceRefresh,
  }) async {
    try {
      final options = forceRefresh
          ? await _copyFilterRepo.forceRefreshApi()
          : await _copyFilterRepo.load();
      if (!_isCurrentMetadata(epoch, source)) return;
      setState(() => _copyFilters = options);
    } catch (e, stack) {
      if (!_isCurrentMetadata(epoch, source)) return;
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'discover_tab.load_copy_filters',
        ),
      );
      if (_copyFilters.tops.isEmpty) {
        try {
          final cached = await _copyFilterRepo.loadFromCache();
          if (!_isCurrentMetadata(epoch, source)) return;
          if (cached != null) setState(() => _copyFilters = cached);
        } catch (cacheError, cacheStack) {
          if (!_isCurrentMetadata(epoch, source)) return;
          unawaited(
            AppLogger.instance.recordWarning(
              cacheError,
              stackTrace: cacheStack,
              source: 'discover_tab.restore_copy_filters_cache',
            ),
          );
        }
      }
      setState(() {
        _copyFiltersFailed = true;
        _metadataError = e;
      });
    }
  }

  Future<({List<Comic> list, int total})> _fetchComicPage({
    required String source,
    required String ordering,
    required int offset,
    required String? tag,
    required String? top,
  }) => source == 'copy'
      ? widget.api.manga.getCopyComicList(
          ordering: ordering,
          offset: offset,
          theme: tag,
          top: top,
        )
      : widget.api.manga.getComicList(
          ordering: ordering,
          offset: offset,
          theme: tag,
        );

  /// 仅「分支首次激活 + 默认条件（全部题材 + 热度）+ offset 0」走仓库缓存
  /// （TTL 1 天，[forceRefresh] 绕过）；切源/重置/筛选等后续操作一律直连 API，
  /// 保证用户主动操作总能看到最新列表。
  Future<({List<Comic> list, int total})> _fetchFirstPage({
    required bool forceRefresh,
    required bool useListCache,
    required String source,
    required String ordering,
    required String? tag,
    required String? top,
  }) async {
    final isDefaultQuery =
        ordering == ApiOrdering.popular && tag == null && top == null;
    if (!isDefaultQuery || !useListCache) {
      return _fetchComicPage(
        source: source,
        ordering: ordering,
        offset: 0,
        tag: tag,
        top: top,
      );
    }
    final page = _popularListRepos[source]!;
    final data = forceRefresh
        ? await page.forceRefreshApi()
        : await page.load();
    return (list: data.list, total: data.total);
  }

  Future<void> _loadComics({
    bool keepResults = false,
    bool forceRefresh = false,
    bool useListCache = false,
  }) async {
    final epoch = ++_listEpoch;
    final source = _source;
    final ordering = _ordering;
    final tag = _selectedTag;
    final top = _selectedTop;
    setState(() {
      if (!keepResults) {
        _comics = [];
        _offset = 0;
        _total = 0;
        _hasMore = false;
        _tagsExpanded = false;
      }
      _searching = true;
      _loadingMore = false;
      _listFailed = false;
      _loadMoreFailed = false;
      _loadMoreError = null;
    });
    try {
      final result = await _fetchFirstPage(
        forceRefresh: forceRefresh,
        useListCache: useListCache,
        source: source,
        ordering: ordering,
        tag: tag,
        top: top,
      );
      if (!_isCurrentList(epoch, source)) return;
      setState(() {
        _comics = List.of(result.list);
        _total = result.total;
        _offset = result.list.length;
        _hasMore = result.list.isNotEmpty && _offset < _total;
      });
    } catch (e, stack) {
      if (!_isCurrentList(epoch, source)) return;
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'discover_tab.load_comics',
        ),
      );
      setState(() {
        _listFailed = true;
        _listError = e;
      });
    } finally {
      if (_isCurrentList(epoch, source)) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _loadMore({bool retry = false}) async {
    if (_searching ||
        _loadingMore ||
        !_hasResults ||
        !_hasMore ||
        _listFailed ||
        (_loadMoreFailed && !retry)) {
      return;
    }
    final epoch = _listEpoch;
    final source = _source;
    final ordering = _ordering;
    final tag = _selectedTag;
    final top = _selectedTop;
    final offset = _offset;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
      _loadMoreError = null;
    });
    try {
      final result = await _fetchComicPage(
        source: source,
        ordering: ordering,
        offset: offset,
        tag: tag,
        top: top,
      );
      if (!_isCurrentList(epoch, source)) return;
      setState(() {
        _comics.addAll(result.list);
        _offset = offset + result.list.length;
        _total = result.total;
        // 某些源的 total 会滞后；空页必须终止，不能反复请求同一 offset。
        _hasMore = result.list.isNotEmpty && _offset < _total;
      });
    } catch (e, stack) {
      if (!_isCurrentList(epoch, source)) return;
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'discover_tab.load_more',
        ),
      );
      setState(() {
        _loadMoreFailed = true;
        _loadMoreError = e;
      });
    } finally {
      if (_isCurrentList(epoch, source)) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _setOrdering(String value) {
    if (_ordering == value) return;
    setState(() => _ordering = value);
    unawaited(_loadComics());
    unawaited(_scrollToTop());
  }

  /// 题材与 COPY 地区可叠加；null 表示「全部」。
  void _selectTag(String? tagPathWord) {
    setState(() => _selectedTag = tagPathWord);
    unawaited(_loadComics());
    unawaited(_scrollToTop());
  }

  void _selectTop(String? topPathWord) {
    setState(() => _selectedTop = topPathWord);
    unawaited(_loadComics());
    unawaited(_scrollToTop());
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleTagsExpanded() {
    setState(() => _tagsExpanded = !_tagsExpanded);
  }

  List<FilterChipOption> _topOptions(AppLocalizations l10n) => [
    FilterChipOption(
      label: l10n.searchFilterAll,
      value: '',
      icon: AppGlyph.region,
      selected: _selectedTop == null,
    ),
    for (final t in _copyFilters.tops)
      FilterChipOption(
        label: t.name,
        value: t.pathWord,
        selected: _selectedTop == t.pathWord,
      ),
  ];

  List<FilterChipOption> _tagOptions(AppLocalizations l10n) => [
    FilterChipOption(
      label: l10n.searchFilterAll,
      value: '',
      icon: AppGlyph.tag,
      selected: _selectedTag == null,
    ),
    for (final t in _tags)
      FilterChipOption(
        label: t.name,
        value: t.pathWord,
        selected: _selectedTag == t.pathWord,
      ),
  ];

  List<FilterChipOption> _orderingOptions(AppLocalizations l10n) => [
    FilterChipOption(
      label: l10n.popularOrder,
      value: ApiOrdering.popular,
      icon: AppGlyph.heat,
      selected: _ordering == ApiOrdering.popular,
    ),
    FilterChipOption(
      label: l10n.updateOrder,
      value: ApiOrdering.datetimeUpdated,
      icon: AppGlyph.recent,
      selected: _ordering == ApiOrdering.datetimeUpdated,
    ),
  ];

  Widget _buildFilters(BuildContext context, double hp) {
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: EdgeInsets.fromLTRB(hp, AppSpacing.md, hp, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_metadataLoading || (_searching && _hasResults)) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_metadataFailed)
            InlineRetryNotice(
              message: l10n.discoverFiltersFailed,
              detail: NetworkError.describe(_metadataError),
              onRetry: () => unawaited(_loadMetadata(forceRefresh: true)),
            ),
          if (_isCopySource && _copyFilters.tops.isNotEmpty) ...[
            FilterChipRow(
              options: _topOptions(l10n),
              onTap: (o) => _selectTop(o.value.isEmpty ? null : o.value),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          FilterChipRow(
            options: _orderingOptions(l10n),
            onTap: (o) => _setOrdering(o.value),
            // 行尾固定：数据源切换在左，重置在右（重置只在有筛选时出现）。
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SourceToggle(
                  isCopy: _isCopySource,
                  onPressed: () =>
                      unawaited(_selectSource(_isCopySource ? 'hot' : 'copy')),
                ),
                if (_canResetFilters)
                  filterRowButton(
                    onPressed: _resetFilters,
                    icon: AppGlyph.reset,
                    label: l10n.resetButton,
                  ),
              ],
            ),
          ),
          // 展开时只渲染下面的题材网格，不再重复一条横向 chip 行。
          if (_tags.isNotEmpty && !_tagsExpanded) ...[
            const SizedBox(height: AppSpacing.sm),
            FilterChipRow(
              options: _tagOptions(l10n),
              onTap: (o) => _selectTag(o.value.isEmpty ? null : o.value),
              trailing: FilterTagsToggleButton(
                expanded: false,
                onPressed: _toggleTagsExpanded,
              ),
            ),
          ],
          if (_tagsExpanded && _tags.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            SectionHeader(
              title: l10n.allTagsTitle,
              trailing: FilterTagsToggleButton(
                expanded: true,
                onPressed: _toggleTagsExpanded,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AllTagsGrid(
              tags: [
                for (final t in _tags)
                  FilterTagOption(
                    name: t.name,
                    pathWord: t.pathWord,
                    count: t.count,
                  ),
              ],
              selectedTag: _selectedTag,
              onSelected: _selectTag,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final cardExtent = ScreenLayout.cardExtent(screenWidth);

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _refresh,
          child: ResultScrollListener(
            canScrollUp: _canScrollUp,
            onCanScrollUpChanged: (value) =>
                setState(() => _canScrollUp = value),
            onLoadMore: _canLoadMore ? _loadMore : null,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // 全部筛选和题材网格一起滚出视口，只有外层 TabBar 固定。
                SliverToBoxAdapter(child: _buildFilters(context, hp)),
                if (_searching && !_hasResults)
                  SliverComicGridSkeleton(
                    horizontalPadding: hp,
                    cardExtent: cardExtent,
                  ),
                if (!_searching && _listFailed && !_hasResults)
                  SliverErrorRetryView(
                    icon: AppGlyph.cloudOff,
                    message: _listError == null
                        ? l10n.discoverRequestFailed
                        : NetworkError.message(_listError!),
                    onRetry: () => unawaited(_loadComics()),
                  ),
                if (!_searching && !_listFailed && !_hasResults)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.all(hp),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            AppGlyph.comic,
                            size: AppIconSize.empty,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            l10n.discoverEmptyResults,
                            textAlign: TextAlign.center,
                            style: tt.bodyLarge?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_hasResults)
                  _ComicGrid(
                    comics: _comics,
                    hp: hp,
                    cardExtent: cardExtent,
                    loadingMore: _loadingMore,
                    scope: 'discover',
                    onOpen: (comic, heroTagBase) => context.pushNamed(
                      AppRoutes.comicDetail,
                      pathParameters: {'pathWord': comic.pathWord},
                      extra: ComicDetailExtra(
                        initialComic: comic,
                        heroTagBase: heroTagBase,
                      ),
                    ),
                  ),
                if (_listFailed && _hasResults)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: hp),
                      child: InlineRetryNotice(
                        message: _listError == null
                            ? l10n.discoverRequestFailed
                            : NetworkError.message(_listError!),
                        onRetry: () =>
                            unawaited(_loadComics(keepResults: true)),
                      ),
                    ),
                  ),
                if (_loadMoreFailed)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: hp),
                      child: InlineRetryNotice(
                        message: l10n.loadMoreFailed,
                        detail: NetworkError.describe(_loadMoreError),
                        onRetry: () => unawaited(_loadMore(retry: true)),
                      ),
                    ),
                  )
                else if (_hasResults && _hasMore && !_listFailed && !_searching)
                  SliverToBoxAdapter(
                    child: LoadMoreFooter(
                      loading: _loadingMore,
                      onPressed: _loadMore,
                      label: l10n.loadMoreProgress(_offset, _total),
                      horizontalPadding: hp,
                    ),
                  ),
                const SliverToBoxAdapter(child: BranchBottomSlack(extra: 72)),
              ],
            ),
          ),
        ),
        if (_canScrollUp)
          Positioned(
            right: AppSpacing.md,
            // 叠加悬浮导航栏高度，底栏隐藏时按钮落到屏幕底部。
            bottom: AppSpacing.md + NavBarInset.of(context),
            child: BackToTopButton(onPressed: _scrollToTop),
          ),
      ],
    );
  }
}
