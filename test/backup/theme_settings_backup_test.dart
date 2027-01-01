import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/theme_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import 'backup_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  final codec = BackupCodec();
  late AccountPreferencesPlatform platform;
  late SettingsBackupService service;

  Future<void> reload() async {
    SharedPreferences.resetStatic();
    SecureCredentialStore.resetInstance();
    await user.init(persistMigrations: false);
  }

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    await reload();
    service = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: TestBackupRuntime(),
      logger: TestBackupLogger(),
    );
  });

  tearDown(() {
    platform.dispose();
    user.theme.resetPrefsCache();
    SecureCredentialStore.resetInstance();
  });

  Future<BackupDocument> exportSettings() async {
    final settings = (await service.capture()).select({
      BackupCategory.settings,
    });
    final encoded = await codec.encode(await codec.prepare(settings));
    return codec.decode(encoded.bytes);
  }

  test(
    'interface style survives export, restore and recreated prefs',
    () async {
      expect(
        BackupSchema.categoryOf('interface_style'),
        BackupCategory.settings,
      );
      expect(BackupSchema.typeOf('interface_style'), 'string');
      await user.theme.setUseDynamicColor(true);
      await user.theme.setInterfaceStyle(InterfaceStyle.ink);
      await reload();
      expect(user.theme.interfaceStyle, InterfaceStyle.ink);
      final document = await exportSettings();
      expect(document.preferences['interface_style']?.type, 'string');
      expect(document.preferences['interface_style']?.value, 'ink');
      expect(document.preferences['use_dynamic_color']?.value, isTrue);

      await user.theme.setInterfaceStyle(InterfaceStyle.standard);
      await reload();
      expect(user.theme.interfaceStyle, InterfaceStyle.standard);
      expect(platform.values['flutter.interface_style'], 'default');
      await service.restore(document, {BackupCategory.settings});
      await reload();
      expect(user.theme.interfaceStyle, InterfaceStyle.ink);
      expect(user.theme.useDynamicColor, isTrue);
      expect(platform.values['flutter.interface_style'], 'ink');
    },
  );

  test('默认图标与漫绘手动覆盖独立备份，切回默认后恢复原选择', () async {
    await user.setLogoIndex(ThemeSettings.inkLogoIndex);
    await user.theme.setInterfaceStyle(InterfaceStyle.ink);
    final automatic = await exportSettings();
    expect(automatic.preferences['logo_index']?.value, 2);
    expect(automatic.preferences.containsKey('ink_logo_index'), isFalse);
    await user.setLogoIndex(0);
    final manual = await exportSettings();
    expect(manual.preferences['ink_logo_index']?.type, 'int');
    expect(manual.preferences['ink_logo_index']?.value, 0);
    await user.theme.setInterfaceStyle(InterfaceStyle.standard);
    await user.setLogoIndex(1);
    await service.restore(manual, {BackupCategory.settings});
    await reload();
    expect(user.theme.interfaceStyle, InterfaceStyle.ink);
    expect(user.logoIndex, 0);
    await user.theme.setInterfaceStyle(InterfaceStyle.standard);
    expect(user.logoIndex, 2);
    await service.restore(automatic, {BackupCategory.settings});
    await reload();
    expect(user.logoIndex, 2);
    expect(platform.values.containsKey('flutter.ink_logo_index'), isFalse);
  });

  test('图标或风格写入失败不影响已选图标，重载后可重试', () async {
    platform
      ..failKey = 'logo_index'
      ..failValue = 2;
    await expectLater(user.setLogoIndex(2), throwsStateError);
    expect(user.logoIndex, 1);
    expect(
      (await SharedPreferences.getInstance()).containsKey('logo_index'),
      isFalse,
    );
    await reload();
    expect(user.logoIndex, 1);
    await user.theme.setInterfaceStyle(InterfaceStyle.ink);
    await user.setLogoIndex(0);
    await user.theme.setInterfaceStyle(InterfaceStyle.standard);
    platform
      ..failKey = 'interface_style'
      ..failValue = 'ink';
    await expectLater(
      user.theme.setInterfaceStyle(InterfaceStyle.ink),
      throwsStateError,
    );
    await reload();
    expect(user.theme.interfaceStyle, InterfaceStyle.standard);
    expect(user.logoIndex, 1);
    expect(platform.values['flutter.ink_logo_index'], 0);
    await user.theme.setInterfaceStyle(InterfaceStyle.ink);
    expect(user.logoIndex, 2);
    expect(platform.values.containsKey('flutter.ink_logo_index'), isFalse);
  });

  test(
    'an older settings backup without the key restores the default style',
    () async {
      await user.theme.setAmoledDark(true);
      final legacy = await exportSettings();
      expect(legacy.preferences.containsKey('interface_style'), isFalse);
      await user.theme.setInterfaceStyle(InterfaceStyle.ink);
      await user.theme.setAmoledDark(false);
      await service.restore(legacy, {BackupCategory.settings});
      await reload();
      expect(user.theme.interfaceStyle, InterfaceStyle.standard);
      expect(user.theme.amoledDark, isTrue);
      expect(platform.values.containsKey('flutter.interface_style'), isFalse);
    },
  );
}
