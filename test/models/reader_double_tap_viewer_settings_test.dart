import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

const _key = 'reader_double_tap_viewer_enabled';

class _ReaderSettingsRuntime extends TestBackupRuntime {
  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    await super.reload(categories);
    if (!categories.contains(BackupCategory.settings)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await ReaderSettings().initFromPrefs(prefs);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountPreferencesPlatform platform;
  late ReaderSettings settings;

  Future<void> coldBoot() async {
    SharedPreferences.resetStatic();
    ReaderSettings.resetForTest();
    settings = ReaderSettings();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  }

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    setupSecureCredentialStoreForTest();
    await coldBoot();
  });

  tearDown(() {
    platform.dispose();
    ReaderSettings.resetForTest();
    teardownSecureCredentialStoreForTest();
  });

  test('双击查看大图默认开启，初始化不写盘', () {
    expect(settings.doubleTapViewerEnabled, isTrue);
    expect(platform.operations, isEmpty);
    expect(platform.values, isEmpty);
  });

  test('关闭后以 bool 保存，重建实例与多次冷启动均保留', () async {
    await settings.setDoubleTapViewerEnabled(false);
    final previous = settings;
    expect(platform.values['flutter.$_key'], isFalse);
    for (var boot = 0; boot < 3; boot++) {
      await coldBoot();
      expect(settings, isNot(same(previous)));
      expect(settings.doubleTapViewerEnabled, isFalse);
    }
    await settings.setDoubleTapViewerEnabled(true);
    await coldBoot();
    expect(settings.doubleTapViewerEnabled, isTrue);
  });

  test('相同值不重复通知，修改仅通知一次', () async {
    var notifications = 0;
    void listener() => notifications++;
    settings.addListener(listener);
    addTearDown(() => settings.removeListener(listener));
    await settings.setDoubleTapViewerEnabled(false);
    await settings.setDoubleTapViewerEnabled(false);
    expect(notifications, 1);
  });

  for (final throwOnFailure in [false, true]) {
    test('写入失败保留旧值并可重试，平台抛异常：$throwOnFailure', () async {
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));
      platform
        ..failKey = _key
        ..failValue = false
        ..throwOnFailure = throwOnFailure;
      await expectLater(
        settings.setDoubleTapViewerEnabled(false),
        throwOnFailure ? throwsA(isA<PlatformException>()) : throwsStateError,
      );
      expect(settings.doubleTapViewerEnabled, isTrue);
      expect(platform.values['flutter.$_key'], isNull);
      expect(notifications, 0);
      expect((await SharedPreferences.getInstance()).getBool(_key), isNull);
      await settings.setDoubleTapViewerEnabled(false);
      expect(notifications, 1);
      await coldBoot();
      expect(settings.doubleTapViewerEnabled, isFalse);
    });
  }

  test('设置备份导出、解析、恢复和重载保留开关与未设置默认值', () async {
    const selection = {BackupCategory.settings};
    final backup = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: _ReaderSettingsRuntime(),
      logger: TestBackupLogger(),
    );
    final codec = BackupCodec();
    expect(BackupSchema.categoryOf(_key), BackupCategory.settings);
    expect(BackupSchema.typeOf(_key), 'bool');
    for (final enabled in <bool?>[null, false, true]) {
      if (enabled != null) {
        await settings.setDoubleTapViewerEnabled(enabled);
      }
      final snapshot = (await backup.capture()).select(selection);
      expect(snapshot.preferences[_key]?.type, enabled == null ? null : 'bool');
      final encoded = await codec.encode(await codec.prepare(snapshot));
      final decoded = await codec.decode(encoded.bytes);
      await settings.setDoubleTapViewerEnabled(!(enabled ?? true));
      await backup.restore(decoded, selection);
      expect(settings.doubleTapViewerEnabled, enabled ?? true);
      await coldBoot();
      expect(settings.doubleTapViewerEnabled, enabled ?? true);
      expect(platform.values['flutter.$_key'], enabled);
    }
  });
}
