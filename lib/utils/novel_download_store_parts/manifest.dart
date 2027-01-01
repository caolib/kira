part of '../novel_download_store.dart';

// 清单持有相对路径规则；启动探测不读取正文，完整校验仍在实际读卷时进行。
extension _NovelDownloadManifest on NovelDownloadStore {
  Future<void> _initializeManifest(String? path) async {
    final root = path == null ? await _directory() : Directory(path);
    await root.create(recursive: true);
    _root = Directory(await root.resolveSymbolicLinks());
    try {
      final file = await _file(NovelDownloadStore.manifestName);
      if (!await file.exists()) return;
      final json = await _readJson(file);
      _books.addAll(_parseBooks(json));
      for (final book in _books.values) {
        if (book.cover case final cover?) {
          try {
            if (cover.path != _coverPath(book.book.pathWord, cover.digest)) {
              throw const FormatException('小说封面路径归属无效');
            }
            await _readAsset(
              cover,
              expectedPrefix: '${_bookPath(book.book.pathWord)}/',
            );
          } catch (error, stack) {
            NovelDownloadStore._log(error, stack);
            book.cover = null;
          }
        }
        for (final volume in book.downloaded.values) {
          await _probeVolume(book, volume);
        }
      }
    } catch (error, stack) {
      manifestError = '小说下载清单损坏，请保留目录并修复';
      NovelDownloadStore._log(error, stack);
      // Never overwrite an unreadable index, nor scan/delete unknown directories.
      _books.clear();
    }
  }

  /// Startup probe: confirms each indexed file still exists at its recorded
  /// length, without reading a single byte of content.
  ///
  /// Validation used to read, hash and text-parse every volume at launch, so
  /// startup time scaled with the size of the offline library — one user with
  /// many downloaded novels stared at a blank screen for tens of seconds. The
  /// digest and snapshot parse now happen lazily in [readVolumeSnapshot] and
  /// [readImageBytes], which repair the record when bytes no longer match;
  /// startup only proves the files are still on disk.
  Future<void> _probeVolume(_LocalBook book, _LocalVolume record) async {
    try {
      final pathWord = book.book.pathWord;
      final json = await _readJson(
        await _file(_volumeManifest(pathWord, record.volume.id)),
      );
      if (jsonInt(json, 'version') != NovelDownloadStore.version ||
          jsonString(json, 'path_word') != pathWord ||
          jsonString(json, 'volume_id') != record.volume.id) {
        throw const FormatException('小说卷清单身份无效');
      }
      final base = _volumePath(pathWord, record.volume.id);
      final snapshot = _Asset.fromJson(jsonMap(json, 'snapshot') ?? {});
      if (snapshot.path != _snapshotPath(base, snapshot.digest)) {
        throw const FormatException('小说正文快照路径无效');
      }
      if (!await _assetIntact(snapshot)) {
        throw const FormatException('小说正文快照文件缺失或长度不符');
      }
      record.snapshot = snapshot;

      // The book manifest carries the full volume, so the expected illustration
      // set is known without opening the text snapshot.
      final manifestImages = jsonMap(json, 'images') ?? const {};
      final validImages = <String, _Asset>{};
      for (final entry in manifestImages.entries) {
        try {
          final image = _Asset.fromJson(jsonMap({'v': entry.value}, 'v') ?? {});
          if (image.path != _imagePath(base, entry.key)) {
            throw const FormatException('小说插图路径无效');
          }
          if (!await _assetIntact(image)) {
            throw const FormatException('小说插图文件缺失或长度不符');
          }
          validImages[entry.key] = image;
        } catch (error, stack) {
          NovelDownloadStore._log(error, stack);
        }
      }
      var expected = 0;
      for (final entry in record.volume.contents) {
        if (entry.isImage && entry.content?.isNotEmpty == true) expected++;
      }
      record.images
        ..clear()
        ..addAll(validImages);
      record.total = expected + 1;
      record.updateProgress(capAtTotal: true);
      record.error = null;
    } catch (error, stack) {
      _repair(record, error, stack);
    }
  }

  /// Existence and recorded length only; contents and digest are checked when
  /// the asset is actually read.
  Future<bool> _assetIntact(_Asset asset) async {
    try {
      final stat = await (await _file(asset.path)).stat();
      return stat.type == FileSystemEntityType.file &&
          stat.size == asset.length;
    } catch (_) {
      return false;
    }
  }

  Future<void> _saveVolume(String pathWord, _LocalVolume record) async {
    await _atomicWrite(
      await _file(_volumeManifest(pathWord, record.volume.id)),
      _jsonBytes({
        'version': NovelDownloadStore.version,
        'path_word': pathWord,
        'volume_id': record.volume.id,
        'snapshot': record.snapshot?.toJson(),
        'images': record.images.map(
          (key, value) => MapEntry(key, value.toJson()),
        ),
      }),
    );
  }

  Future<void> _saveManifest() => _serialize('manifest', () async {
    await _atomicWrite(
      await _file(NovelDownloadStore.manifestName),
      _jsonBytes({
        'version': NovelDownloadStore.version,
        'books': _books.values.map((book) => book.toJson()).toList(),
      }),
    );
  });

  static Future<Map<String, dynamic>> _readJson(File file) async {
    final raw = jsonDecode(await file.readAsString());
    final json = jsonMap({'v': raw}, 'v');
    if (json == null) throw const FormatException('小说下载 JSON 无效');
    return json;
  }

