part of 'epub_library.dart';

const _originalName = 'source.epub';
const _recordName = 'book.json';
const _seriesCacheName = 'series_v1.json';
const _maxSeriesCacheBytes = 32 * 1024;
const _indexName = 'index.json';
const _bodyName = 'content.json';
const _maxOriginalBytes = 128 * 1024 * 1024;
const _maxAssetBytes = 24 * 1024 * 1024;
const _maxBodyBytes = 64 * 1024 * 1024;
const _maxIndexBytes = 4 * 1024 * 1024;
const _maxRecordBytes = 32 * 1024;
const _maxLinkedRecordBytes = 128 * 1024;
const _corrupted = EpubException(EpubError.corrupted);
const _tooLarge = EpubException(EpubError.tooLarge);
const _notFound = EpubException(EpubError.notFound);

Future<T> _epubOperation<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on EpubException {
    rethrow;
  } catch (error, stack) {
    _logEpub(error, stack);
    Error.throwWithStackTrace(_classifyEpubError(error), stack);
  }
}

// Wrap exceptions before they leave the worker: archive/XML/IO exceptions may
// include entry names, document snippets, or the user's original file path.
T _workerOperation<T>(T Function() action) {
  try {
    return action();
  } on EpubException {
    rethrow;
  } catch (error, stack) {
    Error.throwWithStackTrace(_classifyEpubError(error), stack);
  }
}

EpubException _classifyEpubError(Object error) => switch (error) {
  PlatformException(code: 'source_too_large') => _tooLarge,
  PlatformException(code: 'source_changed') => const EpubException(
    EpubError.sourceChanged,
  ),
  PlatformException(code: 'source_unavailable') ||
  MissingPluginException() => const EpubException(EpubError.sourceUnavailable),
  PlatformException(code: 'source_delete_denied') => const EpubException(
    EpubError.sourceDeleteDenied,
  ),
  FormatException() ||
  XmlException() ||
  ArchiveException() ||
  RangeError() => _corrupted,
  _ => const EpubException(EpubError.io),
};

String _epubWarningMessage(Object error) =>
    error is EpubException ? error.toString() : 'EPUB: ${error.runtimeType}';

void _logEpub(Object error, StackTrace stack) =>
    _logEpubWarning(_epubWarningMessage(error), stack);

void _logEpubWarning(String message, StackTrace stack) => unawaited(
  AppLogger.instance.recordWarning(
    message,
    stackTrace: stack,
    source: 'epub.library',
  ),
);

Future<void> _discardStage(Directory directory) async {
  try {
    if (await directory.exists()) await directory.delete(recursive: true);
  } on FileSystemException catch (error, stack) {
    // Leave the marked directory unpublished; the next launch can retry.
    _logEpub(error, stack);
  }
}

typedef _EpubWarning = (String, StackTrace);

Future<List<EpubBook>> _runListBooks(String root) async {
  final (books, warnings) = await Isolate.run(
    () => _workerOperation(() => _listBooks(root)),
  );
  _logEpubWarnings(warnings);
  return books;
}

void _logEpubWarnings(List<_EpubWarning> warnings) {
  for (final (message, stack) in warnings) {
    _logEpubWarning(message, stack);
  }
}

(List<EpubBook>, List<_EpubWarning>) _listBooks(String root) {
  final books = <EpubBook>[];
  final warnings = <_EpubWarning>[];
  for (final entity in Directory(root).listSync(followLinks: false)) {
    if (entity is! Directory ||
        !EpubLibrary.isBookId(p.basename(entity.path))) {
      continue;
    }
    try {
      final record = _BookRecord.read(entity.path, verifyOriginal: false);
      books.add(_recoverMetadata(entity.path, record, warnings));
    } on EpubException catch (error, stack) {
      // One missing/damaged book must not hide the rest of the library.
      warnings.add((_epubWarningMessage(error), stack));
    } on FileSystemException catch (error, stack) {
      warnings.add((_epubWarningMessage(error), stack));
    } on FormatException catch (error, stack) {
      warnings.add((_epubWarningMessage(error), stack));
    }
  }
  books.sort((left, right) {
    final byTitle = left.title.compareTo(right.title);
    return byTitle == 0 ? left.id.compareTo(right.id) : byTitle;
  });
  return (books, warnings);
}

bool _usesLink(String root, EpubLink link) {
  for (final entity in Directory(root).listSync(followLinks: false)) {
    if (entity is! Directory ||
        !EpubLibrary.isBookId(p.basename(entity.path))) {
      continue;
    }
    final existing = _BookRecord.read(entity.path, verifyOriginal: false).link;
    if (existing?.kind == link.kind && existing?.token == link.token) {
      return true;
    }
  }
  return false;
}

