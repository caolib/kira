import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel_reader_status_settings.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/reader_status_prefs.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountPreferencesPlatform platform;

  setUp(() {
    platform = AccountPreferencesPlatform()..install();
  });

  tearDown(() {
    ReaderSettings.resetForTest();
    platform.dispose();
  });

  for (final novel in [false, true]) {
    final key = novel
        ? 'novel_status_overlay_order'
        : 'reader_status_overlay_order';

    Future<ReaderStatusPrefs> coldBoot() async {
      SharedPreferences.resetStatic();
      ReaderSettings.resetForTest();
      final prefs = await SharedPreferences.getInstance();
      final reader = ReaderSettings();
      await reader.initFromPrefs(prefs);
      if (!novel) return reader;
      final status = NovelReaderStatusSettings.forTest();
      await status.initFromPrefs(prefs, persistMigrations: false);
      return status;
    }

    test('$key：设置备份导出、解析、恢复和重建保留自定义顺序', () async {
      SecureCredentialStore.resetInstance();
      addTearDown(SecureCredentialStore.resetInstance);
      final status = await coldBoot();
      final requested = status.statusOverlayOrder.reversed.toList();
      await status.setStatusOverlayOrder(requested);
      final backup = SettingsBackupService(
        journal: MemoryBackupJournal(),
        runtime: TestBackupRuntime(),
        logger: TestBackupLogger(),
      );
      expect(BackupSchema.categoryOf(key), BackupCategory.settings);
      expect(BackupSchema.typeOf(key), 'string_list');
      final data = await backup.exportPlainText();
      await status.setStatusOverlayOrder([]);
      await backup.importPlainText(data);
      expect((await coldBoot()).statusOverlayOrder, requested);
    });

    for (final existing in [false, true]) {
      for (final throws in [false, true]) {
        test('$key：保存失败不发布，原值存在 $existing，抛异常 $throws，可原样重试', () async {
          var status = await coldBoot();
          if (existing) {
            await status.setStatusOverlayOrder(['page']);
            status = await coldBoot();
          }
          final original = status.statusOverlayOrder;
          final requested = original.reversed.toList();
          final notifications = <List<String>>[];
          void listen() => notifications.add(status.statusOverlayOrder);
          status.addListener(listen);
          addTearDown(() => status.removeListener(listen));
          platform
            ..failKey = key
            ..failValue = requested
            ..throwOnFailure = throws;
          if (throws) {
            // 模拟平台已经更新缓存才报错：仅 reload 无法恢复旧顺序。
            platform.beforeWrite = (key, value) async {
              if (value != null) platform.values[key] = value;
            };
          }
          await expectLater(
            status.setStatusOverlayOrder(requested),
            throws ? throwsA(isA<PlatformException>()) : throwsStateError,
          );
          expect(platform.failKey, isNull);
          expect(status.statusOverlayOrder, original);
          expect(notifications, isEmpty);
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getStringList(key), existing ? original : null);
          expect(platform.values['flutter.$key'], existing ? original : null);

          // 不重载就重试，防止错误的内存值让相同顺序被判定为无变化。
          platform.operations.clear();
          await status.setStatusOverlayOrder(requested);
          await status.setStatusOverlayOrder([...requested, 'unknown']);
          expect(platform.operations, hasLength(1));
          expect(notifications, [requested]);
          expect(prefs.getStringList(key), requested);
          expect(platform.values['flutter.$key'], requested);
          expect((await coldBoot()).statusOverlayOrder, requested);
        });
      }
    }
  }
}
