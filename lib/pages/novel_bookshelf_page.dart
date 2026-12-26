import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/novel/novel_api.dart';
import '../l10n/app_localizations.dart';
import '../models/api_ordering.dart';
import '../models/novel.dart';
import '../models/user_manager.dart';
import '../providers/app_providers.dart';
import '../providers/novel_providers.dart';
import '../repositories/novel_bookshelf_repository.dart';
import '../routing/app_router.dart';
import '../routing/branch_activation.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../utils/app_logger.dart';
import '../utils/bookshelf_read_state.dart';
import '../utils/bookshelf_refresh.dart';
import '../utils/network_error.dart';
import '../utils/novel_reading_store.dart';
import '../utils/screen_layout.dart';
import '../utils/time_format.dart';
import '../utils/toast.dart';
import '../widgets/app_sheet.dart';
import '../widgets/back_to_top_button.dart';
import '../widgets/bookshelf_filter_button.dart';
import '../widgets/bookshelf_refresh_sheet.dart';
import '../widgets/comic_card_skeleton.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/filter_chip_row.dart';
import '../widgets/load_more_footer.dart';
import '../widgets/login_expired_dialog.dart';
import '../widgets/novel_hero_tags.dart';
import '../widgets/novel_widgets.dart';
import '../widgets/ordering_tile.dart';
import '../widgets/shimmer_skeleton.dart';
import '../widgets/update_badge.dart';

/// 与漫画书架同款：封面网格 + 30 分钟缓存 + tab 激活/回前台时静默刷新。
class NovelBookshelfPage extends ConsumerStatefulWidget {
  const NovelBookshelfPage({
    super.key,
    this.active = false,
    this.onCountChanged,
  });

  final bool active;
  final ValueChanged<BookshelfTabCount>? onCountChanged;

  @override
  ConsumerState<NovelBookshelfPage> createState() => _NovelBookshelfPageState();
}

