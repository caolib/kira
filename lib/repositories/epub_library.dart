import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../models/novel.dart';
import '../models/novel_reader_rich.dart';
import '../utils/app_logger.dart';
import 'epub_linked_source.dart';
import 'novel_reader_source.dart';

export 'epub_linked_source.dart';

part 'epub_archive.dart';
part 'epub_original.dart';
part 'epub_original_markup.dart';
part 'epub_package.dart';
part 'epub_fixed_content.dart';
part 'epub_series.dart';
part 'epub_xhtml.dart';

enum EpubError {
  drm,
  fixedLayout,
  tooLarge,
  corrupted,
  notFound,
  io,
  sourceUnavailable,
  sourceChanged,
  sourceDeleteDenied,
  originalDeleted,
}

class EpubException implements Exception {
  const EpubException(this.error);

  final EpubError error;

  @override
  String toString() => 'EPUB: ${error.name}';
}

class EpubBook {
  const EpubBook({
    required this.id,
    required this.title,
    this.author = '',
    this.fileName = '',
    this.seriesTitle,
    this.seriesPosition,
    this.seriesIdentifier,
    this.publicationDate,
    this.publisher,
    this.description,
    this.isLinked = false,
  });

  final String id;
  final String title;
  final String author;
  final String fileName;
  final String? seriesTitle;
  final double? seriesPosition;
  final String? seriesIdentifier;

  /// Declared publication date at its original precision: YYYY, YYYY-MM, or YYYY-MM-DD.
  final String? publicationDate;
  final String? publisher;

  /// Plain text from the volume's own description, not a series-wide synopsis.
  final String? description;
  final bool isLinked;

  /// Declared series position or an explicit volume suffix, never a list index.
  double? get volumeNumber => _seriesVolume(this)?.position;

  /// True only for a recognized special suffix, not for every unnumbered book.
  bool get isSeriesSpecial => _seriesVolume(this)?.special ?? false;

  _DeclaredSeries? get _series => switch (seriesTitle) {
    final title? => (
      title: title,
      position: seriesPosition,
      identifier: seriesIdentifier,
    ),
    null => null,
  };

  EpubBook _withMetadata(_PackageMetadata metadata) => EpubBook(
    id: id,
    title: title,
    author: author,
    fileName: fileName,
    seriesTitle: metadata.series?.title,
    seriesPosition: metadata.series?.position,
    seriesIdentifier: metadata.series?.identifier,
    publicationDate: metadata.publicationDate,
    publisher: metadata.publisher,
    description: metadata.description,
    isLinked: isLinked,
  );
}

/// Stores parsed books and either a private copy or a link to the original.
class EpubLibrary {
  EpubLibrary({
    Future<Directory> Function()? rootDirectory,
    this.linkedSources = const EpubLinkedSourceAccess(),
  }) : _rootDirectory = rootDirectory ?? _documentsLibrary;

  final EpubLinkedSourceAccess linkedSources;

  static const volumeId = 'book';
  static final _bookId = RegExp(r'^epub-[a-f0-9]{64}$');
  static final _assetName = RegExp(r'image-[0-9]{1,4}\.(png|jpg|gif|webp)');

  static bool _isAssetName(String name) =>
      _assetName.matchAsPrefix(name)?.end == name.length;
  static final _initialized = <String, Future<void>>{};
  static final _mutations = <String, Future<void>>{};

  final Future<Directory> Function() _rootDirectory;

  static bool isBookId(String id) => id.length == 69 && _bookId.hasMatch(id);

  static Future<Directory> _documentsLibrary() async => Directory(
    p.join((await getApplicationDocumentsDirectory()).path, 'epub_library_v1'),
  );

  Future<Directory> _root() async {
    final root = Directory(p.normalize((await _rootDirectory()).absolute.path));
    final type = await FileSystemEntity.type(root.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await root.create(recursive: true);
    } else if (type != FileSystemEntityType.directory) {
      throw const EpubException(EpubError.io);
    }
    final init = _initialized.putIfAbsent(root.path, () => _clearStaging(root));
    try {
      await init;
    } catch (error, stack) {
      if (identical(_initialized[root.path], init)) {
        unawaited(_initialized.remove(root.path));
      }
      Error.throwWithStackTrace(error, stack);
    }
    return root;
  }

