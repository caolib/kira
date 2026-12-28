part of '../download_manager.dart';

/// 只复制清单及元数据引用的文件。目录和文件均按相对路径登记，失败时清理
/// 本次新建的内容，提交后才用同一份清单清理旧库，不递归删除用户目录。
class _ComicMigration {
  _ComicMigration(this.source, this.target, this.copyFile);

  final Directory source;
  final Directory target;
  final Future<void> Function(File source, File target)? copyFile;
  final _files = <String>{};
  final _directories = <String>[];
  bool _createdRoot = false;
  bool _hadManifest = false;
  bool retainTarget = false;

  Future<void> prepare(
    Map<String, Map<String, DownloadedChapterSummary>> books,
    void Function(DownloadMigrationProgress)? onProgress,
  ) async {
    if (await target.exists()) {
      if (!await target.list(followLinks: false).isEmpty) {
        throw DownloadTargetNotEmpty();
      }
    } else {
      await target.create(recursive: true);
      _createdRoot = true;
    }
    // 启动也使用此探测，避免提交到下次启动会被判为不可写的目录。
    await DownloadRoot.probe(target);
    final manifest = await _readManifest(books);
    var count = 0;
    for (final book in books.entries) {
      final directory = _segment(book.key);
      await _createDirectory(directory);
      await _copyComicInfo(directory);
      for (final chapter in book.value.entries) {
        final path = p.join(directory, _segment(chapter.key));
        await _createDirectory(path);
        await _copyChapter(path, chapter.value);
      }
      onProgress?.call(
        DownloadMigrationProgress(
          current: ++count,
          total: books.length,
          pathWord: book.key,
        ),
      );
    }
    await _writeJson(DownloadManager._manifestFileName, manifest);
  }

  static String _segment(String id) {
    final name = DownloadManager._safePathSegment(id);
    if (id.isEmpty ||
        name == '.' ||
        name == '..' ||
        (Platform.isWindows && name.endsWith('.'))) {
      throw FormatException('下载目录名称无效：$id');
    }
    return name;
  }

