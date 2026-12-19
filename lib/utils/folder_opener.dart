import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_logger.dart';
import 'app_platform.dart';

/// 打开本地目录操作的结果状态。
enum OpenFolderStatus {
  /// 已成功拉起系统文件管理器。
  opened,

  /// 无法直接打开系统文件管理器，已将目录路径复制到剪贴板作为降级。
  copiedPathFallback,

  /// 打开失败（且未能降级复制路径）。
  failed,
}

/// 打开本地目录操作的结构化结果；所有异常均在内部吸收，不会向外抛出导致崩溃。
class OpenFolderResult {
  final OpenFolderStatus status;
  final String path;
  final String? errorMessage;

  const OpenFolderResult._({
    required this.status,
    required this.path,
    this.errorMessage,
  });

  const OpenFolderResult.opened(String path)
    : this._(status: OpenFolderStatus.opened, path: path);

  const OpenFolderResult.copiedPathFallback(String path, {String? errorMessage})
    : this._(
        status: OpenFolderStatus.copiedPathFallback,
        path: path,
        errorMessage: errorMessage,
      );

  const OpenFolderResult.failed(String path, {String? errorMessage})
    : this._(
        status: OpenFolderStatus.failed,
        path: path,
        errorMessage: errorMessage,
      );
}

/// 跨平台安全打开本地目录的统一入口。
///
/// - 桌面端（Windows / macOS / Linux）：调用系统文件管理器命令。
/// - Android：通过原生 `MethodChannel` 唤起系统文件管理器；失败或无兼容应用时
///   静默降级为复制目录路径到剪贴板，任何异常都不会导致应用崩溃。
abstract final class FolderOpener {
  static const MethodChannel _channel = MethodChannel(
    'io.github.caolib.kira/folder_opener',
  );

  static const _source = 'folder_opener';

  /// 仅测试用：覆写桌面端命令执行。
  @visibleForTesting
  static Future<void> Function(String executable, List<String> arguments)?
  debugDesktopRunner;

  /// 仅测试用：覆写 Android 原生目录打开实现。
  @visibleForTesting
  static Future<bool> Function(String path)? debugAndroidOpener;

  /// 仅测试用：覆写剪贴板写入。
  @visibleForTesting
  static Future<void> Function(String text)? debugClipboardWriter;

  /// 仅测试用：覆写目录存在性确保逻辑。
  @visibleForTesting
  static Future<void> Function(String path)? debugDirectoryEnsurer;

  /// 判断路径是否为 Android 应用外部存储目录（排除 `/data/data`、`/data/user`
  /// 等应用内部私有目录）。
  static bool isAndroidExternalDirectory(String? path) {
    final trimmed = path?.trim();
    if (trimmed == null || trimmed.isEmpty) return false;
    final normalized = trimmed.replaceAll('\\', '/');
    if (!normalized.startsWith('/')) return false;
    if (normalized == '/data/data' ||
        normalized.startsWith('/data/data/') ||
        normalized == '/data/user' ||
        normalized.startsWith('/data/user/') ||
        normalized == '/data/user_de' ||
        normalized.startsWith('/data/user_de/')) {
      return false;
    }
    return true;
  }

  /// 当前平台与目录配置下是否应展示「打开下载位置」按钮。
  ///
  /// 桌面端始终展示；Android 仅在配置了自定义目录且当前实际生效路径位于应用外部
  /// 目录时展示（避免自定义目录失效回退到应用私有目录时误显示）。
  static bool canOpenDownloadFolder({
    String? customPath,
    String? effectivePath,
  }) {
    if (AppPlatform.isDesktop) return true;
    if (!AppPlatform.isAndroid) return false;
    final custom = customPath?.trim();
    if (custom == null || custom.isEmpty) return false;
    final effective = effectivePath?.trim();
    final target = (effective != null && effective.isNotEmpty)
        ? effective
        : custom;
    return isAndroidExternalDirectory(target);
  }

  /// 尝试打开 [path] 对应的文件夹。
  ///
  /// 该方法保证捕获所有异常（含平台通道异常、文件系统异常与非受检错误），
  /// 永不向外抛出导致应用崩溃。
  static Future<OpenFolderResult> open(
    String path, {
    bool createIfMissing = true,
  }) async {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty) {
      return const OpenFolderResult.failed('', errorMessage: 'Empty path');
    }

    try {
      if (AppPlatform.isDesktop) {
        return await _openDesktop(
          normalizedPath,
          createIfMissing: createIfMissing,
        );
      }
      if (AppPlatform.isAndroid) {
        return await _openAndroid(
          normalizedPath,
          createIfMissing: createIfMissing,
        );
      }
      return await _fallbackCopyPath(
        normalizedPath,
        errorMessage: 'Unsupported platform',
      );
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(e, stackTrace: st, source: _source),
      );
      return _fallbackCopyPath(normalizedPath, errorMessage: e.toString());
    }
  }

  static Future<OpenFolderResult> _openDesktop(
    String path, {
    required bool createIfMissing,
  }) async {
    try {
      if (createIfMissing) {
        await _ensureDirectory(path);
      }
      final executable = switch (defaultTargetPlatform) {
        TargetPlatform.windows => 'explorer',
        TargetPlatform.macOS => 'open',
        TargetPlatform.linux => 'xdg-open',
        _ => null,
      };
      if (executable == null) {
        return OpenFolderResult.failed(
          path,
          errorMessage: 'Unsupported desktop platform',
        );
      }
      final runner = debugDesktopRunner;
      if (runner != null) {
        await runner(executable, [path]);
      } else {
        await Process.run(executable, [path]);
      }
      return OpenFolderResult.opened(path);
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(e, stackTrace: st, source: _source),
      );
      return OpenFolderResult.failed(path, errorMessage: e.toString());
    }
  }

  static Future<OpenFolderResult> _openAndroid(
    String path, {
    required bool createIfMissing,
  }) async {
    if (createIfMissing) {
      try {
        await _ensureDirectory(path);
      } catch (e, st) {
        // 即使目录权限临时异常也继续尝试唤起或降级，不中断也不崩溃。
        unawaited(
          AppLogger.instance.recordWarning(e, stackTrace: st, source: _source),
        );
      }
    }

    try {
      final opener = debugAndroidOpener;
      final bool opened;
      if (opener != null) {
        opened = await opener(path);
      } else {
        final result = await _channel.invokeMethod<bool>('openFolder', {
          'path': path,
        });
        opened = result == true;
      }
      if (opened) {
        return OpenFolderResult.opened(path);
      }
      return _fallbackCopyPath(path);
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(e, stackTrace: st, source: _source),
      );
      return _fallbackCopyPath(path, errorMessage: e.toString());
    }
  }

  static Future<void> _ensureDirectory(String path) async {
    final ensurer = debugDirectoryEnsurer;
    if (ensurer != null) {
      await ensurer(path);
      return;
    }
    final folder = Directory(path);
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
  }

  static Future<OpenFolderResult> _fallbackCopyPath(
    String path, {
    String? errorMessage,
  }) async {
    try {
      final writer = debugClipboardWriter;
      if (writer != null) {
        await writer(path);
      } else {
        await Clipboard.setData(ClipboardData(text: path));
      }
      return OpenFolderResult.copiedPathFallback(
        path,
        errorMessage: errorMessage,
      );
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(e, stackTrace: st, source: _source),
      );
      return OpenFolderResult.failed(
        path,
        errorMessage: errorMessage ?? e.toString(),
      );
    }
  }
}
