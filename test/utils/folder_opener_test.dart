import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/folder_opener.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    FolderOpener.debugDesktopRunner = null;
    FolderOpener.debugAndroidOpener = null;
    FolderOpener.debugClipboardWriter = null;
    FolderOpener.debugDirectoryEnsurer = null;
  });

  group('FolderOpener.isAndroidExternalDirectory', () {
    test('accepts primary and secondary external storage paths', () {
      expect(
        FolderOpener.isAndroidExternalDirectory(
          '/storage/emulated/0/Download/kira',
        ),
        isTrue,
      );
      expect(FolderOpener.isAndroidExternalDirectory('/sdcard/Kira'), isTrue);
      expect(
        FolderOpener.isAndroidExternalDirectory('/storage/1A2B-3C4D/Comics'),
        isTrue,
      );
    });

    test('rejects app-private and invalid paths', () {
      expect(FolderOpener.isAndroidExternalDirectory(null), isFalse);
      expect(FolderOpener.isAndroidExternalDirectory(''), isFalse);
      expect(FolderOpener.isAndroidExternalDirectory('   '), isFalse);
      expect(FolderOpener.isAndroidExternalDirectory('relative/path'), isFalse);
      expect(
        FolderOpener.isAndroidExternalDirectory(
          '/data/user/0/io.github.caolib.kira/app_flutter/comic_downloads',
        ),
        isFalse,
      );
      expect(
        FolderOpener.isAndroidExternalDirectory(
          '/data/data/io.github.caolib.kira/files',
        ),
        isFalse,
      );
      expect(
        FolderOpener.isAndroidExternalDirectory(
          '/data/user_de/0/io.github.caolib.kira/files',
        ),
        isFalse,
      );
    });
  });

  group('FolderOpener.canOpenDownloadFolder', () {
    test('always returns true on desktop platforms', () {
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(FolderOpener.canOpenDownloadFolder(), isTrue);
      }
    });

    test('always returns false on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
        FolderOpener.canOpenDownloadFolder(
          customPath: '/storage/emulated/0/Kira',
          effectivePath: '/storage/emulated/0/Kira',
        ),
        isFalse,
      );
    });

    test('returns true on Android only for active external custom paths', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(FolderOpener.canOpenDownloadFolder(), isFalse);
      expect(
        FolderOpener.canOpenDownloadFolder(
          customPath: '/storage/emulated/0/Kira/comics',
        ),
        isTrue,
      );
      expect(
        FolderOpener.canOpenDownloadFolder(
          customPath: '/storage/emulated/0/Kira/comics',
          effectivePath: '/storage/emulated/0/Kira/comics',
        ),
        isTrue,
      );
      // 自定义目录失效并回退到应用私有目录时不应展示按钮。
      expect(
        FolderOpener.canOpenDownloadFolder(
          customPath: '/storage/emulated/0/Kira/comics',
          effectivePath:
              '/data/user/0/io.github.caolib.kira/app_flutter/comic_downloads',
        ),
        isFalse,
      );
    });
  });

  group('FolderOpener.open', () {
    test('invokes expected desktop executable for each desktop OS', () async {
      final calls = <(String, String)>[];
      FolderOpener.debugDirectoryEnsurer = (_) async {};
      FolderOpener.debugDesktopRunner = (exe, args) async {
        calls.add((exe, args.join('|')));
      };

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final win = await FolderOpener.open(r'C:\Kira\comics');
      expect(win.status, OpenFolderStatus.opened);

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final mac = await FolderOpener.open('/Users/demo/Kira');
      expect(mac.status, OpenFolderStatus.opened);

      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final linux = await FolderOpener.open('/home/demo/Kira');
      expect(linux.status, OpenFolderStatus.opened);

      expect(calls, [
        ('explorer', r'C:\Kira\comics'),
        ('open', '/Users/demo/Kira'),
        ('xdg-open', '/home/demo/Kira'),
      ]);
    });

    test('absorbs desktop errors without throwing', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      FolderOpener.debugDirectoryEnsurer = (_) async {};
      FolderOpener.debugDesktopRunner = (_, _) async {
        throw const ProcessException('explorer', [], 'boom');
      };

      final result = await FolderOpener.open(r'C:\Kira\comics');
      expect(result.status, OpenFolderStatus.failed);
      expect(result.errorMessage, contains('boom'));
    });

    test('opens Android folder when native opener succeeds', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      String? openedPath;
      FolderOpener.debugDirectoryEnsurer = (_) async {};
      FolderOpener.debugAndroidOpener = (path) async {
        openedPath = path;
        return true;
      };

      final result = await FolderOpener.open('/storage/emulated/0/Kira');
      expect(result.status, OpenFolderStatus.opened);
      expect(openedPath, '/storage/emulated/0/Kira');
    });

    test('falls back to clipboard when Android opener returns false', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      String? copied;
      FolderOpener.debugDirectoryEnsurer = (_) async {};
      FolderOpener.debugAndroidOpener = (_) async => false;
      FolderOpener.debugClipboardWriter = (text) async => copied = text;

      final result = await FolderOpener.open('/storage/emulated/0/Kira');
      expect(result.status, OpenFolderStatus.copiedPathFallback);
      expect(copied, '/storage/emulated/0/Kira');
    });

    test(
      'absorbs Android channel and filesystem exceptions and falls back',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        String? copied;
        FolderOpener.debugDirectoryEnsurer = (_) async {
          throw const FileSystemException('permission revoked');
        };
        FolderOpener.debugAndroidOpener = (_) async {
          throw PlatformException(code: 'no_activity', message: 'not found');
        };
        FolderOpener.debugClipboardWriter = (text) async => copied = text;

        final result = await FolderOpener.open('/storage/emulated/0/Kira');
        expect(result.status, OpenFolderStatus.copiedPathFallback);
        expect(copied, '/storage/emulated/0/Kira');
      },
    );

    test(
      'returns failed without crashing even if both opener and clipboard fail',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        FolderOpener.debugDirectoryEnsurer = (_) async {};
        FolderOpener.debugAndroidOpener = (_) async {
          throw StateError('unexpected native failure');
        };
        FolderOpener.debugClipboardWriter = (_) async {
          throw PlatformException(code: 'clipboard_error');
        };

        final result = await FolderOpener.open('/storage/emulated/0/Kira');
        expect(result.status, OpenFolderStatus.failed);
        expect(result.errorMessage, contains('unexpected native failure'));
      },
    );
  });
}
