import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import 'backup_test_support.dart';

const _boolKeys = {
  'bookshelf_manual_refresh',
  'local_bookshelf_show_update_only',
  'local_bookshelf_show_unread',
  'local_novel_bookshelf_show_update_only',
  'local_novel_bookshelf_show_unread',
};
const _intKeys = {'bookshelf_refresh_pages', 'bookshelf_cache_ttl_minutes'};

class _UserManagerRuntime extends TestBackupRuntime {
  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    await super.reload(categories);
    if (categories.contains(BackupCategory.settings)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await UserManager().init(persistMigrations: false);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  final codec = BackupCodec();
  late AccountPreferencesPlatform platform;
  late MemoryBackupJournal journal;
  late _UserManagerRuntime runtime;
  late SettingsBackupService service;

  SettingsBackupService createService() => SettingsBackupService(
    journal: journal,
    runtime: runtime,
    logger: TestBackupLogger(),
  );

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    SecureCredentialStore.resetInstance();
    await user.init(persistMigrations: false);
    journal = MemoryBackupJournal();
    runtime = _UserManagerRuntime();
    service = createService();
  });

  tearDown(() {
    platform.dispose();
    SecureCredentialStore.resetInstance();
  });

  Future<void> recreate() async {
    SharedPreferences.resetStatic();
    SecureCredentialStore.resetInstance();
    await user.init(persistMigrations: false);
    service = createService();
  }

  Future<BackupDocument> exportThroughCodec() async {
    final document = (await service.capture()).select({
      BackupCategory.settings,
    });
    final encoded = await codec.encode(await codec.prepare(document));
    return codec.decode(encoded.bytes);
  }

  test('bookshelf refresh settings and filter flags are portable settings', () {
    for (final key in _boolKeys) {
      expect(
        BackupSchema.categoryOf(key),
        BackupCategory.settings,
        reason: key,
      );
      expect(BackupSchema.typeOf(key), 'bool', reason: key);
    }
    for (final key in _intKeys) {
      expect(
        BackupSchema.categoryOf(key),
        BackupCategory.settings,
        reason: key,
      );
      expect(BackupSchema.typeOf(key), 'int', reason: key);
    }
  });

  test('real setters export, restore and reload bookshelf settings', () async {
    await user.setBookshelfManualRefresh(true);
    await user.setBookshelfRefreshPages(3);
    await user.setBookshelfCacheTtlMinutes(90);
    final prefs = await SharedPreferences.getInstance();
    for (final key in _boolKeys.where(
      (key) => key != 'bookshelf_manual_refresh',
    )) {
      await prefs.setBool(key, true);
    }

    await recreate();
    expect(user.bookshelfManualRefresh, isTrue);
    expect(user.bookshelfRefreshPages, 3);
    expect(user.bookshelfCacheTtlMinutes, 90);

    final document = await exportThroughCodec();
    for (final key in _boolKeys) {
      expect(document.preferences[key]?.type, 'bool', reason: key);
      expect(document.preferences[key]?.value, isTrue, reason: key);
    }
    expect(document.preferences['bookshelf_refresh_pages']?.value, 3);
    expect(document.preferences['bookshelf_cache_ttl_minutes']?.value, 90);

    // 改回默认值并重建 prefs 后端，证明恢复确实写入持久化。
    await user.setBookshelfManualRefresh(false);
    await user.setBookshelfRefreshPages(1);
    await user.setBookshelfCacheTtlMinutes(30);
    final prefsBefore = await SharedPreferences.getInstance();
    for (final key in _boolKeys.where(
      (key) => key != 'bookshelf_manual_refresh',
    )) {
      await prefsBefore.setBool(key, false);
    }
    await recreate();
    expect(user.bookshelfManualRefresh, isFalse);
    expect(user.bookshelfRefreshPages, 1);
    expect(user.bookshelfCacheTtlMinutes, 30);

    await service.restore(document, {BackupCategory.settings});
    expect(user.bookshelfManualRefresh, isTrue);
    expect(user.bookshelfRefreshPages, 3);
    expect(user.bookshelfCacheTtlMinutes, 90);
    final restoredPrefs = await SharedPreferences.getInstance();
    for (final key in _boolKeys) {
      expect(restoredPrefs.getBool(key), isTrue, reason: key);
    }

    for (var boot = 0; boot < 2; boot++) {
      await recreate();
      expect(user.bookshelfManualRefresh, isTrue);
      expect(user.bookshelfRefreshPages, 3);
      expect(user.bookshelfCacheTtlMinutes, 90);
      final prefs = await SharedPreferences.getInstance();
      for (final key in _boolKeys) {
        expect(prefs.getBool(key), isTrue, reason: key);
      }
    }
  });
}
