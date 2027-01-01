part of 'epub_library.dart';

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
