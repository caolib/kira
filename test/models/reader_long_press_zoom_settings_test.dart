import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

const _durationKey = ReaderSettings.longPressZoomHoldDurationKey;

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

  test('长按触发时长默认保持 250 毫秒，初始化不写盘', () {
    expect(settings.longPressZoomHoldDurationMs, 250);
    expect(platform.operations, isEmpty);
    expect(platform.values, isEmpty);
  });

  test('自定义触发时长以 int 保存，重建实例与多次冷启动均保留', () async {
    await settings.setLongPressZoomHoldDurationMs(750);
    final previous = settings;
    expect(platform.values['flutter.$_durationKey'], 750);
    for (var boot = 0; boot < 3; boot++) {
      await coldBoot();
      expect(settings, isNot(same(previous)));
      expect(settings.longPressZoomHoldDurationMs, 750);
    }
    await settings.setLongPressZoomHoldDurationMs(250);
    await coldBoot();
    expect(settings.longPressZoomHoldDurationMs, 250);
  });

  test('触发时长限定 100–1500 毫秒', () async {
    await settings.setLongPressZoomHoldDurationMs(0);
    expect(settings.longPressZoomHoldDurationMs, 100);
    expect(platform.values['flutter.$_durationKey'], 100);
    await settings.setLongPressZoomHoldDurationMs(2000);
    expect(settings.longPressZoomHoldDurationMs, 1500);
    await coldBoot();
    expect(settings.longPressZoomHoldDurationMs, 1500);
  });

  test('加载越界或错误类型只回退内存，不覆盖原记录', () async {
    for (final entry in <Object, int>{
      50: 100,
      2000: 1500,
      'bad': 250,
    }.entries) {
      platform.values['flutter.$_durationKey'] = entry.key;
      await coldBoot();
      expect(settings.longPressZoomHoldDurationMs, entry.value);
      expect(platform.values['flutter.$_durationKey'], entry.key);
      expect(platform.operations, isEmpty);
    }
    await settings.setLongPressZoomHoldDurationMs(250);
    expect(platform.values['flutter.$_durationKey'], 250);
  });

  test('相同值不重复通知，修改仅通知一次', () async {
    var notifications = 0;
    void listener() => notifications++;
    settings.addListener(listener);
    addTearDown(() => settings.removeListener(listener));
    await settings.setLongPressZoomHoldDurationMs(750);
    await settings.setLongPressZoomHoldDurationMs(750);
    expect(notifications, 1);
  });

  for (final throwOnFailure in [false, true]) {
    test('写入失败保留旧时长并可重试，平台抛异常：$throwOnFailure', () async {
      await settings.setLongPressZoomHoldDurationMs(500);
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));
      platform
        ..failKey = _durationKey
        ..failValue = 750
        ..throwOnFailure = throwOnFailure;
      await expectLater(
        settings.setLongPressZoomHoldDurationMs(750),
        throwOnFailure ? throwsA(isA<PlatformException>()) : throwsStateError,
      );
      expect(settings.longPressZoomHoldDurationMs, 500);
      expect(platform.values['flutter.$_durationKey'], 500);
      expect(notifications, 0);
      expect((await SharedPreferences.getInstance()).getInt(_durationKey), 500);
      await settings.setLongPressZoomHoldDurationMs(750);
      expect(notifications, 1);
      await coldBoot();
      expect(settings.longPressZoomHoldDurationMs, 750);
    });
  }

  test('设置备份导出、解析、恢复和重载保留时长与未设置默认值', () async {
    const selection = {BackupCategory.settings};
    final backup = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: _ReaderSettingsRuntime(),
      logger: TestBackupLogger(),
    );
    final codec = BackupCodec();
    expect(BackupSchema.categoryOf(_durationKey), BackupCategory.settings);
    expect(BackupSchema.typeOf(_durationKey), 'int');
    for (final duration in <int?>[null, 750, 250]) {
      if (duration != null) {
        await settings.setLongPressZoomHoldDurationMs(duration);
      }
      final snapshot = (await backup.capture()).select(selection);
      expect(
        snapshot.preferences[_durationKey]?.type,
        duration == null ? null : 'int',
      );
      final encoded = await codec.encode(await codec.prepare(snapshot));
      final decoded = await codec.decode(encoded.bytes);
      await settings.setLongPressZoomHoldDurationMs(1500);
      await backup.restore(decoded, selection);
      expect(settings.longPressZoomHoldDurationMs, duration ?? 250);
      await coldBoot();
      expect(settings.longPressZoomHoldDurationMs, duration ?? 250);
      expect(platform.values['flutter.$_durationKey'], duration);
    }
  });
}
