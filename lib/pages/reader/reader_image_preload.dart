import '../../models/chapter.dart';

/// 按页序列出中心图前后各 [range] 页内的网络图，包含中心图，不去重。
/// 中心章为本地章时整次跳过；相邻本地章的页仍占窗口，但不发请求。
Iterable<String> readerImagePreloadSources(
  List<ChapterDetail> chain, {
  required int chapterIndex,
  required int localIndex,
  required int range,
}) sync* {
  if (chain.isEmpty) return;
  final center = chain[chapterIndex.clamp(0, chain.length - 1)];
  if (center.isDownloaded) return;

  for (var offset = -range; offset <= range; offset++) {
    var ci = chapterIndex;
    var li = localIndex + offset;
    while (li < 0 && ci > 0) {
      ci--;
      li += chain[ci].contents.length;
    }
    while (li >= chain[ci].contents.length && ci < chain.length - 1) {
      li -= chain[ci].contents.length;
      ci++;
    }
    final chapter = chain[ci];
    if (li < 0 || li >= chapter.contents.length || chapter.isDownloaded) {
      continue;
    }
    yield chapter.contents[li];
  }
}
