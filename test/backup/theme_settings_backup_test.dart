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
