import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/app_update.dart';
import 'package:kira/utils/update_package_cache.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bytes = [1, 2, 3, 4];
  late Directory root;
  late UpdatePackageCache cache;
  late ReleaseAsset asset;
  late InAppInstaller installer;
  var downloads = 0;
  var installs = 0;
  var allowInstall = false;
  Future<void> Function(String, String, void Function(int, int))?
  downloadOverride;
  Future<void> Function(String)? installOverride;
  final sources = <String>[];

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    PackageInfo.setMockInitialValues(
      appName: 'Kira',
      packageName: 'kira',
      version: '1.7.10',
      buildNumber: '729',
      buildSignature: '',
    );
    root = await Directory.systemTemp.createTemp('kira_update_test_');
    cache = UpdatePackageCache(directory: root);
    asset = ReleaseAsset(
      name: 'kira-v1.7.11-windows-x64-setup.exe',
      downloadUrl: 'https://github.com/caolib/kira/setup.exe',
      mirrorUrl: '',
      size: bytes.length,
      sha256: crypto.sha256.convert(bytes).toString(),
      version: '1.7.11',
      platform: AssetPlatform.windows,
      createdAt: DateTime.utc(2026),
    );
    downloads = installs = 0;
    allowInstall = false;
    downloadOverride = null;
    installOverride = null;
    sources.clear();
    installer = InAppInstaller.forTesting(
      cache: cache,
      platform: AssetPlatform.windows,
      download: (url, path, progress) async {
        downloads++;
        sources.add(url);
        if (downloadOverride != null) {
          await downloadOverride!(url, path, progress);
        } else {
          progress(bytes.length, bytes.length);
          await File(path).writeAsBytes(bytes);
        }
      },
      install: (path) async {
        installs++;
        if (installOverride != null) await installOverride!(path);
      },
    );
    installer.confirmWindowsInstall = () async => allowInstall;
  });
  tearDown(() async {
    installer.dispose();
    await root.delete(recursive: true);
    teardownSecureCredentialStoreForTest();
  });

  test(
    'ready package survives leaving About and installs without downloading again',
    () async {
      await installer.downloadAndInstall(asset);
      expect(installer.state.value.status, InstallStatus.ready);
      expect(installer.hasReadyPackage(asset), isTrue);
      expect(installs, 0);
      allowInstall = true;
      await installer.downloadAndInstall(asset);
      expect(downloads, 1);
      expect(installs, 1);
      expect(installer.state.value.status, InstallStatus.done);
    },
  );
  test('recreated cache reuses a validated newer package', () async {
    await installer.downloadAndInstall(asset);
    final rebuilt = UpdatePackageCache(directory: root);
    await rebuilt.cleanupInstalled('1.7.10');
    expect(await rebuilt.findVerified(asset), isNotNull);
    await rebuilt.cleanupInstalled('1.7.11');
    expect(await rebuilt.findVerified(asset), isNull);
  });
  test('checksum mismatch deletes partial and tries the next mirror', () async {
    downloadOverride = (url, path, progress) async {
      await File(path).writeAsBytes(downloads == 1 ? [9, 9, 9, 9] : bytes);
    };
    allowInstall = true;
    await installer.downloadAndInstall(asset, useMirror: true);
    expect(downloads, 2);
    expect(installs, 1);
    expect(installer.mirrorFallbackCount.value, 1);
    expect(sources.first, startsWith('https://gh-proxy.org/'));
    expect(sources.last, startsWith('https://ghproxy.net/'));
    expect(
      await root
          .list(recursive: true)
          .where((e) => e.path.endsWith('.part'))
          .isEmpty,
      isTrue,
    );
  });
  test(
    'direct checksum mismatch reports cause, never installs or falls back',
    () async {
      downloadOverride = (url, path, progress) async =>
          File(path).writeAsBytes([9, 9, 9, 9]);
      await installer.downloadAndInstall(asset);
      expect(downloads, 1);
      expect(installs, 0);
      expect(installer.state.value.errorDetail, contains('SHA-256 mismatch'));
      expect(await cache.findVerified(asset), isNull);
    },
  );
  test(
    'cached tampering is detected and redownloaded before install',
    () async {
      await installer.downloadAndInstall(asset);
      await (await cache.fileFor(asset)).writeAsBytes([8, 8, 8, 8]);
      allowInstall = true;
      await installer.downloadAndInstall(asset);
      expect(downloads, 2);
      expect(installs, 1);
    },
  );
  test(
    'UAC/native failure does not trigger mirror retries and permits cached retry',
    () async {
      allowInstall = true;
      installOverride = (path) async => throw PlatformException(
        code: 'windows_install_failed',
        message: 'Windows 1223',
      );
      await installer.downloadAndInstall(asset, useMirror: true);
      expect(downloads, 1);
      expect(installs, 1);
      expect(installer.state.value.errorDetail, contains('1223'));
      expect(installer.state.value.needsPermission, isFalse);
      installOverride = null;
      await installer.downloadAndInstall(asset, useMirror: true);
      expect(downloads, 1);
      expect(installs, 2);
      expect(installer.state.value.status, InstallStatus.done);
    },
  );
  test(
    'download completion from About installs immediately after validation',
    () async {
      allowInstall = true;
      final statuses = <InstallStatus>[];
      installer.state.addListener(
        () => statuses.add(installer.state.value.status),
      );
      await installer.downloadAndInstall(asset);
      expect(
        statuses,
        containsAllInOrder([
          InstallStatus.preparing,
          InstallStatus.downloading,
          InstallStatus.verifying,
          InstallStatus.ready,
          InstallStatus.installing,
          InstallStatus.done,
        ]),
      );
    },
  );
  test('duplicate update taps share the active operation', () async {
    final started = Completer<void>();
    final finish = Completer<void>();
    downloadOverride = (url, path, progress) async {
      started.complete();
      await finish.future;
      await File(path).writeAsBytes(bytes);
    };
    final first = installer.downloadAndInstall(asset);
    await started.future;
    await installer.downloadAndInstall(asset);
    finish.complete();
    await first;
    expect(downloads, 1);
  });
  test('cache rejects path traversal and reserved Windows names', () async {
    for (final name in [
      '../evil.exe',
      'C:\\evil.exe',
      'CON.exe',
      'x.exe:payload',
      'trailing.',
    ]) {
      expect(UpdatePackageCache.isSafeFileName(name), isFalse);
    }
    expect(UpdatePackageCache.isSafeFileName('kira-1.7.11-setup.exe'), isTrue);
  });
  test('size mismatch never publishes a final package', () async {
    downloadOverride = (url, path, progress) async =>
        File(path).writeAsBytes([1]);
    await installer.downloadAndInstall(asset);
    expect(installs, 0);
    expect(installer.state.value.errorDetail, contains('size mismatch'));
    expect(await cache.findVerified(asset), isNull);
  });
  test(
    'cleanup preserves unrelated files outside its own package entries',
    () async {
      final unrelated = File('${root.path}/other.txt');
      await unrelated.writeAsString('keep');
      await cache.cleanupInstalled('9.9.9');
      expect(await unrelated.readAsString(), 'keep');
    },
  );
}
