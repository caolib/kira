/// A position in a source document, independent of reader settings and pages.
class NovelReaderTarget {
  const NovelReaderTarget({required this.entryIndex, this.paragraphIndex = 0});

  final int entryIndex;
  final int paragraphIndex;
}

class NovelReaderTocItem {
  const NovelReaderTocItem({
    required this.title,
    required this.target,
    this.depth = 0,
  });

  final String title;
  final NovelReaderTarget target;
  final int depth;
}

/// Style and optional internal link over a UTF-16 range of original text.
class NovelReaderTextRun {
  const NovelReaderTextRun({
    required this.start,
    required this.end,
    this.bold = false,
    this.italic = false,
    this.target,
  });

  final int start;
  final int end;
  final bool bold;
  final bool italic;
  final NovelReaderTarget? target;
}

/// Presentation data keyed to the same stable slots as the plain text.
class NovelReaderRichParagraph {
  const NovelReaderRichParagraph({
    this.runs = const [],
    this.imagePath,
    this.imageAlt = '',
    this.imageAspectRatio,
    this.heading = false,
  });

  final List<NovelReaderTextRun> runs;
  final String? imagePath;
  final String imageAlt;
  final double? imageAspectRatio;
  final bool heading;
}
