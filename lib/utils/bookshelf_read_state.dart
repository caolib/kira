/// 书架顶部 Tab 的计数快照：未开启筛选时 [filtered] 为 null，开启筛选时为当前筛出数。
typedef BookshelfTabCount = ({int total, int? filtered});

/// 格式化书架顶部 Tab 标题：总数为 0 时不显示括号；未筛选显示 `(total)`；筛选中显示 `(filtered/total)`。
String formatBookshelfTabLabel(String title, BookshelfTabCount? count) {
  if (count == null || count.total <= 0) return title;
  final filtered = count.filtered;
  return filtered != null
      ? '$title ($filtered/${count.total})'
      : '$title (${count.total})';
}

/// 书架作品的阅读状态（三态互斥）。
enum BookshelfReadState {
  /// 已追平最新章节/卷，或作品尚无章节可判定。
  caughtUp,

  /// 曾有云端或本机阅读记录，且尚未读过最新章节/卷。
  hasUpdate,

  /// 作品已有章节/卷，且云端与本机均无任何阅读记录。
  unread,
}

/// 漫画和轻小说共用的筛选规则；多选取并集，不筛选时不读取作品状态。
class BookshelfFilter<T> {
  const BookshelfFilter({
    required this.showUpdateOnly,
    required this.showUnread,
    required this.readState,
  });

  final bool showUpdateOnly;
  final bool showUnread;
  final BookshelfReadState Function(T) readState;

  bool get isActive => showUpdateOnly || showUnread;

  bool matches(T item) {
    if (!isActive) return true;
    final state = readState(item);
    return (showUpdateOnly && state == BookshelfReadState.hasUpdate) ||
        (showUnread && state == BookshelfReadState.unread);
  }

  List<T> apply(List<T> items) =>
      isActive ? items.where(matches).toList() : items;

  /// 分母沿用服务端总数，分子只统计已加载的作品。
  BookshelfTabCount count(Iterable<T> items, {required int total}) =>
      (total: total, filtered: isActive ? items.where(matches).length : null);
}

/// 综合最新章节/卷、云端 `last_browse` 与本机累计已读集合，计算书架阅读状态。
BookshelfReadState resolveBookshelfReadState({
  required String? lastChapterId,
  required String? lastBrowseId,
  required Set<String>? localReadIds,
}) {
  final latest = lastChapterId?.trim();
  if (latest == null || latest.isEmpty) {
    return BookshelfReadState.caughtUp;
  }

  final browse = lastBrowseId?.trim();
  final hasRemoteRead = browse != null && browse.isNotEmpty;
  final hasLocalRead =
      localReadIds != null && localReadIds.any((id) => id.isNotEmpty);

  if (!hasRemoteRead && !hasLocalRead) {
    return BookshelfReadState.unread;
  }

  final remoteCaughtUp = hasRemoteRead && browse == latest;
  final localCaughtUp = localReadIds?.contains(latest) ?? false;
  if (remoteCaughtUp || localCaughtUp) {
    return BookshelfReadState.caughtUp;
  }

  return BookshelfReadState.hasUpdate;
}
