part of 'epub_library.dart';

List<Object> _tocJson(NovelReaderTocItem item) => [
  item.title,
  item.target.entryIndex,
  item.target.paragraphIndex,
  item.depth,
];

Future<NovelVolumeDetail> _runReadDetail(String path) =>
    Isolate.run(() => _workerOperation(() => _readDetail(path)));

NovelVolumeDetail _readDetail(String path, {_BookRecord? record}) {
  final book = (record ?? _BookRecord.read(path)).book;
  final index = _readJson(File(p.join(path, _indexName)), _maxIndexBytes);
  if (index case {
    'chapters': final List chapters,
    'toc': final List toc,
  } when chapters.isNotEmpty && chapters.length <= _maxZipEntries) {
    final contents = <NovelContentEntry>[
      for (final chapter in chapters)
        if (chapter is String)
          NovelContentEntry(name: chapter, contentType: 1)
        else
          throw _corrupted,
    ];
    return NovelVolumeDetail(
      book: NovelBook(
        pathWord: book.id,
        uuid: book.id,
        name: book.title,
        authors: [
          if (book.author.isNotEmpty) NovelTag(name: book.author, pathWord: ''),
        ],
      ),
      volume: NovelVolume(
        id: EpubLibrary.volumeId,
        name: book.title,
        bookId: book.id,
        bookPathWord: book.id,
        count: contents.length,
        contents: contents,
      ),
      toc: [
        for (final item in toc)
          if (item
              case [
                final String title,
                final int entry,
                final int paragraph,
                final int depth,
              ]
              when entry >= 0 &&
                  entry < contents.length &&
                  paragraph >= 0 &&
                  depth >= 0)
            NovelReaderTocItem(
              title: title,
              target: NovelReaderTarget(
                entryIndex: entry,
                paragraphIndex: paragraph,
              ),
              depth: depth,
            )
          else
            throw _corrupted,
      ],
    );
  }
  throw _corrupted;
}

NovelVolumeContent _readContent(
  String path, {
  _BookRecord? record,
  EpubOriginalLayout? fixedLayout,
  String? fixedStage,
}) {
  final fixedPath = p.join(path, _fixedContentDirectory);
  final fixedPages = fixedLayout != null && fixedLayout.hasFixedPages
      ? _readFixedPages(fixedStage ?? fixedPath, fixedLayout)
      : const <int, List<Object?>>{};
  final detail = _readDetail(path, record: record);
  final raw = _readJson(File(p.join(path, _bodyName)), _maxBodyBytes);
  if (raw is! List || raw.length != detail.volume.contents.length) {
    throw _corrupted;
  }
  final entries = <NovelReaderEntry>[];
  final sizes = <int>[
    for (final chapter in raw)
      if (chapter is List && chapter.isNotEmpty)
        chapter.length
      else
        throw _corrupted,
  ];
  if (detail.toc!.any(
    (item) => item.target.paragraphIndex >= sizes[item.target.entryIndex],
  )) {
    throw _corrupted;
  }
  for (final (index, originalChapter) in raw.indexed) {
    final fixed = fixedPages[index];
    final chapter = fixed ?? originalChapter;
    if (chapter is! List) throw _corrupted;
    final paragraphs = <String>[];
    final rich = <int, NovelReaderRichParagraph>{};
    for (final (paragraph, data) in chapter.indexed) {
      if (data is String) {
        paragraphs.add(data);
      } else if (data case {'text': final String text}) {
        paragraphs.add(text);
        rich[paragraph] = _readRich(
          fixed == null ? path : fixedPath,
          data,
          text,
          sizes,
        );
        if (fixed != null && rich[paragraph]!.imagePath != null) {
          final image = p.basename(rich[paragraph]!.imagePath!);
          if (FileSystemEntity.typeSync(
                p.join(fixedStage ?? fixedPath, image),
                followLinks: false,
              ) !=
              FileSystemEntityType.file) {
            throw _corrupted;
          }
        }
      } else {
        throw _corrupted;
      }
    }
    entries.add(
      NovelReaderEntry(
        entryIndex: index,
        entry: detail.volume.contents[index],
        paragraphs: paragraphs,
        richParagraphs: rich,
        showTitle: false,
      ),
    );
  }
  return NovelVolumeContent(detail: detail, entries: entries);
}

NovelReaderRichParagraph _readRich(
  String path,
  Map data,
  String text,
  List<int> sizes,
) {
  final image = data['image'];
  final alt = data['alt'];
  final ratio = data['ratio'];
  final runs = data['runs'];
  if (image != null &&
      (image is! String ||
          !EpubLibrary._isAssetName(image) ||
          text.isNotEmpty)) {
    throw _corrupted;
  }
  final decodedRuns = <NovelReaderTextRun>[];
  var lastEnd = 0;
  if (runs is List) {
    for (final data in runs) {
      if (data
          case [
            final int start,
            final int end,
            final bool bold,
            final bool italic,
            final int? entry,
            final int? paragraph,
          ]
          when start >= lastEnd &&
              end > start &&
              end <= text.length &&
              (entry == null && paragraph == null ||
                  entry != null &&
                      paragraph != null &&
                      entry >= 0 &&
                      entry < sizes.length &&
                      paragraph >= 0 &&
                      paragraph < sizes[entry])) {
        decodedRuns.add(
          NovelReaderTextRun(
            start: start,
            end: end,
            bold: bold,
            italic: italic,
            target: entry == null
                ? null
                : NovelReaderTarget(
                    entryIndex: entry,
                    paragraphIndex: paragraph!,
                  ),
          ),
        );
        lastEnd = end;
      } else {
        throw _corrupted;
      }
    }
  }
  return NovelReaderRichParagraph(
    heading: data['heading'] == true,
    imagePath: image is String ? p.join(path, image) : null,
    imageAlt: alt is String ? alt : '',
    imageAspectRatio: ratio is num && ratio.isFinite && ratio > 0
        ? ratio.toDouble()
        : null,
    runs: decodedRuns,
  );
}