  Set<String> _indexedFiles(bool hasManifest) => {
    if (hasManifest) NovelDownloadStore.manifestName,
    for (final book in _books.values) ...[
      if (book.cover case final asset?) asset.path,
      for (final record in book.downloaded.values)
        ..._volumeFiles(book.book.pathWord, record),
    ],
  };

  Iterable<String> _volumeFiles(String pathWord, _LocalVolume record) sync* {
    final base = _volumePath(pathWord, record.volume.id);
    if (record.snapshot case final asset?) {
      if (asset.path == _snapshotPath(base, asset.digest)) yield asset.path;
    }
    for (final entry in record.images.entries) {
      if (entry.value.path == _imagePath(base, entry.key)) {
        yield entry.value.path;
      }
    }
    yield _volumeManifest(pathWord, record.volume.id);
  }
}

Map<String, _LocalBook> _parseBooks(Map<String, dynamic> json) {
  if (jsonInt(json, 'version') != NovelDownloadStore.version ||
      json['books'] is! List) {
    throw const FormatException('小说下载清单版本或结构无效');
  }
  final parsed = <String, _LocalBook>{};
  for (final raw in jsonList(json, 'books')) {
    final value = jsonMap({'v': raw}, 'v');
    if (value == null) throw const FormatException('小说下载书籍记录无效');
    final book = _LocalBook.fromJson(value);
    if (parsed.containsKey(book.book.pathWord)) {
      throw const FormatException('小说下载清单存在重复书籍');
    }
    parsed[book.book.pathWord] = book;
  }
  return parsed;
}

List<int> _jsonBytes(Map<String, dynamic> json) =>
    utf8.encode(jsonEncode(json));
String _digest(List<int> bytes) => sha256.convert(bytes).toString();
String _hash(String value) => _digest(utf8.encode(value));
String _bookPath(String pathWord) => 'novels/${_hash(pathWord)}';
String _volumePath(String pathWord, String volumeId) =>
    '${_bookPath(pathWord)}/volumes/${_hash(volumeId)}';
String _volumeManifest(String pathWord, String volumeId) =>
    '${_volumePath(pathWord, volumeId)}/${NovelDownloadStore.manifestName}';
String _coverPath(String pathWord, String digest) =>
    '${_bookPath(pathWord)}/cover_$digest.bin';
String _snapshotPath(String base, String digest) =>
    '$base/snapshot_$digest.json';
String _imagePath(String base, String url) => '$base/images/${_hash(url)}.bin';

class _Asset {
  final String path;
  final int length;
  final String digest;
  const _Asset(this.path, this.length, this.digest);
  Map<String, dynamic> toJson() => {
    'path': path,
    'length': length,
    'sha256': digest,
  };
  factory _Asset.fromJson(Map<String, dynamic> json) {
    final digest = jsonString(json, 'sha256');
    final length = jsonInt(json, 'length');
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) || length <= 0) {
      throw const FormatException('小说资源校验信息无效');
    }
    return _Asset(jsonString(json, 'path'), length, digest);
  }
}

class _LocalVolume {
  NovelVolume volume;
  _Asset? snapshot;
  final images = <String, _Asset>{};
  NovelDownloadStatus status = NovelDownloadStatus.needsRepair;
  int completed = 0;
  int total = 1;
  String? error;
  _LocalVolume(this.volume);

  void updateProgress({bool capAtTotal = false}) {
    // 启动探测只查文件长度，清单中可能含有快照已不再引用的图片。
    final count = 1 + images.length;
    completed = capAtTotal && count > total ? total : count;
    status = completed == total
        ? NovelDownloadStatus.completed
        : NovelDownloadStatus.partial;
  }
}

class _LocalBook {
  NovelBook book;
  List<NovelVolume> volumes;
  _Asset? cover;
  final downloaded = <String, _LocalVolume>{};
  _LocalBook(this.book, this.volumes);

  Map<String, dynamic> toJson() => {
    'book': book.toJson(),
    'volumes': volumes.map((v) => v.toJson()).toList(),
    'downloaded': downloaded.values.map((v) => v.volume.toJson()).toList(),
    'cover': cover?.toJson(),
  };

  factory _LocalBook.fromJson(Map<String, dynamic> json) {
    final book = NovelBook.fromJson(jsonMap(json, 'book') ?? {});
    if (book.pathWord.isEmpty ||
        json['volumes'] is! List ||
        json['downloaded'] is! List) {
      throw const FormatException('小说本地书籍元数据无效');
    }
    final local = _LocalBook(book, [
      for (final raw in jsonList(json, 'volumes'))
        NovelVolume.fromJson(jsonMap({'v': raw}, 'v') ?? {}),
    ]);
    for (final raw in jsonList(json, 'downloaded')) {
      final volume = NovelVolume.fromJson(jsonMap({'v': raw}, 'v') ?? {});
      if (volume.id.isEmpty || local.downloaded.containsKey(volume.id)) {
        throw const FormatException('小说本地卷记录无效');
      }
      local.downloaded[volume.id] = _LocalVolume(volume);
    }
    if (jsonMap(json, 'cover') case final cover?) {
      local.cover = _Asset.fromJson(cover);
    }
    return local;
  }
}
