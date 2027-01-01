import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/api_ordering.dart';
import '../models/comic.dart' hide Theme;
import '../theme/app_glyph.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../widgets/app_back_button.dart';
import '../widgets/error_retry_view.dart';
import 'comic_listing_grid.dart';

/// 漫画排行完整列表页，支持排序切换
class RankingPage extends StatefulWidget {
  final String? authorPathWord;
  final String? authorName;
  final String? themePathWord;
  final String? themeName;

  const RankingPage({
    super.key,
    this.authorPathWord,
    this.authorName,
    this.themePathWord,
    this.themeName,
  });

  const RankingPage.author({
    super.key,
    required this.authorPathWord,
    required this.authorName,
  }) : themePathWord = null,
       themeName = null;

  const RankingPage.theme({
    super.key,
    required this.themePathWord,
    required this.themeName,
  }) : authorPathWord = null,
       authorName = null;

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage>
    with ComicListingGrid<RankingPage> {
  final _api = ApiClient();
  List<Comic> _comics = [];
  bool _loading = true;
  String? _error;
  int _offset = 0;
  int _total = 0;
  bool _loadingMore = false;
  String? _loadMoreError;
  late String _ordering;

  bool get _isAuthorMode => widget.authorPathWord?.isNotEmpty == true;
  bool get _isThemeMode => widget.themePathWord?.isNotEmpty == true;
  String _title(AppLocalizations l10n) => _isAuthorMode
      ? (widget.authorName?.isNotEmpty == true
            ? widget.authorName!
            : l10n.rankingAuthorWorks)
      : _isThemeMode
      ? (widget.themeName?.isNotEmpty == true
            ? widget.themeName!
            : l10n.rankingThemeWorks)
      : l10n.comicRanking;
  @override
  String get listingScope => _isAuthorMode
      ? 'author-${widget.authorPathWord}'
      : _isThemeMode
      ? 'theme-${widget.themePathWord}'
      : 'ranking';
  String _emptyText(AppLocalizations l10n) => _isAuthorMode
      ? l10n.rankingNoAuthorWorks
      : _isThemeMode
      ? l10n.rankingNoThemeWorks
      : l10n.rankingNoComics;

  @override
  void initState() {
    super.initState();
    _ordering = _isFilteredMode
        ? ApiOrdering.popular
        : ApiOrdering.datetimeUpdated;
    _load();
  }

  bool get _isFilteredMode => _isAuthorMode || _isThemeMode;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _loadMoreError = null;
      _comics = [];
      _offset = 0;
    });
    try {
      final data = await _api.manga.getComicList(
        ordering: _ordering,
        author: widget.authorPathWord,
        theme: widget.themePathWord,
      );
      if (!mounted) return;
      setState(() {
        _comics = data.list;
        _total = data.total;
        _offset = data.list.length;
        _loading = false;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'ranking_page.load',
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
    if (_loadingMore || _offset >= _total) return;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final data = await _api.manga.getComicList(
        ordering: _ordering,
        offset: _offset,
        author: widget.authorPathWord,
        theme: widget.themePathWord,
      );
      if (!mounted) return;
      setState(() {
        _comics.addAll(data.list);
        _offset = _comics.length;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'ranking_page.load_more',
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return buildComicListing(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(_title(l10n), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: ApiOrdering.popular,
                  label: Text(l10n.popularOrder),
                  icon: const Icon(AppGlyph.heat, size: 16),
                ),
                ButtonSegment(
                  value: ApiOrdering.datetimeUpdated,
                  label: Text(l10n.updateOrder),
                  icon: const Icon(AppGlyph.recent, size: 16),
                ),
              ],
              selected: {_ordering},
              onSelectionChanged: (v) {
                _ordering = v.first;
                _load();
              },
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
      loading: _loading,
      empty: _error == null
          ? Center(child: Text(_emptyText(l10n)))
          : ErrorRetryView(message: _error, onRetry: _load),
      loadingMore: _loadingMore,
      onLoadMore: _loadMore,
      loadMoreLabel: _comics.isNotEmpty && _offset < _total
          ? l10n.loadMoreProgress(_offset, _total)
          : null,
      loadMoreError: _loadMoreError,
    );
  }
}
