import 'novel_reader_document.dart';

extension NovelParagraphHighlight on NovelReaderParagraph {
  /// 书签与朗读高亮都按原始段落匹配；锚点未指定卷时不限制卷号。
  bool matchesHighlight(NovelReaderAnchor? anchor) =>
      anchor != null &&
      anchor.entryIndex == entry.entryIndex &&
      anchor.paragraphIndex == paragraphIndex &&
      (anchor.volumeId.isEmpty || anchor.volumeId == volumeId);
}