EpubBook _recoverMetadata(
  String path,
  _BookRecord record,
  List<_EpubWarning> warnings,
) {
  final book = record.book;
  var seriesKnown = record.seriesKnown;
  var dateKnown = record.publicationDateKnown;
  var publisherKnown = record.publisherKnown;
  var descriptionKnown = record.descriptionKnown;
  if (seriesKnown && dateKnown && publisherKnown && descriptionKnown) {
    return book;
  }

  var series = book._series;
  var date = book.publicationDate;
  var publisher = book.publisher;
  var description = book.description;
  final cache = File(p.join(path, _seriesCacheName));
  try {
    if (FileSystemEntity.typeSync(cache.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      final raw = _readJson(cache, _maxSeriesCacheBytes);
      if (raw case {'v': 1, 'id': final String id} when id == book.id) {
        final seriesData = raw['series'];
        final cachedSeries = _seriesFromJson(seriesData);
        final validSeries =
            raw.containsKey('series') &&
            (seriesData == null || cachedSeries != null);
        if (!seriesKnown && validSeries) {
          series = cachedSeries;
          seriesKnown = true;
        }
        // Older series_v1 files have no date key. An explicit null marks a
        // completed lookup, even if the package provided no usable date.
        final dateData = raw['publicationDate'];
        final cachedDate = _publicationDateFromJson(dateData);
        final validDate = dateData == null || cachedDate != null;
        if (!dateKnown && validDate && raw.containsKey('publicationDate')) {
          date = cachedDate;
          dateKnown = true;
        }
        final publisherData = raw['publisher'];
        final cachedPublisher = _metadataStringFromJson(
          publisherData,
          _maxPublisherLength,
        );
        final validPublisher = publisherData == null || cachedPublisher != null;
        if (!publisherKnown && validPublisher && raw.containsKey('publisher')) {
          publisher = cachedPublisher;
          publisherKnown = true;
        }
        final descriptionData = raw['description'];
        final cachedDescription = _metadataStringFromJson(
          descriptionData,
          _maxDescriptionLength,
        );
        final validDescription =
            descriptionData == null || cachedDescription != null;
        if (!descriptionKnown &&
            validDescription &&
            raw.containsKey('description')) {
          description = cachedDescription;
          descriptionKnown = true;
        }
        if (!validSeries ||
            !validDate ||
            !validPublisher ||
            !validDescription) {
          throw _corrupted;
        }
      } else {
        throw _corrupted;
      }
    }
  } on EpubException catch (error, stack) {
    warnings.add((_epubWarningMessage(error), stack));
  } on FormatException catch (error, stack) {
    warnings.add((_epubWarningMessage(error), stack));
  } on FileSystemException catch (error, stack) {
    warnings.add((_epubWarningMessage(error), stack));
  }

  if (!book.isLinked &&
      (!seriesKnown || !dateKnown || !publisherKnown || !descriptionKnown)) {
    try {
      final metadata = _workerOperation(
        () => _readPackageMetadata(record.original(path)),
      );
      if (!seriesKnown) series = metadata.series;
      if (!dateKnown) date = metadata.publicationDate;
      if (!publisherKnown) publisher = metadata.publisher;
      if (!descriptionKnown) description = metadata.description;
      // Cache successful reads, including absence, without changing the record
      // or source EPUB. Keep known metadata if probing or publication fails.
      _writeMetadataCache(cache, book.id, (
        series: series,
        publicationDate: date,
        publisher: publisher,
        description: description,
      ), warnings);
    } on EpubException catch (error, stack) {
      warnings.add((_epubWarningMessage(error), stack));
    } on FileSystemException catch (error, stack) {
      warnings.add((_epubWarningMessage(error), stack));
    }
  }
  return book._withMetadata((
    series: series,
    publicationDate: date,
    publisher: publisher,
    description: description,
  ));
}

void _writeMetadataCache(
  File cache,
  String id,
  _PackageMetadata metadata,
  List<_EpubWarning> warnings,
) {
  final stage = cache.parent.parent.createTempSync('.series-');
  try {
    final tmp = File(p.join(stage.path, _seriesCacheName));
    _writeJson(tmp, {
      'v': 1,
      'id': id,
      'series': _seriesJson(metadata.series),
      'publicationDate': metadata.publicationDate,
      'publisher': metadata.publisher,
      'description': metadata.description,
    }, _maxSeriesCacheBytes);
    tmp.renameSync(cache.path);
  } finally {
    try {
      stage.deleteSync(recursive: true);
    } on FileSystemException catch (error, stack) {
      warnings.add((_epubWarningMessage(error), stack));
    }
  }
}
