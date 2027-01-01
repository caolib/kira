import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../providers/repository_providers.dart';
import '../repositories/copy_topic_repository.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../widgets/back_to_top_button.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/load_more_footer.dart';

/// 专题两页共享分页与滚动行为。首屏由各页编排，详情先取介绍再取漫画。
mixin CopyTopicPaging<W extends ConsumerStatefulWidget, T> on ConsumerState<W> {
  CopyTopicRepository get repository => ref.read(copyTopicRepositoryProvider);
  String get logSource;
  Future<void> load({bool forceRefresh = false});
  Future<CopyTopicPage<T>> fetchMore(int offset);

  final _scrollController = ScrollController();
  final items = <T>[];
  bool loading = true;
  bool loadingMore = false;
  String? error;
  bool _hasMore = true;
  int _total = 0;
  String? _loadMoreError;
  bool _showBackToTop = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void resetPaging() {
    loading = true;
    loadingMore = false;
    _hasMore = true;
    _total = 0;
    error = null;
    _loadMoreError = null;
    items.clear();
  }

  void _append(CopyTopicPage<T> data) {
    // 保留重复记录，按实际累计条数偏移；即使未达总数，空页也停止。
    items.addAll(data.list);
    _total = data.total;
    _hasMore = data.list.isNotEmpty && items.length < _total;
  }

  void acceptFirstPage(CopyTopicPage<T> data) {
    _append(data);
    loading = false;
  }

  void failFirstPage(Object e, StackTrace stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        e,
        stackTrace: stack,
        source: '$logSource.load',
      ),
    );
    if (!mounted) return;
    setState(() {
      error = NetworkError.message(e);
      loading = false;
      _hasMore = false;
    });
  }

  Future<void> _loadMore() async {
    if (loading || loadingMore || !_hasMore) return;
    setState(() {
      loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final data = await fetchMore(items.length);
      if (!mounted) return;
      setState(() => _append(data));
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: '$logSource.load_more',
        ),
      );
      if (mounted) {
        setState(() => _loadMoreError = NetworkError.message(e));
      }
    }
    if (mounted) {
      setState(() => loadingMore = false);
    } else {
      loadingMore = false;
    }
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Widget? get backToTop =>
      _showBackToTop ? BackToTopButton(onPressed: _scrollToTop) : null;

  Widget buildResults(List<Widget> slivers) {
    return RefreshIndicator(
      onRefresh: () => load(forceRefresh: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          final metrics = notification.metrics;
          if (metrics.axis != Axis.vertical) return false;
          final shouldShow = metrics.pixels > 400;
          if (shouldShow != _showBackToTop) {
            setState(() => _showBackToTop = shouldShow);
          }
          if (metrics.pixels > 0 && metrics.extentAfter < 300) {
            _loadMore();
          }
          return false;
        },
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: slivers,
        ),
      ),
    );
  }

  Widget get errorSliver => SliverErrorRetryView(message: error, onRetry: load);

  Widget get emptySliver => SliverFillRemaining(
    hasScrollBody: false,
    child: Center(child: Text(AppLocalizations.of(context)!.noContent)),
  );

  List<Widget> footerSlivers(double hp) => [
    if (items.isNotEmpty && _hasMore)
      SliverToBoxAdapter(
        child: LoadMoreFooter(
          loading: loadingMore,
          onPressed: _loadMore,
          label: AppLocalizations.of(
            context,
          )!.loadMoreProgress(items.length, _total),
          detail: _loadMoreError,
          horizontalPadding: hp,
        ),
      ),
    const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
  ];
}
