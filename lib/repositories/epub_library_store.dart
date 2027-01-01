part of 'epub_library.dart';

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
