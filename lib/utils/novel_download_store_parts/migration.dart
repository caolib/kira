part of '../novel_download_store.dart';

// 迁移只消费清单提供的有序路径，不遍历目录发现文件，也不重建清单。
extension _NovelDownloadMigration on NovelDownloadStore {
  Future<void> _migrateTo(
    String target,
    Future<void> Function(String path)? commit,
    void Function(NovelDownloadMigrationProgress progress)? onProgress,
  ) async {
    await init();
    _checkWritable();
    final destination = await DownloadRoot.canonical(target);
    final source = _root!;
    final current = await DownloadRoot.canonical(source.path);
    if (p.equals(current, destination)) return;
    if (DownloadRoot.overlaps(current, destination)) {
      throw DownloadRootOverlap();
    }
    _migrating = true;
    final created = <File>[];
    final createdDirectories = <Directory>[];
    var committed = false;
    try {
      await waitForWrites();
      final targetDirectory = Directory(destination);
      if (await targetDirectory.exists()) {
        if (!await targetDirectory.list(followLinks: false).isEmpty) {
          throw DownloadTargetNotEmpty();
        }
      } else {
        await targetDirectory.create(recursive: true);
        createdDirectories.add(targetDirectory);
      }
      await NovelDownloadStore.probeDirectory(destination);
      final manifest = await _file(NovelDownloadStore.manifestName);
      final files = _indexedFiles(await manifest.exists());
      var completed = 0;
      for (final relative in files) {
        final from = await _file(relative);
        // Missing files stay marked repairable rather than blocking relocation.
        if (await from.exists()) {
          final to = await _file(relative, root: targetDirectory);
          var parent = to.parent;
          final missing = <Directory>[];
          while (!await parent.exists()) {
            missing.add(parent);
            parent = parent.parent;
          }
          for (final dir in missing.reversed) {
            await dir.create();
            createdDirectories.add(dir);
          }
          if (await to.exists()) throw StateError('迁移目标出现已有文件');
          created.add(to);
          if (copyFile case final copy?) {
            await copy(from, to);
          } else {
            await from.copy(to.path);
          }
          if (_digest(await from.readAsBytes()) !=
              _digest(await to.readAsBytes())) {
            throw const FileSystemException('小说迁移文件校验失败');
          }
        }
        onProgress?.call(
          NovelDownloadMigrationProgress(++completed, files.length),
        );
      }
      await commit?.call(destination);
      _root = targetDirectory;
      committed = true;
      // Delete only indexed files. Unknown directories and files stay untouched.
      for (final relative in files) {
        await _deleteOwned(relative, root: source);
      }
    } finally {
      if (!committed) {
        for (final file in created.reversed) {
          try {
            if (await file.exists()) await file.delete();
          } catch (error, stack) {
            NovelDownloadStore._log(error, stack);
          }
        }
        for (final dir in createdDirectories.reversed) {
          try {
            if (await dir.exists() &&
                await dir.list(followLinks: false).isEmpty) {
              await dir.delete();
            }
          } catch (error, stack) {
            NovelDownloadStore._log(error, stack);
          }
        }
      }
      _migrating = false;
    }
  }
}
