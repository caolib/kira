part of '../browse_history_page.dart';

class _ComicBrowseHistoryPage extends StatefulWidget {
  final WidgetBuilder loginPageBuilder;

  const _ComicBrowseHistoryPage({required this.loginPageBuilder});

  @override
  State<_ComicBrowseHistoryPage> createState() => _BrowseHistoryPageState();
}

class _BrowseHistoryPageState extends State<_ComicBrowseHistoryPage>
    with AutomaticKeepAliveClientMixin {
  final _api = ApiClient();
  final _user = UserManager();
  late (String?, String) _identity;
  int _generation = 0;

  List<BrowseHistoryItem> _comicItems = [];
  bool get _loading => _refreshing && _currentItemsEmpty;

  /// 首屏加载失败的原因。此前失败只是把列表留空，用户看到的是「没有记录」，
  /// 完全掩盖了真实错误。
  String? _loadError;
  bool _refreshing = false;
  bool _loadingMore = false;
  String? _loadMoreError;
  bool _showingLoginPrompt = false;
  int? _nextOffset;
  int _total = 0;

  String _modeLabel(AppLocalizations l10n) => l10n.comicLabel;
  bool get _currentItemsEmpty => _comicItems.isEmpty;
  int get _currentLength => _comicItems.length;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _identity = (_user.token, _user.loginSource);
    _user.addListener(_onUserChanged);
    if (_user.isLoggedIn) unawaited(_load(silent: true));
  }

  @override
  void dispose() {
    _user.removeListener(_onUserChanged);
    super.dispose();
  }

  void _onUserChanged() {
    if (!mounted) return;
    final identity = (_user.token, _user.loginSource);
    if (identity == _identity) return;
    _identity = identity;
    setState(_clearItems);
    if (_user.isLoggedIn) unawaited(_load(silent: true));
  }

  void _clearItems() {
    ++_generation;
    _comicItems = [];
    _nextOffset = null;
    _total = 0;
    _refreshing = _loadingMore = false;
    _loadError = _loadMoreError = null;
  }

  Future<void> _clearHistory() async {
    final identity = _identity;
    final l10n = AppLocalizations.of(context)!;
    final modeLabel = _modeLabel(l10n);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.browseHistoryClearTitle),
        content: Text(l10n.browseHistoryClearContent(modeLabel)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.cacheClearButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || identity != _identity) return;

    try {
      await _api.user.clearBrowseHistory();
      if (!mounted || identity != _identity) return;
      showToast(context, l10n.browseHistoryCleared(modeLabel));
      setState(_clearItems);
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'browse_history_page.clear',
        ),
      );
      if (!mounted || identity != _identity) return;
      showToast(
        context,
        l10n.browseHistoryClearFailed(NetworkError.message(e, l10n: l10n)),
        isError: true,
      );
    }
  }

  Future<void> _loadMore() => _load(more: true);

  Future<void> _load({bool silent = false, bool more = false}) async {
    final offset = more ? _nextOffset : 0;
    if (offset == null || _refreshing || (more && _loadingMore)) return;

    // 刷新取代在途分页，但成功前保留当前列表、总数和下一页偏移。
    final generation = ++_generation;
    setState(() {
      _refreshing = !more;
      _loadingMore = more;
      _loadError = null;
      if (more) _loadMoreError = null;
    });
    try {
      final data = await _api.user.getBrowseHistory(offset: offset);
      if (!mounted || generation != _generation) return;
      final previous = more ? _comicItems : const <BrowseHistoryItem>[];
      final seen = previous.map((item) => item.comic.pathWord).toSet();
      final next = offset + data.list.length;
      setState(() {
        _comicItems = [
          ...previous,
          for (final item in data.list)
            if (item.comic.pathWord.isEmpty || seen.add(item.comic.pathWord))
              item,
        ];
        _total = data.total;
        // 重复项消耗服务端偏移；空页即停止，不能按可见条数推算总数。
        _nextOffset = data.list.isNotEmpty && next < _total ? next : null;
        _loadMoreError = null;
      });
      if (!more && !silent) {
        showToast(context, AppLocalizations.of(context)!.refreshSuccess);
      }
    } catch (e, stack) {
      if (!mounted || generation != _generation) return;
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: more
              ? 'browse_history_page.load_more'
              : 'browse_history_page.load',
        ),
      );
      if (_isUnauthorized(e)) {
        await _handleUnauthorized();
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      final message = NetworkError.message(e, l10n: l10n);
      if (more) {
        setState(() => _loadMoreError = message);
      } else {
        if (_currentItemsEmpty) setState(() => _loadError = message);
        if (!silent) {
          showToast(context, l10n.refreshFailedDetail(message), isError: true);
        }
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = _loadingMore = false);
      }
    }
  }

  bool _isUnauthorized(Object error) =>
      error is DioException && error.response?.statusCode == 401;

  Future<void> _handleUnauthorized() async {
    if (_showingLoginPrompt || !mounted) return;
    final l10n = AppLocalizations.of(context)!;

    _showingLoginPrompt = true;

    await _user.logout();
    if (!mounted) {
      _showingLoginPrompt = false;
      return;
    }

    final shouldLogin = await showLoginExpiredDialog(
      context,
      content: l10n.browseHistoryLoginExpiredContent,
    );

    if (shouldLogin == true && mounted) {
      await _goLogin();
    } else if (mounted) {
      showToast(context, l10n.browseHistoryLoginToView, isError: true);
    }

    _showingLoginPrompt = false;
  }

  Future<void> _goLogin() async {
    final loggedIn = await context.pushNamed<bool>(AppRoutes.login);
    if (loggedIn == true && mounted) {
      unawaited(_load(silent: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    final modeLabel = _modeLabel(l10n);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);

    // 清空按钮从顶部 AppBar 移到了列表首行:列表头本身就在滚动区里,
    // 用户滚动列表时不会觉得按钮"丢了"。
    return !_user.isLoggedIn
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    AppGlyph.lockOutline,
                    size: 64,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    l10n.browseHistoryLoginToView,
                    style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.browseHistoryLoginHintComicOnly,
                    textAlign: TextAlign.center,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: _goLogin,
                    icon: const Icon(AppGlyph.login),
                    label: Text(l10n.goLoginButton),
                  ),
                ],
              ),
            ),
          )
        : _loading
        ? CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hp, 0, hp, 24),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < 20; i++)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: const _HistoryCardSkeleton(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                // pixels > 0：只在用户确实滚动过后才自动翻页，
                // 否则宽屏首屏不满一页时会立刻连发第二页。
                if (!_currentItemsEmpty &&
                    n.metrics.pixels > 0 &&
                    n.metrics.pixels > n.metrics.maxScrollExtent - 300) {
                  _loadMore();
                }
                return false;
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (_refreshing)
                    const SliverToBoxAdapter(
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (_currentItemsEmpty && _loadError != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: ErrorRetryView(
                        icon: AppGlyph.cloudOff,
                        message: l10n.browseHistoryLoadFailed(_loadError!),
                        onRetry: _load,
                      ),
                    )
                  else if (_currentItemsEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppGlyph.browsed,
                                size: 64,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Text(
                                l10n.browseHistoryEmptyTitle(modeLabel),
                                style: tt.titleMedium?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.browseHistoryEmptySubtitle(modeLabel),
                                textAlign: TextAlign.center,
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              FilledButton.tonalIcon(
                                onPressed: _user.isLoggedIn ? _load : null,
                                icon: const Icon(AppGlyph.refresh),
                                label: Text(l10n.refreshButton),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hp, 4, hp, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.browseHistoryTotal(_total, modeLabel),
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(AppGlyph.delete),
                              color: InkTheme.maybeOf(context)?.danger,
                              tooltip: l10n.browseHistoryClearTitle,
                              onPressed: _clearHistory,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(hp, 0, hp, 24),
                      sliver: _HistoryResponsiveSliverGrid(
                        spacing: AppSpacing.md,
                        itemCount: _currentLength,
                        itemBuilder: (context, index) =>
                            _ComicBrowseHistoryCard(item: _comicItems[index]),
                      ),
                    ),
                    if (_nextOffset case final offset?)
                      SliverToBoxAdapter(
                        child: LoadMoreFooter(
                          loading: _loadingMore,
                          onPressed: _loadMore,
                          label: l10n.loadMoreProgress(offset, _total),
                          detail: _loadMoreError,
                          horizontalPadding: hp,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
  }

  static String formatPopular(BuildContext context, int n) {
    final l10n = AppLocalizations.of(context)!;
    if (n >= 100000000) {
      return l10n.hundredMillionUnit((n / 100000000).toStringAsFixed(1));
    }
    if (n >= 10000) {
      return l10n.tenThousandUnit((n / 10000).toStringAsFixed(1));
    }
    return n.toString();
  }
}
