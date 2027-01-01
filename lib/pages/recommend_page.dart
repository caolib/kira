import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/comic.dart' hide Theme;
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../widgets/app_back_button.dart';
import '../widgets/error_retry_view.dart';
import 'comic_listing_grid.dart';

/// 推荐漫画完整列表页
class RecommendPage extends StatefulWidget {
  const RecommendPage({super.key});

  @override
  State<RecommendPage> createState() => _RecommendPageState();
}

class _RecommendPageState extends State<RecommendPage>
    with ComicListingGrid<RecommendPage> {
  final _api = ApiClient();
  List<Comic> _comics = [];
  bool _loading = true;
  String? _error;
  int _offset = 0;
  bool _loadingMore = false;
  String? _loadMoreError;
  // 推荐接口不返回 total：以「某页返回空列表」作为到底标志。
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null || _loadMoreError != null) {
      setState(() {
        _error = null;
        _loadMoreError = null;
      });
    }
    try {
      final data = await _api.manga.getRecommendations(limit: 21);
      if (!mounted) return;
      setState(() {
        _comics = data;
        _offset = data.length;
        _hasMore = data.isNotEmpty;
        _loading = false;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'recommend_page.load',
        ),
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _error = NetworkError.message(e);
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final data = await _api.manga.getRecommendations(
        limit: 21,
        offset: _offset,
      );
      if (!mounted) return;
      setState(() {
        _comics.addAll(data);
        _offset = _comics.length;
        _hasMore = data.isNotEmpty;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'recommend_page.load_more',
        ),
      );
      if (mounted) {
        setState(() => _loadMoreError = NetworkError.message(e));
      }
    }
    if (mounted) {
      setState(() => _loadingMore = false);
    } else {
      _loadingMore = false;
    }
  }

  @override
  List<Comic> get listingComics => _comics;

  @override
  String get listingScope => 'recommend';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return buildComicListing(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.hotRecommend),
      ),
      loading: _loading,
      errorBody: _error != null && _comics.isEmpty
          ? ErrorRetryView(message: _error, onRetry: _load)
          : null,
      loadingMore: _loadingMore,
      onLoadMore: _loadMore,
      loadMoreLabel: !_loading && _hasMore ? l10n.loadMore : null,
      loadMoreError: _loadMoreError,
    );
  }
}
