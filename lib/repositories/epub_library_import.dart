part of 'epub_library.dart';

Future<EpubBook> _runImport(
  String? input,
  String name,
  String root,
  String stage, {
  EpubLink? link,
}) async {
  final (book, warnings) = await Isolate.run(
    () => _workerOperation(() => _importBook(input, name, root, stage, link)),
  );
  _logEpubWarnings(warnings);
  return book;
}

(EpubBook, List<_EpubWarning>) _importBook(
  String? input,
  String name,
  String root,
  String stage,
  EpubLink? link,
) {
  final original = File(p.join(stage, _originalName));
  final source = input == null ? original : File(input);
  if (FileSystemEntity.typeSync(source.path) != FileSystemEntityType.file) {
    throw _notFound;
  }
  // Parse exactly the snapshot that was hashed. Mobile snapshots have already
  // been staged by the platform; only copies publish source.epub.
  final (digest, length) = _copyAndHash(
    source,
    input == null ? null : original,
  );
  final id = 'epub-$digest';
  final published = p.join(root, id);
  if (FileSystemEntity.typeSync(published, followLinks: false) !=
      FileSystemEntityType.notFound) {
    final record = _BookRecord.read(published);
    final snapshot = _readContent(published, record: record);
    final assets = {
      if (record.cover != null) p.join(published, record.cover!),
      for (final entry in snapshot.entries)
        for (final paragraph in entry.richParagraphs.values)
          if (paragraph.imagePath != null) paragraph.imagePath!,
    };
    for (final asset in assets) {
      if (FileSystemEntity.typeSync(asset, followLinks: false) !=
          FileSystemEntityType.file) {
        throw _corrupted;
      }
    }
    final warnings = <_EpubWarning>[];
    return (_recoverMetadata(published, record, warnings), warnings);
  }

  // Windows cannot rename the directory while source.epub is still open.
  final fileName = _epubFileName(name);
  final book = _parsePackage(original.path, Directory(stage), id, fileName);
  if (link != null) original.deleteSync();
  _writeJson(
    File(p.join(stage, _recordName)),
    {
      'v': link == null ? 1 : 2,
      if (link != null) 'link': link.toJson(),
      'id': id,
      'size': length,
      'title': book.title,
      'author': book.author,
      'fileName': fileName,
      'series': _seriesJson(book.metadata.series),
      'publicationDate': book.metadata.publicationDate,
      'publisher': book.metadata.publisher,
      'description': book.metadata.description,
      if (book.cover != null) 'cover': book.cover,
    },
    link == null ? _maxRecordBytes : _maxLinkedRecordBytes,
  );
  _writeJson(File(p.join(stage, _indexName)), {
    'chapters': [for (final chapter in book.chapters) chapter.title],
    'toc': [for (final item in book.toc) _tocJson(item)],
    'original': EpubOriginalLayout._(book.rightToLeft, book.pages)._toJson(),
  }, _maxIndexBytes);
  _writeJson(File(p.join(stage, _bodyName)), book.body, _maxBodyBytes);
  Directory(stage).renameSync(published);
  return (
    EpubBook(
      id: id,
      title: book.title,
      author: book.author,
      fileName: fileName,
      isLinked: link != null,
    )._withMetadata(book.metadata),
    const [],
  );
}

(Digest, int) _copyAndHash(File source, [File? original]) {
  if (source.lengthSync() > _maxOriginalBytes) throw _tooLarge;
  final reader = source.openSync();
  try {
    final writer = original?.openSync(mode: FileMode.write);
    try {
      final output = _DigestSink();
      final hasher = sha256.startChunkedConversion(output);
      var length = 0;
      while (true) {
        final bytes = reader.readSync(256 * 1024);
        if (bytes.isEmpty) break;
        length += bytes.length;
        if (length > _maxOriginalBytes) throw _tooLarge;
        writer?.writeFromSync(bytes);
        hasher.add(bytes);
      }
      writer?.flushSync();
      hasher.close();
      return (output.value!, length);
    } finally {
      writer?.closeSync();
    }
  } finally {
    reader.closeSync();
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

Map<String, Object?>? _seriesJson(_DeclaredSeries? series) => series == null
    ? null
    : {
        'title': series.title,
        'position': series.position,
        'identifier': series.identifier,
      };

_DeclaredSeries? _seriesFromJson(Object? raw) {
  if (raw case {'title': final String title, 'position': final num? position}) {
    final identifier = raw['identifier'];
    if (title.length <= 512 &&
        _elementSeriesTitle(title) != null &&
        (position == null || position.isFinite && position >= 0) &&
        (identifier == null ||
            identifier is String &&
                identifier.isNotEmpty &&
                identifier.length <= 512)) {
      return (
        title: title,
        position: position?.toDouble(),
        identifier: identifier is String ? identifier : null,
      );
    }
  }
  return null;
}

String? _publicationDateFromJson(Object? raw) =>
    raw is String && _normalizePublicationDate(raw) == raw ? raw : null;

String? _metadataStringFromJson(Object? raw, int limit) =>
    raw is String &&
        raw.isNotEmpty &&
        raw.trim() == raw &&
        raw.runes.take(limit + 1).length <= limit
    ? raw
    : null;