  static Future<void> _clearStaging(Directory root) async {
    await for (final entity in root.list(followLinks: false)) {
      if (entity is Directory &&
          (p.basename(entity.path).startsWith('.import-') ||
              p.basename(entity.path).startsWith('.delete-') ||
              p.basename(entity.path).startsWith('.series-'))) {
        await _discardStage(entity);
      }
    }
  }

  static Future<T> _serial<T>(
    Directory root,
    Future<T> Function() action,
  ) async {
    final previous = _mutations[root.path];
    final done = Completer<void>();
    _mutations[root.path] = done.future;
    try {
      await previous;
      return await action();
    } finally {
      done.complete();
      if (identical(_mutations[root.path], done.future)) {
        unawaited(_mutations.remove(root.path));
      }
    }
  }

  Future<List<EpubBook>> listBooks() => _epubOperation(() async {
    final root = await _root();
    // A legacy lookup may publish a sidecar; serialize with import/delete so
    // its files cannot keep a book directory open during a Windows rename.
    return _serial(root, () => _runListBooks(root.path));
  });

  Future<EpubBook> importFile(String path, {required String fileName}) =>
      _epubOperation(() async {
        final root = await _root();
        return _serial(root, () async {
          final stage = await root.createTemp('.import-');
          try {
            return await _runImport(path, fileName, root.path, stage.path);
          } finally {
            await _discardStage(stage);
          }
        });
      });

  Future<EpubBook?> importSelection(
    EpubFileSelection file, {
    required bool linked,
  }) async {
    if (file.ticket case final ticket?) {
      if (linked) {
        final link = await _epubOperation(
          () => linkedSources.linkSelection(ticket),
        );
        return importLink(link, fileName: file.name);
      }
      return importStaged((path, limit) async {
        await linkedSources.stageSelection(ticket, path, limit);
        return file.name;
      });
    }
    final path = file.path;
    if (path == null || path.isEmpty) return null;
    if (linked) {
      return importLink(EpubLink(EpubLinkKind.file, path), fileName: file.name);
    }
    return importFile(path, fileName: file.name);
  }

  /// Copies a document using its temporary read grant without persisting it.
  /// The platform writes directly into the unpublished import directory.
  Future<EpubBook?> importStaged(
    Future<String?> Function(String stagedPath, int maxBytes) stageIncoming,
  ) => _epubOperation(() async {
    final root = await _root();
    return _serial(root, () async {
      final stage = await root.createTemp('.import-');
      try {
        final name = await stageIncoming(
          p.join(stage.path, _originalName),
          _maxOriginalBytes,
        );
        if (name == null) return null;
        return await _runImport(null, name, root.path, stage.path);
      } finally {
        await _discardStage(stage);
      }
    });
  });

  Future<EpubBook> importLink(EpubLink link, {required String fileName}) =>
      _epubOperation(() async {
        final root = await _root();
        return _serial(root, () async {
          try {
            final stage = await root.createTemp('.import-');
            try {
              String? input;
              if (link.kind == EpubLinkKind.file) {
                input = (await _desktopOriginal(link, root)).path;
              } else {
                await linkedSources.stage(
                  link,
                  p.join(stage.path, _originalName),
                  _maxOriginalBytes,
                );
              }
              return await _runImport(
                input,
                fileName,
                root.path,
                stage.path,
                link: link,
              );
            } finally {
              await _discardStage(stage);
            }
          } finally {
            // Failed or duplicate imports must not retain an unused URI grant.
            await _releaseUnused(root, link);
          }
        });
      });

