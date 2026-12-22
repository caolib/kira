import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';

class _UserManagerBackupRuntime extends TestBackupRuntime {
  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    await super.reload(categories);
    if (categories.contains(BackupCategory.settings)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await UserManager().init();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UserManager hotWebHost', () {
    late UserManager user;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      user = UserManager();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('hot_web_custom_hosts');
      await prefs.setString('hot_web_host', defaultHotWebHost);
      await user.init();
    });

    test('default hot web host is manga2026.online', () {
      expect(hotWebHostOptions, ['manga2026.online']);
      expect(user.hotWebHostChoices, ['manga2026.online']);
      expect(user.hotWebHost, 'manga2026.online');
    });

    test(
      'supports add, duplicate rejection, select, edit, remove, and reload',
      () async {
        expect(await user.addCustomHotWebHost(''), isFalse);
        expect(await user.addCustomHotWebHost(defaultHotWebHost), isFalse);
        expect(await user.addCustomHotWebHost(' hot.alt.test '), isTrue);
        expect(await user.addCustomHotWebHost('hot.alt.test'), isFalse);
        expect(user.customHotWebHosts, ['hot.alt.test']);

        await user.setHotWebHost('hot.alt.test');
        expect(user.hotWebHost, 'hot.alt.test');

        await user.init();
        expect(user.hotWebHost, 'hot.alt.test');
        expect(user.customHotWebHosts, ['hot.alt.test']);

        expect(
          await user.updateCustomHotWebHost('hot.alt.test', 'hot.v2.test'),
          isTrue,
        );
        expect(user.hotWebHost, 'hot.v2.test');
        expect(user.customHotWebHosts, ['hot.v2.test']);

        await user.removeCustomHotWebHost('hot.v2.test');
        expect(user.hotWebHost, defaultHotWebHost);
        expect(user.customHotWebHosts, isEmpty);
      },
    );
  });

  group('hot web host backup roundtrip', () {
    final codec = BackupCodec();
    late AccountPreferencesPlatform platform;
    late MemoryBackupJournal journal;
    late _UserManagerBackupRuntime runtime;
    late SettingsBackupService service;

    setUp(() async {
      platform = AccountPreferencesPlatform()..install();
      SecureCredentialStore.resetInstance();
      await UserManager().init();
      journal = MemoryBackupJournal();
      runtime = _UserManagerBackupRuntime();
      service = SettingsBackupService(
        journal: journal,
        runtime: runtime,
        logger: TestBackupLogger(),
      );
    });

    tearDown(() {
      platform.dispose();
      SecureCredentialStore.resetInstance();
    });

    test(
      'schema registers hot_web_host and hot_web_custom_hosts in settings',
      () {
        expect(
          BackupSchema.categoryOf('hot_web_host'),
          BackupCategory.settings,
        );
        expect(BackupSchema.typeOf('hot_web_host'), 'string');
        expect(
          BackupSchema.categoryOf('hot_web_custom_hosts'),
          BackupCategory.settings,
        );
        expect(BackupSchema.typeOf('hot_web_custom_hosts'), 'string_list');
      },
    );

    test(
      'exports, encodes, restores, and reloads non-default hot web host',
      () async {
        final user = UserManager();
        await user.addCustomHotWebHost('hot.backup.test');
        await user.setHotWebHost('hot.backup.test');

        final document = (await service.capture()).select({
          BackupCategory.settings,
        });
        final encoded = await codec.encode(await codec.prepare(document));
        final decoded = await codec.decode(encoded.bytes);

        // 切回默认值并清空自定义列表，验证恢复后能还原。
        await user.removeCustomHotWebHost('hot.backup.test');
        expect(user.hotWebHost, defaultHotWebHost);
        expect(user.customHotWebHosts, isEmpty);

        await service.restore(decoded, {BackupCategory.settings});
        expect(user.hotWebHost, 'hot.backup.test');
        expect(user.customHotWebHosts, ['hot.backup.test']);
      },
    );
  });
}
