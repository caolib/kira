import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import 'backup_test_support.dart';

const _keys = {
  'reader_novel_detail_list_layout',
  'reader_novel_auto_locate_last_read_chapter',
};

class _ReaderSettingsRuntime extends TestBackupRuntime {
  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    await super.reload(categories);
    if (categories.contains(BackupCategory.settings)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await ReaderSettings().initFromPrefs(prefs);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = ReaderSettings();
  final codec = BackupCodec();
  late AccountPreferencesPlatform platform;
  late MemoryBackupJournal journal;
  late _ReaderSettingsRuntime runtime;
  late SettingsBackupService service;

  SettingsBackupService createService() => SettingsBackupService(
    journal: journal,
    runtime: runtime,
    logger: TestBackupLogger(),
  );

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    SecureCredentialStore.resetInstance();
    settings.resetPrefsCache();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    journal = MemoryBackupJournal();
    runtime = _ReaderSettingsRuntime();
    service = createService();
  });

  tearDown(() {
    settings.resetPrefsCache();
    platform.dispose();
    SecureCredentialStore.resetInstance();
  });

  Future<void> recreate() async {
    SharedPreferences.resetStatic();
    SecureCredentialStore.resetInstance();
    settings.resetPrefsCache();
    await ReaderSettings().initFromPrefs(await SharedPreferences.getInstance());
    service = createService();
  }

  Future<BackupDocument> exportThroughCodec() async {
    final document = (await service.capture()).select({
      BackupCategory.settings,
    });
    final encoded = await codec.encode(await codec.prepare(document));
    return codec.decode(encoded.bytes);
  }

  test('both novel toggles are portable bool settings', () {
    for (final key in _keys) {
      expect(
        BackupSchema.categoryOf(key),
        BackupCategory.settings,
        reason: key,
      );
      expect(BackupSchema.typeOf(key), 'bool', reason: key);
    }
  });

  test('real setters export, restore and reload both novel toggles', () async {
    await settings.setNovelDetailListLayout(false);
    await settings.setNovelAutoLocateLastReadChapter(true);
    // 漫画同名偏好保持独立，不被小说开关带动。
    expect(settings.autoLocateLastReadChapter, isFalse);

    await recreate();
    expect(settings.novelDetailListLayout, isFalse);
    expect(settings.novelAutoLocateLastReadChapter, isTrue);

    final document = await exportThroughCodec();
    for (final key in _keys) {
      expect(document.preferences[key]?.type, 'bool', reason: key);
      expect(
        document.preferences[key]?.value,
        key == 'reader_novel_detail_list_layout' ? isFalse : isTrue,
        reason: key,
      );
    }

    // 先改回默认值并重建 prefs 后端，证明恢复确实写入持久化而非内存缓存。
    await settings.setNovelDetailListLayout(true);
    await settings.setNovelAutoLocateLastReadChapter(false);
    await recreate();
    expect(settings.novelDetailListLayout, isTrue);
    expect(settings.novelAutoLocateLastReadChapter, isFalse);

    await service.restore(document, {BackupCategory.settings});
    expect(settings.novelDetailListLayout, isFalse);
    expect(settings.novelAutoLocateLastReadChapter, isTrue);
    expect(settings.autoLocateLastReadChapter, isFalse);

    for (var boot = 0; boot < 2; boot++) {
      await recreate();
      expect(settings.novelDetailListLayout, isFalse);
      expect(settings.novelAutoLocateLastReadChapter, isTrue);
      expect(settings.autoLocateLastReadChapter, isFalse);
    }
  });
}