  Future<void> deleteBook(String id, {bool deleteOriginal = false}) =>
      _epubOperation(() async {
        final root = await _root();
        final bookPath = _bookPath(root, id);
        await _serial(root, () async {
          final type = await FileSystemEntity.type(
            bookPath,
            followLinks: false,
          );
          if (type == FileSystemEntityType.notFound) return;
          if (type != FileSystemEntityType.directory) throw _notFound;
          // No external path is stored for copies, including legacy records.
          final record = _BookRecord.read(bookPath, verifyOriginal: false);
          final link = record.link;
          final stage = await root.createTemp('.delete-');
          var originalDeleted = false;
          try {
            if (deleteOriginal && link != null) {
              // Keep the library entry published if the external delete fails.
              await _accessOriginal(root, record, link, delete: true);
              originalDeleted = true;
            }
            await Directory(bookPath).rename(p.join(stage.path, 'book'));
          } catch (error, stack) {
            if (!originalDeleted) rethrow;
            _logEpub(error, stack);
            Error.throwWithStackTrace(
              const EpubException(EpubError.originalDeleted),
              stack,
            );
          } finally {
            await _discardStage(stage);
          }
          if (link != null) await _releaseUnused(root, link);
        });
      });

  Future<void> _releaseUnused(Directory root, EpubLink link) async {
    if (link.kind != EpubLinkKind.android) return;
    final path = root.path;
    try {
      final used = await Isolate.run(() => _usesLink(path, link));
      if (!used) await linkedSources.release(link);
    } catch (error, stack) {
      _logEpub(error, stack);
    }
  }

  Future<void> _accessOriginal(
    Directory root,
    _BookRecord record,
    EpubLink link, {
    bool delete = false,
  }) async {
    final digest = record.book.id.substring('epub-'.length);
    if (link.kind == EpubLinkKind.file) {
      final file = await _desktopOriginal(link, root);
      final path = file.path;
      final size = record.size;
      final matches = await Isolate.run(() {
        final source = File(path);
        if (source.lengthSync() != size) return false;
        final (actual, length) = _copyAndHash(source);
        return length == size && actual.toString() == digest;
      });
      if (!matches) {
        throw const EpubException(EpubError.sourceChanged);
      }
      if (delete) {
        // Refuse a redirected path, including a symlink introduced after import.
        await _desktopOriginal(link, root);
        await file.delete();
      }
    } else if (delete) {
      await linkedSources.delete(link, digest, record.size);
    } else {
      await linkedSources.verify(link, digest, record.size);
    }
  }

  static Future<File> _desktopOriginal(EpubLink link, Directory root) async {
    if (!p.isAbsolute(link.token)) {
      throw const EpubException(EpubError.sourceUnavailable);
    }
    final file = File(p.normalize(link.token));
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const EpubException(EpubError.sourceUnavailable);
    }
    final resolved = p.normalize(await file.resolveSymbolicLinks());
    final library = p.normalize(await root.resolveSymbolicLinks());
    if (!p.equals(file.path, resolved) || p.isWithin(library, resolved)) {
      throw const EpubException(EpubError.sourceUnavailable);
    }
    return file;
  }

  /// Resolve a cover by stable book ID, including for existing bookmarks.
  Future<File?> coverFile(String id) => _epubOperation(() async {
    final bookPath = _bookPath(await _root(), id);
    final String? path;
    try {
      path = _BookRecord.read(bookPath, verifyOriginal: false).cover;
    } on EpubException catch (error) {
      if (error.error == EpubError.notFound) return null;
      rethrow;
    }
    if (path == null) return null;
    final file = File(p.join(bookPath, path));
    return await FileSystemEntity.type(file.path, followLinks: false) ==
            FileSystemEntityType.file
        ? file
        : null;
  });

  static String _bookPath(Directory root, String id) {
    if (!isBookId(id)) throw const EpubException(EpubError.notFound);
    return p.join(root.path, id);
  }
}

/// One logical volume, with no remote identifiers or network fallback.
class EpubNovelReaderSource implements NovelReaderSource {
  const EpubNovelReaderSource(this.library);

  final EpubLibrary library;

  @override
  bool get localOnly => true;

  @override
  Future<List<NovelVolume>> loadVolumes(String pathWord) async => [
    (await loadVolumeDetail(pathWord, EpubLibrary.volumeId)).volume,
  ];

