/// 双页阅读的排版模型：把「章节 + 章节内页码」映射成「第几个跨页」。
///
/// 纯计算、不依赖 Flutter，便于单测。跨页只在同一章节内部成对，
/// 不做跨章拼合：章节末页不足两页时独占一个跨页，回翻/前进的边界
/// 因此与「一章一页」的单页模式完全一致。
typedef DoublePageAnchor = ({int chapterIndex, int imageIndex});

/// 双页阅读的分组规则。
///
/// [coverAlone] 为 true 时，每话第一页（漫画里通常是跨页彩图/封面）
/// 单独占一个跨页，其后从第 2 页起两页一组：`[0]`、`[1,2]`、`[3,4]`…
/// 为 false 时从第一页起两页一组：`[0,1]`、`[2,3]`…
///
/// [widePages] 登记「本身已经是横向跨页的大图」（宽高比不小于
/// [wideAspectThreshold] 的页面）。这类图片与相邻单页并排时会被压到
/// 半屏高，看起来明显偏小，因此一律独占一个跨页、铺满整屏；它前后的
/// 单页按剩余顺序继续两两配对，不会因为它的插入而错位。
///
/// [anchor] 是续读锚点：指定某章某页必须成为所在跨页的首页。锚点起正向
/// 两两分组，锚点之前则【从锚点往回】两两分组，因此整章的奇偶只有一套，
/// 只有章首剩下的一页会单独成页——章节中间不会凭空多出一个只有单页的
/// 空白跨页，往回翻也不会有半屏空白。
///
/// 续读/刷新时用它锁定「上次停留的那一页」：进场时所有图片尺寸都还没解析，
/// 分不出哪些页是横向大图，先按锚点分组就能直接落到正确的位置；等尺寸补齐、
/// 前面的大图被识别出来时，也只是重新分组锚点之前的区间，锚点及其后的跨页
/// 编号不受影响，不会整体错位一页。
class DoublePageLayout {
  DoublePageLayout._(
    this._groups,
    this._spreadStarts,
    this.spreadCount,
    this.coverAlone,
  );

  factory DoublePageLayout.fromPageCounts(
    List<int> pageCounts, {
    bool coverAlone = true,
    Set<(int, int)> widePages = const {},
    DoublePageAnchor? anchor,
  }) {
    final groups = <List<DoublePageAnchor>>[];
    final starts = <int>[];
    var total = 0;
    for (var ci = 0; ci < pageCounts.length; ci++) {
      starts.add(total);
      final chapterGroups = _groupsForChapter(
        chapterIndex: ci,
        pages: pageCounts[ci],
        coverAlone: coverAlone,
        widePages: widePages,
        anchorImageIndex: anchor != null && anchor.chapterIndex == ci
            ? anchor.imageIndex
            : null,
      );
      groups.addAll(chapterGroups);
      total += chapterGroups.length;
    }
    return DoublePageLayout._(
      List<List<DoublePageAnchor>>.unmodifiable([
        for (final group in groups) List<DoublePageAnchor>.unmodifiable(group),
      ]),
      List<int>.unmodifiable(starts),
      total,
      coverAlone,
    );
  }

  /// 视为「横向跨页大图」的宽高比下限（宽 / 高 ≥ 1.2 即明显横向）。
  /// 取略大于 1 的阈值：正方形或近方形的单页不会被误判成跨页大图。
  static const double wideAspectThreshold = 1.2;

  /// 每个跨页由哪些页面组成（1 或 2 页，同一章节内）。
  final List<List<DoublePageAnchor>> _groups;
  final List<int> _spreadStarts;

  /// 整个章节链的跨页总数。
  final int spreadCount;

  /// 每话第一页是否单独成页。
  final bool coverAlone;

  int get chapterCount => _spreadStarts.length;

