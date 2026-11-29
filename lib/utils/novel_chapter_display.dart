import '../models/novel.dart';
import '../models/novel_reader_rich.dart';

/// API 返回的章节名常自带卷名前缀（如「第一卷 序」），目录与书签里
/// 与卷名拼接会得到「第一卷 · 第一卷 序」。这里只在展示层去重：
/// 前缀与卷名一致（含两侧空白差异）时去掉，其余场景一律保留原名，
/// 不修改任何原始数据或跳转索引。
String stripVolumePrefix(String chapterName, String volumeName) {
  final chapter = chapterName.trim();
  final volume = volumeName.trim();
  if (chapter.isEmpty || volume.isEmpty) return chapterName;
  if (chapter == volume) return chapter;
  if (chapter.length > volume.length &&
      chapter.startsWith(volume) &&
      _isSeparator(chapter.codeUnitAt(volume.length))) {
    return chapter.substring(volume.length).trim();
  }
  if (volume.length > chapter.length &&
      volume.startsWith(chapter) &&
      _isSeparator(volume.codeUnitAt(chapter.length))) {
    // 卷名本身以章节名开头（少见）：保持章节名，不再重复拼接。
    return chapter;
  }
  return chapterName.trim();
}

typedef _ChapterLabel = ({int paragraph, int depth, String title});
typedef _EntryLabels = ({String preceding, List<_ChapterLabel> labels});

final _epubChapterIndex = Expando<List<_EntryLabels>>();

String _epubChapterLabel(NovelVolumeDetail detail, String title) {
  final chapter = _distinctChapter(title.trim(), detail.volume.name.trim());
  return chapter == detail.book.name.trim() ? '' : chapter;
}

List<_EntryLabels> _indexEpubChapters(NovelVolumeDetail detail) {
  final count = detail.volume.contents.length;
  final entries = List.generate(count, (_) => <_ChapterLabel>[]);
  for (final item in detail.toc ?? const <NovelReaderTocItem>[]) {
    final target = item.target;
    if (target.entryIndex < 0 || target.entryIndex >= count) continue;
    final title = _epubChapterLabel(detail, item.title);
    if (title.isNotEmpty) {
      entries[target.entryIndex].add((
        paragraph: target.paragraphIndex,
        depth: item.depth,
        title: title,
      ));
    }
  }
  final indexed = <_EntryLabels>[];
  var preceding = '';
  for (final labels in entries) {
    labels.sort((a, b) {
      final byParagraph = a.paragraph.compareTo(b.paragraph);
      return byParagraph != 0 ? byParagraph : a.depth.compareTo(b.depth);
    });
    indexed.add((preceding: preceding, labels: labels));
    if (labels.isNotEmpty) preceding = labels.last.title;
  }
  return indexed;
}

/// A spine item can contain several chapters, and its first TOC label may
/// just be the book title. Resolve the link closest to this paragraph instead
/// of treating the spine item's label as the chapter throughout the file.
String epubChapterName(
  NovelVolumeDetail detail, {
  required int entryIndex,
  required int paragraphIndex,
}) {
  if (entryIndex < 0 || entryIndex >= detail.volume.contents.length) return '';
  final index = _epubChapterIndex[detail] ??= _indexEpubChapters(detail);
  final entry = index[entryIndex];
  final labels = entry.labels;
  var lo = 0;
  var hi = labels.length;
  while (lo < hi) {
    final mid = (lo + hi) ~/ 2;
    if (labels[mid].paragraph <= paragraphIndex) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo > 0) return labels[lo - 1].title;

  final fallback = _epubChapterLabel(
    detail,
    detail.volume.contents[entryIndex].name,
  );
  // Do not show the next chapter before reaching its anchor. If this XHTML
  // just continues the previous chapter, its HTML title can repeat the volume.
  if (fallback.isEmpty || labels.any((label) => label.title == fallback)) {
    return entry.preceding;
  }
  return fallback;
}

String novelHistoryLocation({
  required String bookName,
  required String volumeName,
  required String chapterName,
}) {
  final book = bookName.trim();
  final volume = volumeName.trim();
  final chapter = novelHistoryChapter(
    bookName: book,
    volumeName: volume,
    chapterName: chapterName,
  );
  return [
    if (volume.isNotEmpty && volume != book) volume,
    if (chapter.isNotEmpty) chapter,
  ].join(' · ');
}

String novelHistoryChapter({
  required String bookName,
  required String volumeName,
  required String chapterName,
}) {
  final chapter = _distinctChapter(chapterName.trim(), volumeName.trim());
  return chapter == bookName.trim() ? '' : chapter;
}

String _distinctChapter(String chapter, String volume) {
  if (chapter == volume) return '';
  if (volume.isNotEmpty &&
      chapter.startsWith(volume) &&
      chapter.length > volume.length &&
      _locationSeparator(chapter.codeUnitAt(volume.length))) {
    var start = volume.length;
    while (start < chapter.length &&
        _locationSeparator(chapter.codeUnitAt(start))) {
      start++;
    }
    return chapter.substring(start);
  }
  return chapter;
}

bool _locationSeparator(int codeUnit) =>
    _isSeparator(codeUnit) || codeUnit == 0x3a;

bool _isSeparator(int codeUnit) {
  final unit = String.fromCharCode(codeUnit);
  return unit.trim().isEmpty || unit == '·' || unit == '・' || unit == '：';
}