  @override
  Future<NovelVolumeDetail> loadVolumeDetail(
    String pathWord,
    String volumeId,
  ) => _epubOperation(() async {
    final path = await _path(pathWord, volumeId);
    return _runReadDetail(path);
  });

  @override
  Future<NovelVolumeContent?> loadContent(
    String pathWord,
    String volumeId, {
    bool refresh = false,
    bool cachedOnly = false,
  }) => _epubOperation(() async {
    final path = await _path(pathWord, volumeId);
    final record = _BookRecord.read(path, verifyOriginal: false);
    final layout = await Isolate.run(
      () => _workerOperation(() => _EpubPackageIndex.read(path)),
    );
    final derived = Directory(p.join(path, _fixedContentDirectory));
    if (layout != null &&
        layout.hasFixedPages &&
        await FileSystemEntity.type(derived.path, followLinks: false) ==
            FileSystemEntityType.notFound) {
      return _withOriginal(
        path,
        (original) => _prepareFixedContent(path, original, layout),
      );
    }
    if (record.link case final link?) {
      await library._accessOriginal(Directory(p.dirname(path)), record, link);
    }
    return Isolate.run(
      () => _workerOperation(() => _readContent(path, fixedLayout: layout)),
    );
  });

  Future<EpubOriginalLayout?> loadOriginalLayout(
    String id, {
    required bool allowLegacy,
  }) => _epubOperation(() async {
    final path = await _path(id, EpubLibrary.volumeId);
    final stored = await Isolate.run(
      () => _workerOperation(() => _readOriginalLayout(path, null)),
    );
    if (stored != null || !allowLegacy) return stored;
    return _withOriginal(
      path,
      (original) => Isolate.run(
        () => _workerOperation(() => _readOriginalLayout(path, original)),
      ),
    );
  });

  Future<EpubOriginalDocument> loadOriginalDocument(
    String id,
    EpubOriginalLayout layout,
    int entry,
  ) => _epubOperation(() async {
    final path = await _path(id, EpubLibrary.volumeId);
    return _withOriginal(
      path,
      (original) => Isolate.run(
        () => _workerOperation(() => _renderOriginal(original, layout, entry)),
      ),
    );
  });

  Future<T> _withOriginal<T>(
    String path,
    Future<T> Function(String) read,
  ) async {
    final root = Directory(p.dirname(path));
    return EpubLibrary._serial(root, () async {
      final record = _BookRecord.read(path);
      final link = record.link;
      if (link == null) return read(record.original(path));
      final stage = await root.createTemp('.import-');
      try {
        final original = p.join(stage.path, _originalName);
        final input = link.kind == EpubLinkKind.file
            ? (await EpubLibrary._desktopOriginal(link, root)).path
            : null;
        if (input == null) {
          await library.linkedSources.stage(link, original, _maxOriginalBytes);
        }
        final size = record.size;
        final expected = record.book.id;
        await Isolate.run(
          () => _workerOperation(() {
            final (digest, length) = _copyAndHash(
              File(input ?? original),
              input == null ? null : File(original),
            );
            if ('epub-$digest' != expected || length != size) {
              throw const EpubException(EpubError.sourceChanged);
            }
          }),
        );
        return await read(original);
      } finally {
        await _discardStage(stage);
      }
    });
  }

  @override
  Future<List<int>> loadImageBytes(
    String pathWord,
    String volumeId,
    String url,
  ) => _epubOperation(() async {
    final path = await _path(pathWord, volumeId);
    final name = p.basename(url);
    final derived = p.join(path, _fixedContentDirectory);
    final isDerived = url == p.join(derived, name);
    final asset = p.join(isDerived ? derived : path, name);
    if (!EpubLibrary._isAssetName(name) ||
        asset != url ||
        (isDerived &&
            await FileSystemEntity.type(derived, followLinks: false) !=
                FileSystemEntityType.directory) ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(asset, followLinks: false) !=
            FileSystemEntityType.file) {
      throw _notFound;
    }
    return _readBoundedFile(File(asset), _maxAssetBytes);
  });

