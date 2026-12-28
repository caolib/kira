import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 两种下载库共用目录边界；不要求另一个管理器已经初始化。
enum DownloadRoot {
  comic('comic_downloads', 'download_save_directory'),
  novel(novelFolder, novelKey);

  static const novelFolder = 'novel_downloads';
  static const novelKey = 'download_novel_save_directory';

  const DownloadRoot(this.folder, this.preferenceKey);
  final String folder;
  final String preferenceKey;

  Future<String> defaultPath() async =>
      p.join((await getApplicationDocumentsDirectory()).path, folder);

  Future<List<String>> protectedPaths(String? active) async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(preferenceKey)?.trim();
    return [
      await defaultPath(),
      ?active,
      if (custom != null && custom.isNotEmpty) custom,
    ];
  }

  // 同时选择两个尚不存在的相同/嵌套目标时，校验和提交也必须互斥。
  static bool _migrating = false;
  static Future<void> migrate(Future<void> Function() action) async {
    if (_migrating) throw DownloadDirectoryBusy();
    _migrating = true;
    try {
      await action();
    } finally {
      _migrating = false;
    }
  }

  /// 目标可以尚未创建，先解析最近的已有祖先，避免目录别名绕过检查。
  static Future<String> canonical(String value) async {
    var directory = Directory(p.normalize(p.absolute(value)));
    final missing = <String>[];
    while (!await directory.exists()) {
      final parent = directory.parent;
      if (parent.path == directory.path) break;
      missing.add(p.basename(directory.path));
      directory = parent;
    }
    final base = await directory.resolveSymbolicLinks();
    return p.normalize(p.joinAll([base, ...missing.reversed]));
  }

  static bool overlaps(String first, String second) {
    final a = Platform.isWindows ? first.toLowerCase() : first;
    final b = Platform.isWindows ? second.toLowerCase() : second;
    return p.equals(a, b) || p.isWithin(a, b) || p.isWithin(b, a);
  }

  static Future<String> validate(
    String path,
    Iterable<String> protected,
  ) async {
    final target = await canonical(path);
    for (final root in protected.toSet()) {
      if (overlaps(target, await canonical(root))) {
        throw DownloadRootOverlap(crossLibrary: true);
      }
    }
    return target;
  }

  /// 只删除本次创建的探针，不碰目录中的同名文件。
  static Future<void> probe(Directory directory) async {
    final temp = await directory.createTemp('.kira_probe_');
    final file = File(p.join(temp.path, 'write'));
    try {
      await file.writeAsString('probe', flush: true);
    } finally {
      if (await file.exists()) await file.delete();
      await temp.delete();
    }
  }
}

class DownloadRootOverlap extends ArgumentError {
  DownloadRootOverlap({this.crossLibrary = false})
    : super(crossLibrary ? '小说与漫画下载目录不能相同或互相包含' : '新旧下载目录不能互相包含');
  final bool crossLibrary;
}

class DownloadDirectoryBusy extends StateError {
  DownloadDirectoryBusy() : super('下载目录正在使用中');
}

class DownloadDirectoryWriteFailed implements Exception {
  const DownloadDirectoryWriteFailed();
}

class DownloadTargetNotEmpty extends StateError {
  DownloadTargetNotEmpty() : super('目标目录必须为空，不能覆盖已有数据');
}
