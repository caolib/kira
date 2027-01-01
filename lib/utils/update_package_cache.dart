import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' as crypto;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_logger.dart';
import 'release_asset.dart' show ReleaseAsset;

/// Only this dedicated temporary subtree is managed by the updater.
class UpdatePackageCache {
  UpdatePackageCache({Directory? directory}) : _directory = directory;
  static final instance = UpdatePackageCache();
  final Directory? _directory;
  Future<void>? _initialization;

  static bool isSafeFileName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !RegExp(r'[<>:"/\\|?*\x00-\x1f]').hasMatch(name) &&
      !name.endsWith('.') &&
      !name.endsWith(' ') &&
      !RegExp(
        r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)',
        caseSensitive: false,
      ).hasMatch(name);

  Future<Directory> _root() async {
    final root =
        _directory ??
        Directory(
          p.join((await getTemporaryDirectory()).path, 'kira_updates_v1'),
        );
    if (await FileSystemEntity.type(root.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException('Update cache root is a symbolic link');
    }
    return root;
  }

  String _key(ReleaseAsset asset) => crypto.sha256
      .convert(
        utf8.encode(
          jsonEncode([
            asset.name,
            asset.downloadUrl,
            asset.size,
            asset.sha256,
            asset.version,
          ]),
        ),
      )
      .toString();

  Future<File> fileFor(ReleaseAsset asset) async {
    if (!isSafeFileName(asset.name)) {
      throw const FormatException('Unsafe update package filename');
    }
    final root = await _root();
    final dir = Directory(p.join(root.path, _key(asset)));
    if (await FileSystemEntity.type(dir.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException(
        'Update cache directory is a symbolic link',
      );
    }
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, asset.name));
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException('Update package is a symbolic link');
    }
    return file;
  }

  /// Check size and hash for new downloads AND reused files immediately before install.
  Future<void> verify(File file, ReleaseAsset asset) async {
    final size = await file.length();
    if (size <= 0 || (asset.size > 0 && size != asset.size)) {
      throw FormatException(
        'Update package size mismatch: expected ${asset.size}, received $size',
      );
    }
    final expected = asset.sha256;
    if (expected != null) {
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(expected)) {
        throw const FormatException('Invalid update package SHA-256');
      }
      final path = file.path;
      final actual = await Isolate.run(
        () async =>
            (await crypto.sha256.bind(File(path).openRead()).first).toString(),
      );
      if (actual != expected.toLowerCase()) {
        throw FormatException(
          'Update package SHA-256 mismatch: expected $expected, received $actual',
        );
      }
    }
  }

  Future<File?> findVerified(ReleaseAsset asset) async {
    final file = await fileFor(asset);
    if (!await file.exists()) return null;
    try {
      await verify(file, asset);
      return file;
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'app_update.cache',
      );
      await file.delete();
      return null;
    }
  }

  /// Failed/partial downloads never occupy the final installable filename.
  Future<File> download(
    ReleaseAsset asset,
    String url,
    Future<void> Function(String url, String path) downloader,
  ) async {
    final file = await fileFor(asset);
    final partial = File('${file.path}.part');
    try {
      if (await partial.exists()) await partial.delete();
      await downloader(url, partial.path);
      await verify(partial, asset);
      if (await file.exists()) await file.delete();
      await partial.rename(file.path);
      await File(p.join(file.parent.path, 'metadata.json')).writeAsString(
        jsonEncode({
          'version':
              asset.version ??
              RegExp(r'\d+\.\d+\.\d+').firstMatch(asset.name)?.group(0),
        }),
        flush: true,
      );
      return file;
    } catch (error, stack) {
      try {
        if (await partial.exists()) await partial.delete();
        if (await file.exists()) await file.delete();
      } catch (cleanupError, cleanupStack) {
        await AppLogger.instance.recordWarning(
          cleanupError,
          stackTrace: cleanupStack,
          source: 'app_update.download_cleanup',
        );
      }
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Shared by startup and downloads: cleanup finishes before a new download begins.
  Future<void> initialize() => _initialization ??= _initializeSafely();

  Future<void> _initializeSafely() async {
    try {
      await cleanupInstalled((await PackageInfo.fromPlatform()).version);
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'app_update.cleanup',
      );
    }
  }

  Future<void> cleanupInstalled(String currentVersion) async {
    final root = await _root();
    if (!await root.exists()) return;
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! Directory ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(p.basename(entry.path))) {
        continue;
      }
      try {
        final metadata = File(p.join(entry.path, 'metadata.json'));
        String? version;
        if (await metadata.exists()) {
          final data = jsonDecode(await metadata.readAsString());
          if (data is Map && data['version'] is String) {
            version = data['version'];
          }
        }
        final old = version != null && _compare(version, currentVersion) <= 0;
        final stale =
            DateTime.now().difference((await entry.stat()).modified).inDays >=
            7;
        if (old || stale) await entry.delete(recursive: true);
      } catch (error, stack) {
        await AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'app_update.cleanup_entry',
        );
      }
    }
  }

  static int _compare(String a, String b) {
    final av = a.split('.').map(int.tryParse).toList();
    final bv = b.split('.').map(int.tryParse).toList();
    if (av.length != 3 ||
        bv.length != 3 ||
        av.contains(null) ||
        bv.contains(null)) {
      return 1;
    }
    for (var i = 0; i < 3; i++) {
      final diff = av[i]!.compareTo(bv[i]!);
      if (diff != 0) return diff;
    }
    return 0;
  }
}