  Future<String> _path(String id, String volumeId) async {
    if (volumeId != EpubLibrary.volumeId) {
      throw const EpubException(EpubError.notFound);
    }
    return EpubLibrary._bookPath(await library._root(), id);
  }
}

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

class _BookRecord {
  const _BookRecord(
    this.book,
    this.cover,
    this.size, {
    required this.link,
    required this.seriesKnown,
    required this.publicationDateKnown,
    required this.publisherKnown,
    required this.descriptionKnown,
  });

  final EpubBook book;
  final String? cover;
  final int size;
  final EpubLink? link;
  final bool seriesKnown;
  final bool publicationDateKnown;
  final bool publisherKnown;
  final bool descriptionKnown;

  String original(String bookPath) {
    final original = File(p.join(bookPath, _originalName));
    if (FileSystemEntity.typeSync(original.path, followLinks: false) !=
            FileSystemEntityType.file ||
        original.lengthSync() != size) {
      throw _corrupted;
    }
    return original.path;
  }

  static _BookRecord read(String bookPath, {bool verifyOriginal = true}) {
    if (FileSystemEntity.typeSync(bookPath, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw _notFound;
    }
    final file = File(p.join(bookPath, _recordName));
    final raw = _readJson(file, _maxLinkedRecordBytes);
    if (raw
        case {
          'v': final int version,
          'id': final String id,
          'size': final int size,
          'title': final String title,
          'author': final String author,
        }
        when id == p.basename(bookPath) &&
            size > 0 &&
            size <= _maxOriginalBytes) {
      final link = switch (version) {
        1
            when !raw.containsKey('link') &&
                file.lengthSync() <= _maxRecordBytes =>
          null,
        2 => EpubLink.fromJson(raw['link']) ?? (throw _corrupted),
        _ => throw _corrupted,
      };
      final cover = raw['cover'];
      if (cover != null &&
          (cover is! String || !EpubLibrary._isAssetName(cover))) {
        throw _corrupted;
      }
      final name = raw['fileName'];
      final data = raw['series'];
      final series = _seriesFromJson(data);
      final dateData = raw['publicationDate'];
      final publicationDate = _publicationDateFromJson(dateData);
      final publisherData = raw['publisher'];
      final publisher = _metadataStringFromJson(
        publisherData,
        _maxPublisherLength,
      );
      final descriptionData = raw['description'];
      final description = _metadataStringFromJson(
        descriptionData,
        _maxDescriptionLength,
      );
      final record = _BookRecord(
        EpubBook(
          id: id,
          title: title,
          author: author,
          fileName: name is String ? _epubFileName(name) : '',
          isLinked: link != null,
        )._withMetadata((
          series: series,
          publicationDate: publicationDate,
          publisher: publisher,
          description: description,
        )),
        cover is String ? cover : null,
        size,
        link: link,
        seriesKnown:
            raw.containsKey('series') && (data == null || series != null),
        publicationDateKnown:
            raw.containsKey('publicationDate') &&
            (dateData == null || publicationDate != null),
        publisherKnown:
            raw.containsKey('publisher') &&
            (publisherData == null || publisher != null),
        descriptionKnown:
            raw.containsKey('description') &&
            (descriptionData == null || description != null),
      );
      if (verifyOriginal && link == null) record.original(bookPath);
      return record;
    }
    throw _corrupted;
  }
}

Object? _readJson(File file, int limit) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw _corrupted;
  }
  if (file.lengthSync() > limit) throw _tooLarge;
  return jsonDecode(file.readAsStringSync());
}

void _writeJson(File file, Object data, int limit) {
  final bytes = utf8.encode(jsonEncode(data));
  if (bytes.length > limit) throw _tooLarge;
  file.writeAsBytesSync(bytes, flush: true);
}

Future<Uint8List> _readBoundedFile(File file, int limit) async {
  final reader = await file.open();
  try {
    final length = await reader.length();
    if (length > limit) throw _tooLarge;
    final bytes = await reader.read(length);
    if (bytes.length != length) throw _corrupted;
    return bytes;
  } finally {
    await reader.close();
  }
}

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
