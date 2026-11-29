import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../test_helpers.dart';
import 'backup_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountPreferencesPlatform platform;
  setUp(() {
    setupSecureCredentialStoreForTest();
    platform = AccountPreferencesPlatform()..install();
  });
  tearDown(() {
    platform.dispose();
    teardownSecureCredentialStoreForTest();
  });

  test('epub original layout defaults off for new and legacy records', () {
    const defaults = NovelReaderSettings();
    expect(defaults.epubOriginalLayout, isFalse);
    expect(defaults.toJson()['epubOriginalLayout'], isFalse);
    expect(NovelReaderSettings.fromJson(const {}).epubOriginalLayout, isFalse);
    expect(
      NovelReaderSettings.fromJson(const {
        'epubOriginalLayout': true,
      }).epubOriginalLayout,
      isTrue,
    );
    for (final invalid in [null, 1, 'true', [], {}]) {
      expect(
        NovelReaderSettings.fromJson({
          'epubOriginalLayout': invalid,
        }).epubOriginalLayout,
        isFalse,
        reason: 'invalid value: $invalid',
      );
    }
    const enabled = NovelReaderSettings(epubOriginalLayout: true);
    expect(enabled, isNot(defaults));
    expect(enabled.hashCode, isNot(defaults.hashCode));
    expect(enabled.copyWith(epubOriginalLayout: false), defaults);
  });

  test(
    'epub original layout survives settings backup through the existing string key',
    () async {
      final service = SettingsBackupService(
        journal: MemoryBackupJournal(),
        runtime: TestBackupRuntime(),
        logger: TestBackupLogger(),
      );
      final codec = BackupCodec();
      expect(
        BackupSchema.categoryOf(NovelReaderSettings.storageKey),
        BackupCategory.settings,
      );
      expect(BackupSchema.typeOf(NovelReaderSettings.storageKey), 'string');

      // 真实写入路径：通过 copyWith 改为非默认值后落盘。
      final chosen = const NovelReaderSettings().copyWith(
        epubOriginalLayout: true,
      );
      await chosen.save();
      final snapshot = (await service.capture()).select({
        BackupCategory.settings,
      });
      expect(
        snapshot.preferences[NovelReaderSettings.storageKey]!.type,
        'string',
      );
      final data = await codec.encode(await codec.prepare(snapshot));
      final backup = await codec.decode(data.bytes);

      await const NovelReaderSettings().save();
      SharedPreferences.resetStatic();
      expect((await NovelReaderSettings.load()).epubOriginalLayout, isFalse);

      await service.restore(backup, {BackupCategory.settings});
      SharedPreferences.resetStatic();
      final restored = await NovelReaderSettings.load();
      expect(restored.epubOriginalLayout, isTrue);
      expect(restored, chosen);
    },
  );
}