  Future<void> _createDirectory(String relative) async {
    final from = p.join(source.path, relative);
    if (await FileSystemEntity.type(from, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw FileSystemException('下载目录缺失或为链接', from);
    }
    final to = p.join(target.path, relative);
    if (await FileSystemEntity.type(to, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw DownloadTargetNotEmpty();
    }
    await Directory(to).create();
    _directories.add(relative);
  }

  Future<File?> _sourceFile(String relative) async {
    final file = File(p.join(source.path, relative));
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('下载文件不是普通文件', file.path);
    }
    return file;
  }

  Future<File> _reserve(String relative) async {
    final file = File(p.join(target.path, relative));
    await file.create(exclusive: true);
    _files.add(relative);
    return file;
  }

  Future<Map<String, dynamic>> _readJson(File file) async {
    final data = jsonMap({
      'value': jsonDecode(await file.readAsString()),
    }, 'value');
    if (data == null) throw FormatException('下载元数据无效：${file.path}');
    return data;
  }

  Future<void> _writeJson(String relative, Map<String, dynamic> data) async {
    final file = await _reserve(relative);
    final text = jsonEncode(data);
    await file.writeAsString(text, flush: true);
    if (await file.readAsString() != text) {
      throw FileSystemException('下载元数据校验失败', file.path);
    }
  }

  /// 启动时允许跳过损坏记录，但迁移不能把不完整的内存快照当作原清单。
  Future<Map<String, dynamic>> _readManifest(
    Map<String, Map<String, DownloadedChapterSummary>> books,
  ) async {
    final file = await _sourceFile(DownloadManager._manifestFileName);
    if (file == null && books.isEmpty) {
      return {'version': DownloadManager._manifestVersion, 'comics': {}};
    }
    if (file == null) throw const FormatException('漫画下载清单缺失');
    _hadManifest = true;
    final data = await _readJson(file);
    final comics = jsonMap(data, 'comics');
    if (comics == null ||
        comics.length != books.length ||
        (data.containsKey('version') &&
            jsonInt(data, 'version') != DownloadManager._manifestVersion)) {
      throw const FormatException('漫画下载清单不完整或版本不支持');
    }
    for (final book in books.entries) {
      final chapters = jsonMap(comics, book.key);
      if (chapters == null || chapters.length != book.value.length) {
        throw FormatException('漫画章节清单不完整：${book.key}');
      }
      for (final entry in book.value.entries) {
        final record = jsonMap(chapters, entry.key);
        if (record == null ||
            jsonString(record, 'chapter_uuid') != entry.value.chapterUuid ||
            jsonInt(record, 'page_count') != entry.value.pageCount ||
            !listEquals(
              jsonList(record, 'failed_indices'),
              entry.value.failedIndices,
            )) {
          throw FormatException('漫画章节清单已变化：${book.key}/${entry.key}');
        }
      }
    }
    return data;
  }

  Future<void> _copyComicInfo(String directory) async {
    final relative = p.join(directory, DownloadManager._comicMetaFileName);
    final file = await _sourceFile(relative);
    if (file == null) return; // 旧下载可能没有封面或作品信息。
    final data = await _readJson(file);
    final comic = jsonMap(data, 'comic');
    Future<void> copyCover(Map<String, dynamic> map, String key) async {
      final path = jsonString(map, key);
      if (path.isEmpty) return;
      map[key] = await _copyImage(directory, path, optional: true);
    }

    await copyCover(data, 'cover_path');
    if (comic != null) {
      await copyCover(comic, 'cover');
      data['comic'] = comic;
    }
    await _writeJson(relative, data);
  }

  Future<void> _copyChapter(
    String directory,
    DownloadedChapterSummary summary,
  ) async {
    final relative = p.join(directory, DownloadManager._chapterMetaFileName);
    final file = await _sourceFile(relative);
    if (file == null) throw FileSystemException('章节元数据缺失', relative);
    final data = await _readJson(file);
    final pages = jsonList(data, 'contents');
    if (pages.isEmpty ||
        (summary.pageCount > 0 && pages.length != summary.pageCount)) {
      throw FormatException('章节页数与下载清单不符：$relative');
    }
    final failed = summary.failedIndices.toSet();
    final paths = <String>[];
    for (var i = 0; i < pages.length; i++) {
      final path = pages[i]?.toString() ?? '';
      paths.add(failed.contains(i) ? '' : await _copyImage(directory, path));
    }
    data['contents'] = paths;
    await _writeJson(relative, data);
  }

  Future<String> _copyImage(
    String directory,
    String path, {
    bool optional = false,
  }) async {
    final parent = p.join(source.path, directory);
    final resolved = DownloadedFilePath.resolve(
      path,
      rootPath: source.path,
      directoryPath: parent,
      relocateIOSContainer: false,
    );
    // 下载器只在所属作品/章节目录直接写入图片。远程封面 URL 不参与搬迁。
    if (resolved == null || !p.equals(p.dirname(resolved), parent)) {
      if (optional) return path;
      throw FileSystemException('章节图片路径无效', path);
    }
    final relative = p.join(directory, p.basename(resolved));
    if (!_files.contains(relative)) {
      final from = await _sourceFile(relative);
      if (from == null) {
        if (optional) return path;
        throw FileSystemException('章节图片缺失', resolved);
      }
      final to = await _reserve(relative);
      if (copyFile case final copy?) {
        await copy(from, to);
      } else {
        await from.copy(to.path);
      }
      if (await sha256.bind(from.openRead()).first !=
          await sha256.bind(to.openRead()).first) {
        throw FileSystemException('下载图片校验失败', to.path);
      }
    }
    if (!p.isAbsolute(path)) return path;
    // Windows 旧记录可能混用大小写或分隔符，已确认归属后按实际复制位置写回。
    return DownloadManager.rewritePathPrefix(path, source.path, target.path) ??
        p.join(target.path, relative);
  }

  Future<void> rollback() => _clean(target);
  Future<void> cleanSource() => _clean(source);

  Future<void> _clean(Directory root) async {
    for (final relative in _files) {
      if (root == source &&
          !_hadManifest &&
          relative == DownloadManager._manifestFileName) {
        continue;
      }
      try {
        await File(p.join(root.path, relative)).delete();
      } catch (error, stack) {
        unawaited(AppLogger.instance.recordWarning(error, stackTrace: stack));
      }
    }
    for (final directory in [
      for (final name in _directories.reversed)
        Directory(p.join(root.path, name)),
      if (root == target && _createdRoot) target,
    ]) {
      try {
        if (await directory.list(followLinks: false).isEmpty) {
          await directory.delete();
        }
      } catch (error, stack) {
        unawaited(AppLogger.instance.recordWarning(error, stackTrace: stack));
      }
    }
  }
}
