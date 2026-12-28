part of '../download_manager.dart';

extension DownloadManagerDeleteMigratePart on DownloadManager {
  Future<void> deleteChapters(String pathWord, Iterable<String> chapterUuids) =>
      _useLibrary(() async {
        for (final chapterUuid in chapterUuids.toSet()) {
          await deleteQueuedChapter(pathWord, chapterUuid);
        }
        if ((_manifest[pathWord]?.isEmpty ?? true) &&
            !_hasQueuedOrActiveTaskForComic(pathWord)) {
          await _removeLocalComic(pathWord);
        }
        await _persistQueueState();
        _notifyListeners();
      });

  Future<void> deleteLocalComics(Iterable<String> pathWords) =>
      _useLibrary(() async {
        for (final pathWord in pathWords.toSet()) {
          final chapterUuids = <String>{
            ...?_manifest[pathWord]?.keys,
            ..._queue
                .where((task) => task.pathWord == pathWord)
                .map((task) => task.chapter.uuid),
            ..._activeRuns.values
                .where((run) => run.task.pathWord == pathWord)
                .map((run) => run.task.chapter.uuid),
            ..._batchFailures
                .where((failure) => failure.task.pathWord == pathWord)
                .map((failure) => failure.task.chapter.uuid),
            ..._batchRunFailures
                .where((failure) => failure.task.pathWord == pathWord)
                .map((failure) => failure.task.chapter.uuid),
          };
          for (final chapterUuid in chapterUuids) {
            await deleteQueuedChapter(pathWord, chapterUuid);
          }
          _manifest.remove(pathWord);
          _pausedTaskKeys.removeWhere(
            (key) => _decodeTaskKey(key).pathWord == pathWord,
          );
          await _removeLocalComic(pathWord);
        }
        await _persistManifest();
        await _persistQueueState();
        _notifyListeners();
      });

  /// 显式迁移不可使用启动时的默认目录回退。提交设置之前，原库始终可读。
  Future<void> setSaveDirectory(
    String? path, {
    void Function(DownloadMigrationProgress progress)? onProgress,
  }) => DownloadRoot.migrate(() async {
    final custom = DownloadManager.normalizeDirectoryPath(path);
    if (!AppPlatform.supportsCustomDownloadDirectory && custom != null) {
      throw UnsupportedError('iOS downloads use the application directory');
    }
    await init();
    if (_processing || isBusy || _libraryUsers != 0) {
      throw DownloadDirectoryBusy();
    }
    final pending = _migration = Completer<void>();
    try {
      final source = _rootDirectory!;
      final requested = custom ?? await DownloadRoot.comic.defaultPath();
      final destination = await DownloadRoot.validate(
        requested,
        await DownloadRoot.novel.protectedPaths(NovelDownloadStore().rootPath),
      );
      final current = await DownloadRoot.canonical(source.path);
      final next = custom == null ? null : destination;
      if (p.equals(current, destination)) {
        // 已有元数据使用当前目录的绝对路径，不能仅因选择了别名就改变前缀。
        final setting = custom == null ? null : source.path;
        if (setting != _customSaveDirectory) {
          await _persistSaveDirectory(setting);
        }
        return;
      }
      if (DownloadRoot.overlaps(current, destination)) {
        throw DownloadRootOverlap();
      }

      final target = Directory(next ?? requested);
      final migration = _ComicMigration(source, target, _migrationCopy);
      try {
        await migration.prepare(_manifest, onProgress);
        await _persistSaveDirectory(next, migration: migration);
      } catch (error, stack) {
        unawaited(AppLogger.instance.recordWarning(error, stackTrace: stack));
        if (!migration.retainTarget) await migration.rollback();
        rethrow;
      }
      _rootDirectory = target;
      await migration.cleanSource();
    } finally {
      _migration = null;
      pending.complete();
      _notifyListeners();
    }
  });

  Future<void> _persistSaveDirectory(
    String? value, {
    _ComicMigration? migration,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = DownloadManager._keySaveDirectory;
    final previous = prefs.getString(key);
    Future<void> write(String? path) async {
      final saved = path == null
          ? await prefs.remove(key)
          : await prefs.setString(key, path);
      if (!saved) throw const DownloadDirectoryWriteFailed();
    }

    try {
      await write(value);
    } catch (error, stack) {
      // 插件可能在返回 false 或抛错之前已经改变内存甚至磁盘上的值。
      try {
        await write(previous);
      } catch (rollbackError, rollbackStack) {
        // 无法确认下次启动使用哪个目录时，两份完整库都保留。
        if (migration != null) migration.retainTarget = true;
        unawaited(
          AppLogger.instance.recordWarning(
            rollbackError,
            stackTrace: rollbackStack,
          ),
        );
      }
      Error.throwWithStackTrace(error, stack);
    }
    _customSaveDirectory = value;
  }
}