  static List<List<DoublePageAnchor>> _groupsForChapter({
    required int chapterIndex,
    required int pages,
    required bool coverAlone,
    required Set<(int, int)> widePages,
    int? anchorImageIndex,
  }) {
    final groups = <List<DoublePageAnchor>>[];
    if (pages <= 0) return groups;

    bool isWide(int index) => widePages.contains((chapterIndex, index));
    bool isCoverAlone(int index) => coverAlone && index == 0;
    DoublePageAnchor anchorOf(int index) =>
        (chapterIndex: chapterIndex, imageIndex: index);

    // [anchor] 指定「哪一页必须成为所在跨页的首页」，续读时用来锁定
    // 用户上次停留的那一页；缺省等于从章节开头分组（原有规则）。
    final anchor = anchorImageIndex == null
        ? 0
        : anchorImageIndex.clamp(0, pages - 1);

    // 锚点之前：从锚点往回两两配对，与锚点起的分组共用同一套奇偶。
    //
    // 不能像「自然顺序配对 + 把紧邻锚点的页面拆出来」那样处理：那会在章节
    // 中间留下一个只有单页的跨页（其余一侧是空白），续读后往回翻就会看到
    // 半屏空白。倒着配对则把落单页集中到章首——那里本来就允许单页（封面、
    // 扉页），也是唯一不会打断连续阅读的位置。
    final before = <List<DoublePageAnchor>>[];
    var end = anchor;
    while (end > 0) {
      final last = end - 1;
      if (isWide(last) || isCoverAlone(last)) {
        before.add([anchorOf(last)]);
        end = last;
        continue;
      }
      final prev = last - 1;
      if (prev >= 0 && !isWide(prev) && !isCoverAlone(prev)) {
        before.add([anchorOf(prev), anchorOf(last)]);
        end = prev;
        continue;
      }
      // 往前的邻页缺位（章首）或不能配对（横向大图/首图单页）：这一页单独成组。
      before.add([anchorOf(last)]);
      end = last;
    }
    groups.addAll(before.reversed);

    // 锚点及其之后的页面正向分组。
    var index = anchor;
    while (index < pages) {
      final current = anchorOf(index);
      // 横向大图（自身已是跨页）独占一屏；首图单页同理。
      if (isWide(index) || isCoverAlone(index)) {
        groups.add([current]);
        index++;
        continue;
      }
      final next = index + 1;
      if (next < pages && !isWide(next)) {
        groups.add([current, anchorOf(next)]);
        index += 2;
      } else {
        groups.add([current]);
        index++;
      }
    }
    return groups;
  }

  /// 指定章节占用的跨页数量。
  int spreadsInChapter(int chapterIndex) {
    if (chapterCount == 0) return 0;
    final ci = chapterIndex.clamp(0, chapterCount - 1);
    final start = _spreadStarts[ci];
    final end = ci + 1 < chapterCount ? _spreadStarts[ci + 1] : spreadCount;
    return end - start;
  }

  /// 「章节索引 + 章节内页码」所在的全局跨页序号。
  int spreadIndexOf(int chapterIndex, int imageIndex) {
    if (chapterCount == 0 || spreadCount <= 0) return 0;
    final ci = chapterIndex.clamp(0, chapterCount - 1);
    final search = (chapterIndex: ci, imageIndex: imageIndex);
    final chapterStart = _spreadStarts[ci];
    final chapterEnd = ci + 1 < chapterCount
        ? _spreadStarts[ci + 1]
        : spreadCount;
    for (var spread = chapterStart; spread < chapterEnd; spread++) {
      for (final anchor in _groups[spread]) {
        if (anchor.imageIndex == search.imageIndex) return spread;
      }
    }
    return chapterStart;
  }

  /// 全局跨页序号 -> 该跨页的首页（阅读顺序里的第一页）。
  DoublePageAnchor spreadStart(int spreadIndex) {
    if (chapterCount == 0 || spreadCount <= 0) {
      return (chapterIndex: 0, imageIndex: 0);
    }
    final target = spreadIndex.clamp(0, spreadCount - 1);
    return _groups[target].first;
  }

  /// 全局跨页序号 -> 组成该跨页的页面（1 或 2 页，同一章节内）。
  List<DoublePageAnchor> pagesInSpread(int spreadIndex) {
    if (chapterCount == 0 || spreadCount <= 0) return const [];
    return _groups[spreadIndex.clamp(0, spreadCount - 1)];
  }
}