class _NovelBookshelfPageState extends ConsumerState<NovelBookshelfPage>
    with WidgetsBindingObserver, BranchDeferredInit {
  static const _showUpdateOnlyKey = 'local_novel_bookshelf_show_update_only';
  static const _showUnreadKey = 'local_novel_bookshelf_show_unread';

  late final UserManager _user = ref.read(userManagerProvider);
  late final NovelBookshelfRepository _repo = ref.read(novelShelfRepoProvider);
  NovelApi get _api => ref.read(novelApiProvider);
  final _scrollController = ScrollController();
  Timer? _cacheTimeTimer;
  List<NovelShelfEntry> _items = [];
  Map<String, Set<String>> _readVolumes = {};
  int _historyGeneration = 0;
  int _offset = 0;
  int _total = 0;
  DateTime? _cacheTime;
  bool _loading = true;
  bool _loadingMore = false;
  bool _refreshing = false;
  bool _forceLoading = false;
  bool _failed = false;
  String? _loadError;
  bool _moreFailed = false;
  String? _moreError;
  bool _unauthorized = false;
  bool _cacheInvalidated = false;
  bool _showingLoginPrompt = false;
  bool _showBackToTop = false;
  bool _showUpdateOnly = false;
  bool _showUnread = false;
  bool _filterEditedByUser = false;
  String _ordering = ApiOrdering.datetimeModifier;
  final Set<String> _removing = {};
  late String _scope;
  int _generation = 0;
  int _accountGeneration = 0;
  Future<void>? _loadFuture;

  @override
  void initState() {
    super.initState();
    _scope = _api.cacheScope;
    WidgetsBinding.instance.addObserver(this);
    _user.addListener(_onAccountChanged);
    _repo.addListener(_onShelfInvalidated);
    NovelReadingStore.changes.addListener(_onReadingHistoryChanged);
    _cacheTimeTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    deferInitialLoadToBranchActivation();
  }

  @override
  void onBranchFirstActivated() {
    unawaited(_loadFilterPrefs());
    if (_user.isCopyLoggedIn) {
      unawaited(_load());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cacheTimeTimer?.cancel();
    _scrollController.dispose();
    _user.removeListener(_onAccountChanged);
    _repo.removeListener(_onShelfInvalidated);
    NovelReadingStore.changes.removeListener(_onReadingHistoryChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) {
      _ensureFresh();
    }
  }

  @override
  void didUpdateWidget(covariant NovelBookshelfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _ensureFresh();
    }
    if (oldWidget.onCountChanged != widget.onCountChanged) {
      _notifyTotalChanged();
    }
  }

  BookshelfTabCount get _tabCount => (
    total: _total,
    filtered: _isFiltering ? _items.where(_matchesFilter).length : null,
  );

  void _notifyTotalChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onCountChanged?.call(_tabCount);
    });
  }

  BookshelfReadState _readState(NovelShelfEntry entry) =>
      resolveBookshelfReadState(
        lastChapterId: entry.book.lastChapterId,
        lastBrowseId: entry.lastBrowseId,
        localReadIds: _readVolumes[entry.book.pathWord],
      );

  bool get _isFiltering => _showUpdateOnly || _showUnread;

  bool _matchesFilter(NovelShelfEntry entry) {
    if (!_isFiltering) return true;
    final state = _readState(entry);
    return (_showUpdateOnly && state == BookshelfReadState.hasUpdate) ||
        (_showUnread && state == BookshelfReadState.unread);
  }

  Future<Map<String, Set<String>>> _readLocalVolumes(
    Iterable<NovelShelfEntry> items,
  ) async {
    try {
      return await ref
          .read(novelReadingStoreProvider)
          .readVolumeIdsForBooks(items.map((entry) => entry.book.pathWord));
    } catch (error, stack) {
      _log(error, stack, 'local_read_volumes');
      return {};
    }
  }

  void _onReadingHistoryChanged() {
    if (_items.isNotEmpty) unawaited(_reloadLocalVolumes());
  }

  Future<void> _reloadLocalVolumes() async {
    final generation = ++_historyGeneration;
    final volumes = await _readLocalVolumes(_items);
    if (!mounted || generation != _historyGeneration) return;
    setState(() => _readVolumes = volumes);
    _notifyTotalChanged();
  }

  void _ensureFresh() {
    if (!_user.isCopyLoggedIn || _unauthorized || _refreshing || _loading) {
      return;
    }
    if (_user.bookshelfManualRefresh) {
      unawaited(_reloadLocalVolumes());
      return;
    }
    final cacheTime = _cacheTime;
    if (!_cacheInvalidated &&
        cacheTime != null &&
        DateTime.now().difference(cacheTime) < _user.bookshelfCacheTtl) {
      unawaited(_reloadLocalVolumes());
      return;
    }
    unawaited(_load(force: true));
  }

  Future<void> _loadFilterPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final showUpdate = prefs.getBool(_showUpdateOnlyKey);
    var showUnread = prefs.getBool(_showUnreadKey);
    if (showUnread == null && showUpdate == true) {
      showUnread = true;
      await prefs.setBool(_showUnreadKey, true);
    }
    if (!mounted || _filterEditedByUser) return;
    final nextUpdate = showUpdate ?? false;
    final nextUnread = showUnread ?? false;
    if (_showUpdateOnly == nextUpdate && _showUnread == nextUnread) return;
    setState(() {
      _showUpdateOnly = nextUpdate;
      _showUnread = nextUnread;
    });
    _notifyTotalChanged();
  }

  void _setShowUpdateOnly(bool value) {
    if (_showUpdateOnly == value) return;
    _filterEditedByUser = true;
    setState(() => _showUpdateOnly = value);
    _notifyTotalChanged();
    unawaited(_saveFilterPrefs(_showUpdateOnly, _showUnread));
  }

  void _setShowUnread(bool value) {
    if (_showUnread == value) return;
    _filterEditedByUser = true;
    setState(() => _showUnread = value);
    _notifyTotalChanged();
    unawaited(_saveFilterPrefs(_showUpdateOnly, _showUnread));
  }

  Future<void> _saveFilterPrefs(bool showUpdate, bool showUnread) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showUpdateOnlyKey, showUpdate);
    await prefs.setBool(_showUnreadKey, showUnread);
  }

  bool _isCurrent(int generation, String scope) =>
      mounted &&
      generation == _generation &&
      scope == _scope &&
      scope == _api.cacheScope;

  /// Retire every old first-page, refresh and pagination callback together.
  void _clearList() {
    ++_generation;
    _items = [];
    _readVolumes = {};
    ++_historyGeneration;
    _offset = _total = 0;
    _cacheTime = null;
    _cacheInvalidated = false;
    _loading = _user.isCopyLoggedIn && !_unauthorized;
    _loadingMore = _refreshing = _forceLoading = false;
    _failed = _moreFailed = _showBackToTop = false;
    _loadFuture = null;
    _notifyTotalChanged();
  }

  void _onAccountChanged() {
    if (!mounted) return;
    final scope = _api.cacheScope;
    if (scope == _scope) return;
    setState(() {
      _scope = scope;
      ++_accountGeneration;
      _unauthorized = false;
      _removing.clear();
      _clearList();
    });
    if (_user.isCopyLoggedIn) {
      unawaited(_load());
    }
  }

  void _onShelfInvalidated() {
    if (!mounted || _repo.invalidatedScope != _scope || _unauthorized) {
      return;
    }
    if (_user.bookshelfManualRefresh) {
      setState(() => _cacheInvalidated = true);
      unawaited(_reloadLocalVolumes());
      return;
    }
    setState(_clearList);
    if (_user.isCopyLoggedIn) unawaited(_load(force: true));
  }

  Future<void> _load({bool silent = true, bool force = false}) {
    if (!_user.isCopyLoggedIn || _unauthorized) return Future.value();
    if (_refreshing && (!force || _forceLoading)) {
      return _loadFuture ?? Future.value();
    }
    final generation = ++_generation;
    final scope = _scope;
    final ordering = _ordering;
    setState(() {
      _refreshing = true;
      _forceLoading = force;
      _loading = _items.isEmpty;
      _loadingMore = _failed = _moreFailed = false;
      _moreError = null;
    });
    return _loadFuture = _performLoad(
      generation,
      scope,
      ordering,
      silent,
      force,
    );
  }

  Future<void> _performLoad(
    int generation,
    String scope,
    String ordering,
    bool silent,
    bool force,
  ) async {
    try {
      final data = force
          ? await _repo.forceRefreshApi(ordering: ordering)
          : await _repo.load(ordering: ordering);
      if (!_isCurrent(generation, scope)) {
        return;
      }
      var items = _unique(data.items);
      var total = data.total;
      var offset = data.nextOffset;
      final pages = _user.bookshelfRefreshPages;
      for (var page = 1; page < pages && offset < total; page++) {
        await Future<void>.delayed(bookshelfPageRequestInterval);
        if (!_isCurrent(generation, scope)) return;
        try {
          final next = await _repo.loadPage(offset: offset, ordering: ordering);
          if (!_isCurrent(generation, scope)) return;
          if (next.list.isEmpty) break;
          items = _unique([...items, ...next.list]);
          total = next.total;
          final nextOffset = next.offset + next.list.length;
          offset = nextOffset > offset ? nextOffset : total;
        } catch (error, stack) {
          _log(error, stack, 'prefetch');
          break;
        }
      }
      final volumes = await _readLocalVolumes(items);
      if (!_isCurrent(generation, scope)) return;
      setState(() {
        _items = items;
        _readVolumes = volumes;
        ++_historyGeneration;
        _total = total;
        _offset = offset;
        _cacheTime = data.cacheTime;
        _cacheInvalidated = false;
        _loadError = null;
      });
      _notifyTotalChanged();
      if (!silent && mounted) {
        showToast(context, AppLocalizations.of(context)!.refreshSuccess);
      }
    } catch (error, stack) {
      if (!_isCurrent(generation, scope)) {
        return;
      }
      _log(error, stack, 'load');
      if (_isUnauthorized(error)) {
        await _handleUnauthorized();
      } else {
        setState(() {
          _failed = true;
          _loadError = NetworkError.message(error);
        });
        if (!silent && mounted) {
          final l10n = AppLocalizations.of(context)!;
          showToast(
            context,
            l10n.refreshFailedDetail(NetworkError.message(error, l10n: l10n)),
            isError: true,
          );
        }
      }
    } finally {
      if (_isCurrent(generation, scope)) {
        setState(() {
          _loading = _refreshing = _forceLoading = false;
          _loadFuture = null;
        });
      }
    }
  }

  List<NovelShelfEntry> _unique(Iterable<NovelShelfEntry> items) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(
          item.book.uuid.isNotEmpty ? item.book.uuid : item.book.pathWord,
        ))
          item,
    ];
  }

  Future<void> _loadMore({bool retry = false}) async {
    if (_loading ||
        _loadingMore ||
        _refreshing ||
        _unauthorized ||
        (_moreFailed && !retry) ||
        _offset >= _total) {
      return;
    }
    final generation = _generation;
    final scope = _scope;
    final offset = _offset;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
      _moreError = null;
    });
    try {
      final page = await _repo.loadPage(offset: offset, ordering: _ordering);
      if (!_isCurrent(generation, scope)) {
        return;
      }
      final items = _unique([..._items, ...page.list]);
      final volumes = await _readLocalVolumes(items);
      if (!_isCurrent(generation, scope)) return;
      setState(() {
        _items = items;
        _readVolumes = volumes;
        ++_historyGeneration;
        _total = page.total;
        final next = page.offset + page.list.length;
        _offset = next > offset ? next : _total;
      });
      _notifyTotalChanged();
    } catch (error, stack) {
      if (!_isCurrent(generation, scope)) {
        return;
      }
      _log(error, stack, 'load_more');
      if (_isUnauthorized(error)) {
        await _handleUnauthorized();
      } else {
        setState(() {
          _moreFailed = true;
          _moreError = NetworkError.message(error);
        });
      }
    } finally {
      if (_isCurrent(generation, scope)) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _log(Object error, StackTrace stack, String operation) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'novel_bookshelf.$operation',
      ),
    );
  }

  bool _isUnauthorized(Object error) =>
      (error is NovelApiException && error.isUnauthorized) ||
      (error is DioException && error.response?.statusCode == 401);

  Future<void> _handleUnauthorized() async {
    if (!mounted) return;
    final account = _accountGeneration;
    setState(() {
      _unauthorized = true;
      _clearList();
    });
    // COPY expiry must not log out the independent HOT account. Clear the
    // actionable list even when an earlier account's prompt is still open.
    try {
      await _repo.invalidateCache();
    } catch (error, stack) {
      _log(error, stack, 'expire_cache');
    }
    if (!mounted || account != _accountGeneration || _showingLoginPrompt) {
      return;
    }
    _showingLoginPrompt = true;
    final login = await showLoginExpiredDialog(
      context,
      content: AppLocalizations.of(context)!.loginExpiredBookshelfContent,
    );
    _showingLoginPrompt = false;
    if (mounted && account == _accountGeneration && login) await _login();
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _login() async {
    await context.pushNamed(
      AppRoutes.login,
      queryParameters: {'copyOnly': 'true'},
    );
    if (mounted && _user.isCopyLoggedIn) {
      setState(() => _unauthorized = false);
      await _load(force: true);
    }
  }

  Future<void> _openBook(NovelBook book, String? heroTagBase) async {
    final generation = _generation;
    await context.pushNamed(
      AppRoutes.novelDetail,
      pathParameters: {'pathWord': book.pathWord},
      extra: NovelDetailExtra(initialBook: book, heroTagBase: heroTagBase),
    );
    // Also update browse ordering / update badges after returning from reading.
    // Collection notifications already started their own refresh, even empty.
    if (!mounted || generation != _generation) return;
    if (_user.bookshelfManualRefresh) {
      await _reloadLocalVolumes();
      return;
    }
    await _load(force: true);
  }

  Future<void> _uncollect(NovelBook book) async {
    if (!_user.isCopyLoggedIn ||
        _unauthorized ||
        book.uuid.isEmpty ||
        !_removing.add(book.pathWord)) {
      return;
    }
    final account = _accountGeneration;
    final scope = _scope;
    setState(() {});
    try {
      await _repo.setCollected(bookUuid: book.uuid, collected: false);
    } catch (error, stack) {
      if (!mounted ||
          account != _accountGeneration ||
          scope != _api.cacheScope) {
        return;
      }
      _log(error, stack, 'uncollect');
      if (_isUnauthorized(error)) {
        await _handleUnauthorized();
      } else {
        final l10n = AppLocalizations.of(context)!;
        showToast(
          context,
          l10n.novelCollectFailedDetail(novelErrorMessage(error)),
          isError: true,
        );
      }
    } finally {
      if (mounted && account == _accountGeneration) {
        setState(() => _removing.remove(book.pathWord));
      }
    }
  }

  Future<void> _confirmUncollect(NovelBook book) async {
    final account = _accountGeneration;
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showAppSheet<bool>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              Icons.favorite_border,
              color: AppStatusColors.danger(cs),
            ),
            title: Text(l10n.novelUncollect),
            subtitle: Text(
              book.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
    if (mounted && account == _accountGeneration && confirmed == true) {
      await _uncollect(book);
    }
  }

  String _orderingLabel(AppLocalizations l10n) => switch (_ordering) {
    ApiOrdering.datetimeUpdated => l10n.sortByUpdate,
    ApiOrdering.datetimeBrowse => l10n.sortByRead,
    _ => l10n.sortByFavorite,
  };

  void _setOrdering(String ordering) {
    Navigator.pop(context);
    if (_ordering == ordering) return;
    setState(() {
      _ordering = ordering;
      _clearList();
    });
    unawaited(_load());
  }

  void _showOrderingSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showAppSheet<void>(
      context,
      title: l10n.sortMethod,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OrderingTile(
              icon: Icons.update,
              title: l10n.sortByUpdateTime,
              subtitle: l10n.sortByUpdateTimeDesc(l10n.novelTitle),
              selected: _ordering == ApiOrdering.datetimeUpdated,
              onTap: () => _setOrdering(ApiOrdering.datetimeUpdated),
            ),
            OrderingTile(
              icon: Icons.favorite_border,
              title: l10n.sortByFavoriteTime,
              subtitle: l10n.sortByFavoriteTimeDesc,
              selected: _ordering == ApiOrdering.datetimeModifier,
              onTap: () => _setOrdering(ApiOrdering.datetimeModifier),
            ),
            OrderingTile(
              icon: Icons.history,
              title: l10n.sortByBrowseTime,
              subtitle: l10n.sortByBrowseTimeDesc,
              selected: _ordering == ApiOrdering.datetimeBrowse,
              onTap: () => _setOrdering(ApiOrdering.datetimeBrowse),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  String get _cacheTimeLabel {
    final cacheTime = _cacheTime;
    if (cacheTime == null) return '';
    final l10n = AppLocalizations.of(context)!;
    return l10n.refreshedAt(TimeFormat.relative(cacheTime, l10n));
  }

  Widget _buildToolbar(BuildContext context, double hp) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final cacheLabel = _cacheTimeLabel;
    return Padding(
      padding: EdgeInsets.fromLTRB(hp, AppSpacing.xs, hp, AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  BookshelfFilterButton(
                    showUpdateOnly: _showUpdateOnly,
                    showUnread: _showUnread,
                    onUpdateOnlyChanged: _setShowUpdateOnly,
                    onUnreadChanged: _setShowUnread,
                    onOpenRefreshSettings: () =>
                        showBookshelfRefreshSheet(context, _user),
                  ),
                  if (cacheLabel.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      cacheLabel,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ActionChip(
            avatar: const Icon(Icons.swap_vert, size: AppIconSize.md),
            label: Text(_orderingLabel(l10n)),
            onPressed: () => _showOrderingSheet(context),
          ),
        ],
      ),
    );
  }

  String _noFilteredMessage(AppLocalizations l10n) {
    if (_showUpdateOnly && _showUnread) {
      return l10n.noNovelUpdatesOrUnread;
    }
    return _showUnread ? l10n.noUnreadNovels : l10n.noNovelUpdates;
  }

  Widget _buildEmptyState(BuildContext context, {bool noFiltered = false}) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            noFiltered ? Icons.check_circle_outline : Icons.favorite_border,
            size: noFiltered ? AppIconSize.empty : AppIconSize.display,
            color: cs.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            noFiltered ? _noFilteredMessage(l10n) : l10n.novelEmptyShelf,
            style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (!noFiltered) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.goFindSomething(l10n.novelTitle),
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton.tonalIcon(
            onPressed: _refreshing
                ? null
                : () => unawaited(_load(silent: false, force: true)),
            icon: const Icon(Icons.refresh),
            label: Text(l10n.refreshButton),
          ),
        ],
      ),
    );
  }

  Widget _buildShelfGrid(double hp, double cardExtent) {
    final filtered = _isFiltering
        ? _items.where(_matchesFilter).toList()
        : _items;
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hp),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate((_, i) {
          final entry = filtered[i];
          final state = _readState(entry);
          final heroTagBase = NovelHeroTags.base(
            scope: 'novel-bookshelf',
            pathWord: entry.book.pathWord,
            index: i,
          );
          return Stack(
            children: [
              NovelBookCard(
                book: entry.book,
                heroTagBase: heroTagBase,
                onTap: () => _openBook(entry.book, heroTagBase),
                subtitle: entry.lastBrowseName,
                onLongPress: _removing.contains(entry.book.pathWord)
                    ? null
                    : () => unawaited(_confirmUncollect(entry.book)),
              ),
              if (state == BookshelfReadState.hasUpdate)
                const UpdateBadge()
              else if (state == BookshelfReadState.unread)
                const UnreadBadge(),
            ],
          );
        }, childCount: filtered.length),
        gridDelegate: novelBookshelfGridDelegate(cardExtent),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final cardExtent = ScreenLayout.cardExtent(screenWidth);
    return Scaffold(
      floatingActionButton: _showBackToTop
          ? BackToTopButton(onPressed: _scrollToTop)
          : null,
      body: !_user.isCopyLoggedIn || _unauthorized
          ? SafeArea(
              child: NovelEmptyView(
                message: l10n.novelCopyLoginRequired,
                icon: Icons.person_outline,
                action: FilledButton(
                  onPressed: _login,
                  child: Text(l10n.novelCopyLogin),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => _load(silent: false, force: true),
              edgeOffset: MediaQuery.paddingOf(context).top,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.metrics.axis == Axis.vertical) {
                    final show = notification.metrics.pixels > 400;
                    if (show != _showBackToTop) {
                      setState(() => _showBackToTop = show);
                    }
                    if (notification.metrics.pixels > 0 &&
                        notification.metrics.pixels >
                            notification.metrics.maxScrollExtent - 300) {
                      unawaited(_loadMore());
                    }
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      floating: true,
                      snap: true,
                      automaticallyImplyLeading: false,
                      toolbarHeight: 0,
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(60),
                        child: _buildToolbar(context, hp),
                      ),
                    ),
                    if (_refreshing && !_loading)
                      const SliverToBoxAdapter(
                        child: LinearProgressIndicator(),
                      ),
                    if (_failed && _items.isNotEmpty)
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: hp),
                        sliver: SliverToBoxAdapter(
                          child: InlineRetryNotice(
                            message: _loadError ?? l10n.refreshFailed,
                            onRetry: () => unawaited(_load(force: true)),
                          ),
                        ),
                      ),
                    if (_loading)
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: hp),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            (_, _) =>
                                const ShimmerShell(child: ComicCardSkeleton()),
                            childCount: 12,
                          ),
                          gridDelegate: novelBookshelfGridDelegate(cardExtent),
                        ),
                      )
                    else if (_failed && _items.isEmpty)
                      SliverErrorRetryView(
                        message: _loadError,
                        onRetry: () => unawaited(_load(force: true)),
                      )
                    else if (_items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyState(context),
                      )
                    else if (_isFiltering && !_items.any(_matchesFilter))
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyState(context, noFiltered: true),
                      )
                    else
                      _buildShelfGrid(hp, cardExtent),
                    if (!_loading && _offset < _total)
                      SliverToBoxAdapter(
                        child: LoadMoreFooter(
                          loading: _loadingMore,
                          onPressed: () => unawaited(_loadMore(retry: true)),
                          label: _moreFailed
                              ? l10n.retryButton
                              : l10n.loadMoreProgress(_offset, _total),
                          detail: _moreFailed ? _moreError : null,
                          horizontalPadding: hp,
                        ),
                      ),
                    const SliverPadding(
                      padding: EdgeInsets.only(bottom: AppSpacing.xl),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
