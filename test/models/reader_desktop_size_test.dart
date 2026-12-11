import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

const _widthKey = 'reader_desktop_scroll_image_width';
const _scaleKey = 'reader_desktop_page_image_scale';
const _horizontalScaleKey = 'reader_horizontal_image_scale';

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

  test('独立记忆列宽和倍率；默认不写盘，设置和重置跨冷启动生效', () async {
    expect(settings.desktopScrollImageWidth, isNull);
    expect(settings.desktopPageImageScale, 100);
    expect(platform.operations, isEmpty);

    final previous = settings;
    await settings.setDesktopScrollImageWidth(875);
    await settings.setDesktopPageImageScale(53);
    await coldBoot();
    expect(settings, isNot(same(previous)));
    expect(settings.desktopScrollImageWidth, 900);
    expect(settings.desktopPageImageScale, 55);

    await settings.setDesktopScrollImageWidth(null);
    await coldBoot();
    expect(settings.desktopScrollImageWidth, isNull);
    expect(settings.desktopPageImageScale, 55);
    await settings.setDesktopPageImageScale(100);
    await coldBoot();
    expect(settings.desktopPageImageScale, 100);
    expect(platform.values, isEmpty);
  });

  test('加载异常值只修正内存，显式保存才修复原始记录', () async {
    platform.values.addAll({
      'flutter.$_widthKey': -50,
      'flutter.$_scaleKey': '150',
    });
    await coldBoot();
    expect(settings.desktopScrollImageWidth, 400);
    expect(settings.desktopPageImageScale, 100);
    expect(platform.operations, isEmpty);
    await settings.setDesktopScrollImageWidth(400);
    await settings.setDesktopPageImageScale(100);
    expect(platform.values, {'flutter.$_widthKey': 400});
  });

  test('翻页倍率限制在 50%–100%，读取旧版大倍率不改写存档', () async {
    platform.values['flutter.$_scaleKey'] = 150;
    await coldBoot();
    expect(settings.desktopPageImageScale, 100);
    expect(platform.values['flutter.$_scaleKey'], 150);
    expect(platform.operations, isEmpty);

    await settings.setDesktopPageImageScale(150);
    expect(platform.values, isEmpty);
    await settings.setDesktopPageImageScale(45);
    expect(platform.values['flutter.$_scaleKey'], 50);
    await coldBoot();
    expect(settings.desktopPageImageScale, 50);
  });

  test('横向缩放保留旧键和默认值，50% 跨冷启动且失败不覆盖', () async {
    expect(settings.horizontalImageScale, 1.0);
    platform.values['flutter.$_horizontalScaleKey'] = 0.7;
    await coldBoot();
    expect(settings.horizontalImageScale, 0.7);
    expect(platform.operations, isEmpty);

    await settings.setHorizontalImageScale(0.45);
    expect(platform.values['flutter.$_horizontalScaleKey'], 0.5);
    expect(platform.operations.single.method, 'setDouble');
    await coldBoot();
    expect(settings.horizontalImageScale, 0.5);

    platform.failKey = _horizontalScaleKey;
    platform.failValue = 0.65;
    var notifications = 0;
    settings.addListener(() => notifications++);
    await expectLater(settings.setHorizontalImageScale(0.65), throwsStateError);
    expect(notifications, 0);
    expect(settings.horizontalImageScale, 0.5);
    await coldBoot();
    expect(settings.horizontalImageScale, 0.5);
  });

  test('写入与重置失败不通知，回滚内存和磁盘，同时保留错误', () async {
    await settings.setDesktopScrollImageWidth(900);
    await settings.setDesktopPageImageScale(80);
    var notifications = 0;
    settings.addListener(() => notifications++);
    platform.failKey = _widthKey;
    platform.failValue = 950;
    platform.beforeWrite = (key, value) async {
      if (key == 'flutter.$_widthKey' && value == 950) {
        platform.values[key] = 950;
      }
    };
    await expectLater(
      settings.setDesktopScrollImageWidth(950),
      throwsStateError,
    );
    platform.failRemoveKey = _scaleKey;
    platform.throwOnFailure = true;
    await expectLater(
      settings.setDesktopPageImageScale(100),
      throwsA(
        isA<PlatformException>().having((e) => e.code, 'code', 'injected'),
      ),
    );
    expect(notifications, 0);
    expect(settings.desktopScrollImageWidth, 900);
    expect(settings.desktopPageImageScale, 80);
    await coldBoot();
    expect(settings.desktopScrollImageWidth, 900);
    expect(settings.desktopPageImageScale, 80);
  });

  test('设置备份往返保留三种图片尺寸及已清除的桌面默认值', () async {
    const selection = {BackupCategory.settings};
    final backup = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: _ReaderSettingsRuntime(),
      logger: TestBackupLogger(),
    );
    final codec = BackupCodec();
    for (final useDefaults in [false, true]) {
      final horizontalScale = useDefaults ? 1.0 : 0.5;
      await settings.setHorizontalImageScale(horizontalScale);
      await settings.setDesktopScrollImageWidth(950);
      await settings.setDesktopPageImageScale(50);
      if (useDefaults) {
        await settings.setDesktopScrollImageWidth(null);
        await settings.setDesktopPageImageScale(100);
      }
      final snapshot = (await backup.capture()).select(selection);
      for (final key in [_widthKey, _scaleKey]) {
        expect(BackupSchema.categoryOf(key), BackupCategory.settings);
        expect(BackupSchema.typeOf(key), 'int');
        expect(snapshot.preferences[key]?.type, useDefaults ? null : 'int');
      }
      expect(
        BackupSchema.categoryOf(_horizontalScaleKey),
        BackupCategory.settings,
      );
      expect(BackupSchema.typeOf(_horizontalScaleKey), 'double');
      expect(snapshot.preferences[_horizontalScaleKey]?.type, 'double');
      final encoded = await codec.encode(await codec.prepare(snapshot));
      final decoded = await codec.decode(encoded.bytes);
      await settings.setHorizontalImageScale(0.85);
      await settings.setDesktopScrollImageWidth(1050);
      await settings.setDesktopPageImageScale(85);
      await backup.restore(decoded, selection);
      await coldBoot();
      expect(settings.horizontalImageScale, horizontalScale);
      expect(settings.desktopScrollImageWidth, useDefaults ? null : 950);
      expect(settings.desktopPageImageScale, useDefaults ? 100 : 50);
    }
  });
}
