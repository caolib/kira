import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../api/api_client.dart';
import '../api/manga/manga_api.dart';
import '../models/cached_repository.dart';
import '../models/comic.dart' hide Theme;
import '../models/copy_account_session.dart';
import '../models/user_manager.dart';
import '../utils/app_logger.dart';
import '../utils/json_helpers.dart';

class ComicBookshelfData {
  final List<BookshelfItem> items;
  final int total;
  final DateTime? cacheTime;
  final String? scope;
  final String? ordering;

  const ComicBookshelfData({
    required this.items,
    required this.total,
    this.cacheTime,
    this.scope,
    this.ordering,
  });

  factory ComicBookshelfData.fromJson(Map<String, dynamic> json) {
    final milliseconds = jsonInt(json, 'cache_time');
    return ComicBookshelfData(
      items: [
        for (final item in jsonList(json, 'items'))
          if (item is Map<String, dynamic>) BookshelfItem.fromJson(item),
      ],
      total: jsonInt(json, 'total'),
      cacheTime: milliseconds > 0 && milliseconds <= 8640000000000000
          ? DateTime.fromMillisecondsSinceEpoch(milliseconds)
          : null,
      scope: jsonString(json, 'scope'),
      ordering: jsonString(json, 'ordering'),
    );
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'total': total,
    'cache_time': cacheTime?.millisecondsSinceEpoch,
    'scope': scope,
    'ordering': ordering,
  };
}

/// Only the current selection shares CachedRepository's in-flight futures.
class ComicBookshelfRepository {
  ComicBookshelfRepository({UserManager? user, MangaApi? api})
    : _user = user ?? UserManager(),
      _api = api ?? ApiClient().manga;

  final UserManager _user;
  final MangaApi _api;
  _ComicShelfPartition? _active;
  String? _ordering;
  String get ordering => _ordering ?? _user.bookshelfOrdering;
  set ordering(String value) {
    if (value != ordering) _active = null;
    _ordering = value;
  }

  /// 主账号与小说账号可独立选择。沿用已有绑定；无绑定的旧记录同时区分
  /// 登录名，避免相同的服务端兜底 ID 合并不同用户。令牌不参与持久化。
  static String? scopeOf(UserManager user) {
    final identity = user.currentCredential?.identity;
    if (identity == null) return null;
    final bound = identity.accountId.isNotEmpty;
    final id = bound
        ? identity.accountId
        : CopyAccountSession.identityOf(
            userId: identity.userId,
            username: identity.username,
          );
    if (id == null) return null;
    final key = jsonEncode([
      identity.source,
      id,
      if (!bound) identity.username,
    ]);
    return sha256.convert(utf8.encode(key)).toString();
  }

  _ComicShelfPartition? get _partition {
    final active = _active;
    if (active != null && active.isCurrent()) return active;
    final scope = scopeOf(_user);
    if (scope == null) {
      _active = null;
      return null;
    }
    final selected = ordering;
    final token = _user.token;
    late final _ComicShelfPartition partition;
    partition = _ComicShelfPartition(
      api: _api,
      scope: scope,
      ordering: selected,
      cacheTtl: () => _user.bookshelfCacheTtl,
      isCurrent: () =>
          identical(_active, partition) &&
          selected == ordering &&
          token == _user.token &&
          scope == scopeOf(_user),
    );
    return _active = partition;
  }

  String? get cacheKey => _partition?.cacheKey;

  Future<ComicBookshelfData?> loadFromCache() async =>
      _partition?.loadFromCache();
  Future<void> saveToCache(ComicBookshelfData data) async =>
      _partition?.saveToCache(data);
  Future<void> invalidateCache() async => _partition?.invalidateCache();

  Future<ComicBookshelfData> load() => _load(refresh: false);
  Future<ComicBookshelfData> forceRefreshApi() => _load(refresh: true);

  Future<ComicBookshelfData> _load({required bool refresh}) async {
    final partition = _partition;
    if (partition == null) throw StateError('No comic bookshelf identity');
    // 即使等待期间 A → B → A，原来的请求也已经失效。
    void retireIfChanged() {
      if (identical(_active, partition) && !partition.isCurrent()) {
        _active = null;
      }
    }

    _user.addListener(retireIfChanged);
    try {
      final result = await (refresh
          ? partition.forceRefreshApi()
          : partition.load());
      partition.checkCurrent();
      return result;
    } finally {
      _user.removeListener(retireIfChanged);
    }
  }
}

class _ComicShelfPartition extends CachedRepository<ComicBookshelfData> {
  _ComicShelfPartition({
    required this.api,
    required this.scope,
    required this.ordering,
    required this.cacheTtl,
    required this.isCurrent,
  }) : super(
         cacheKey: 'bookshelf_comic_v2_${scope}_$ordering',
         skipApiIfCacheFresh: true,
         deserialize: ComicBookshelfData.fromJson,
         serialize: (data) => {
           ...data.toJson(),
           'scope': scope,
           'ordering': ordering,
         },
       );

  final MangaApi api;
  final String scope;
  final String ordering;
  final Duration Function() cacheTtl;
  final bool Function() isCurrent;

  void checkCurrent() {
    if (!isCurrent()) throw StateError('Comic bookshelf identity changed');
  }

  @override
  Future<ComicBookshelfData?> loadFromCache() async {
    try {
      final data = await super.loadFromCache();
      if (!isCurrent() ||
          data == null ||
          data.scope != scope ||
          data.ordering != ordering ||
          data.cacheTime == null ||
          DateTime.now().difference(data.cacheTime!) >= cacheTtl()) {
        return null;
      }
      return data;
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'comic_bookshelf.read_cache',
        ),
      );
      return null;
    }
  }

  @override
  Future<ComicBookshelfData> fetchFromApi() async {
    checkCurrent();
    final data = await api.getBookshelf(ordering: ordering);
    checkCurrent();
    return ComicBookshelfData(
      items: data.list,
      total: data.total,
      cacheTime: DateTime.now(),
      scope: scope,
      ordering: ordering,
    );
  }

  @override
  Future<void> saveToCache(ComicBookshelfData data) async {
    if (!isCurrent() ||
        (data.scope != null && data.scope != scope) ||
        (data.ordering != null && data.ordering != ordering)) {
      return;
    }
    await super.saveToCache(data);
  }
}
