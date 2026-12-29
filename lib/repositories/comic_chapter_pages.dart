import 'dart:async';

import '../api/api_client.dart';
import '../models/chapter.dart';
import '../utils/app_logger.dart';
import '../utils/app_storage.dart';
import '../utils/json_helpers.dart';

/// 一本漫画的一个分组。页码从 0 开始，内存缓存只在本次详情页内有效。
class ComicChapterPages {
  ComicChapterPages(this.pathWord, this.group)
    : _prefix =
          'comic_chapters_v1_${Uri.encodeComponent(pathWord)}/${Uri.encodeComponent(group)}/';

  static const pageSize = 100;
  final String pathWord;
  final String group;
  final String _prefix;
  final _session = <int, List<Chapter>>{};
  int? _total;

  // 总数不随各页保存，否则翻回旧页会把新页码和话数一起回滚。
  int? get knownTotal => _total;
  Future<int?> get total async => _total ??= await _read<int>('total');

  bool _isHistory(int page, int count) => (page + 1) * pageSize < count;

  /// 只接受新网络响应的总数，不能用 6 小时内的旧详情覆盖更新的目录。
  Future<void> updateTotal(int count, {bool reordered = false}) async {
    final old = await total;
    if (old == count && !reordered) return;
    final reset = reordered || (old != null && count < old);
    if (reset) {
      _session.clear();
    } else if (old != null) {
      // 旧末页可能只加载了一半，也可能满页但最后一话还没有 next。
      _session.removeWhere((page, _) => !_isHistory(page, old));
    }
    _total = count;
    if (reset) await _write(() => AppStorage.cache.removeByPrefix(_prefix));
    if (count > pageSize) {
      await _write(() => AppStorage.cache.put('${_prefix}total', count));
    }
  }

  Future<({List<Chapter> list, int total, bool cached})?> load(
    int page, {
    required bool Function() isCurrent,
    bool forceRefresh = false,
    bool cacheOnly = false,
  }) async {
    final count = await total;
    final memory = _session[page];
    if (!forceRefresh && memory != null && count != null) {
      return (list: memory, total: count, cached: true);
    }
    final previous = await _read<Map<String, dynamic>>('$page');
    final history = jsonList(previous, 'chapters');
    if (!forceRefresh &&
        count != null &&
        _isHistory(page, count) &&
        history.length == pageSize) {
      try {
        final chapters = history
            .whereType<Map<String, dynamic>>()
            .map(Chapter.fromJson)
            .toList();
        if (chapters.length == pageSize &&
            chapters.every((c) => c.uuid.isNotEmpty)) {
          if (!isCurrent()) return null;
          _session[page] = chapters;
          return (list: chapters, total: count, cached: true);
        }
      } catch (e, stack) {
        _warn(e, stack);
      }
    }
    if (cacheOnly || !isCurrent()) return null;

    final result = await ApiClient().manga.getChapterList(
      pathWord,
      group: group,
      offset: page * pageSize,
    );
    if (!isCurrent()) return null;
    final chapters = result.list;
    final oldIds = history.isNotEmpty
        ? history
              .whereType<Map<String, dynamic>>()
              .map((c) => jsonString(c, 'uuid'))
              .toList()
        : jsonList(previous, 'ids');
    // 正常追加不会改变已有 UUID 的位置。中途插话、替换或重排时整组按需重取。
    var reordered = false;
    for (var i = 0; i < oldIds.length && i < chapters.length; i++) {
      if (oldIds[i] != chapters[i].uuid) {
        reordered = true;
        break;
      }
    }
    await updateTotal(result.total, reordered: reordered);
    if (!isCurrent()) return null;
    _session[page] = chapters;
    if (result.total > pageSize && page * pageSize < result.total) {
      // 末页只留 UUID 用于下次核对顺序，不作为跨会话的目录命中。
      final fullHistory =
          _isHistory(page, result.total) && chapters.length == pageSize;
      if (fullHistory ||
          history.isNotEmpty ||
          reordered ||
          oldIds.length != chapters.length ||
          count != result.total) {
        final snapshot = fullHistory
            ? {'chapters': chapters.map((c) => c.toJson()).toList()}
            : {'ids': chapters.map((c) => c.uuid).toList()};
        await _write(() => AppStorage.cache.put('$_prefix$page', snapshot));
      }
    }
    return (list: chapters, total: result.total, cached: false);
  }

  Future<T?> _read<T>(String suffix) async {
    try {
      return await AppStorage.cache.getAs<T>('$_prefix$suffix');
    } catch (e, stack) {
      _warn(e, stack);
      return null;
    }
  }

  Future<void> _write(Future<void> Function() write) async {
    try {
      await write();
    } catch (e, stack) {
      // 缓存不可用不应阻断已成功的目录请求。
      _warn(e, stack);
    }
  }

  void _warn(Object error, StackTrace stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'comic_chapter_pages.cache',
      ),
    );
  }
}
