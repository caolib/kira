import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/backup/backup_validation.dart';
import 'package:kira/repositories/epub_grouping_store.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../test_helpers.dart';
import 'backup_test_support.dart';

final _books = [
  EpubBook(id: 'epub-${'1' * 64}', title: '系列 1'),
  EpubBook(id: 'epub-${'2' * 64}', title: '系列 2'),
  EpubBook(id: 'epub-${'3' * 64}', title: '另一卷'),
];

class _GroupingRuntime extends TestBackupRuntime {
  final store = EpubGroupingStore();

  @override
  Future<void> flush() => store.flush();

  @override
  Future<void> pause() => store.pauseForRestore();

  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    if (categories.contains(BackupCategory.settings)) {
      await store.reloadFromPrefs();
    }
  }

  @override
  void resume() => store.resumeAfterRestore();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountPreferencesPlatform platform;
  late SettingsBackupService service;
  final store = EpubGroupingStore();
  setUp(() async {
    setupSecureCredentialStoreForTest();
    await store.flush();
    store.resumeAfterRestore();
    platform = AccountPreferencesPlatform()..install();
    service = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: _GroupingRuntime(),
      logger: TestBackupLogger(),
    );
  });
  tearDown(() async {
    await store.flush();
    store.resumeAfterRestore();
    platform.dispose();
    teardownSecureCredentialStoreForTest();
  });

  test('分组键按真实字符串类型归入设置，文件与权限不在备份范围', () {
    expect(BackupSchema.typeOf(EpubGroupingStore.preferenceKey), 'string');
    expect(
      BackupSchema.categoryOf(EpubGroupingStore.preferenceKey),
      BackupCategory.settings,
    );
    expect(BackupSchema.categoryOf('epub_library_v1'), isNull);
    expect(
      BackupSchema.categoryOf('local_bookshelf_collapsed_sections_v1'),
      isNull,
    );
  });

  test('真实操作导出解析恢复后保留书名卷序与隔离标记，缺失文件重导仍关联', () async {
    await store.mergeGroups(await store.groupBooks(_books), title: '合并小说');
    var merged = (await store.groupBooks(_books)).single;
    await store.renameGroup(merged, '修改后的小说');
    merged = (await store.groupBooks(_books)).single;
    await store.reorderGroup(
      merged,
      _books.reversed.map((book) => book.id).toList(),
    );
    merged = (await store.groupBooks(_books)).single;
    await store.detachBooks(merged, {_books.first.id});
    final expected = await store.groupBooks(_books);
    final raw = (await SharedPreferences.getInstance()).getString(
      EpubGroupingStore.preferenceKey,
    );
    final snapshot = (await service.capture()).select({
      BackupCategory.settings,
    });
    expect(
      snapshot.preferences[EpubGroupingStore.preferenceKey]!.type,
      'string',
    );
    final codec = BackupCodec();
    final encoded = await codec.encode(await codec.prepare(snapshot));
    final decoded = await codec.decode(encoded.bytes);
    await store.mergeGroups(expected, title: '临时分组');
    var notifications = 0;
    void changed() => notifications++;
    store.addListener(changed);
    addTearDown(() => store.removeListener(changed));
    await service.restore(decoded, {BackupCategory.settings});
    expect(notifications, 1);
    SharedPreferences.resetStatic();
    expect(
      (await SharedPreferences.getInstance()).getString(
        EpubGroupingStore.preferenceKey,
      ),
      raw,
    );
    expect(await store.groupBooks([]), isEmpty);
    final restored = await store.groupBooks(_books);
    expect(
      restored.map((group) => group.key),
      expected.map((group) => group.key),
    );
    final grouped = restored.singleWhere((group) => group.books.length == 2);
    expect(grouped.title, '修改后的小说');
    expect(grouped.books.map((book) => book.id), [_books[2].id, _books[1].id]);
    expect(
      restored.singleWhere((group) => group.books.length == 1).books.single.id,
      _books.first.id,
    );
  });

  test('恢复未选分类不改分组，旧设置备份缺少分组键时清除覆盖', () async {
    await store.mergeGroups(await store.groupBooks(_books), title: '手动小说');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(EpubGroupingStore.preferenceKey);
    await service.restore(
      backupDocument({}, categories: {BackupCategory.readingHistory}),
      {BackupCategory.readingHistory},
    );
    expect(prefs.getString(EpubGroupingStore.preferenceKey), raw);
    await service.restore(
      backupDocument({}, categories: {BackupCategory.settings}),
      {BackupCategory.settings},
    );
    expect(prefs.containsKey(EpubGroupingStore.preferenceKey), isFalse);
    final automatic = await store.groupBooks(_books);
    expect(automatic, hasLength(2));
    expect(automatic.every((group) => !group.isManual), isTrue);
  });

  test('拒绝损坏分组备份，不把坏数据写入偏好', () {
    for (final raw in ['not-json', '[]', '{}', '{"version":999}']) {
      expect(
        () => validateBackupRecords({
          EpubGroupingStore.preferenceKey: BackupPreference.fromValue(raw),
        }),
        throwsA(isA<FormatException>()),
      );
    }
  });

  test('恢复写入返回失败时回滚到原分组', () async {
    await store.mergeGroups(await store.groupBooks(_books), title: '原分组');
    final snapshot = (await service.capture()).select({
      BackupCategory.settings,
    });
    final group = (await store.groupBooks(_books)).single;
    await store.renameGroup(group, '保留分组');
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(EpubGroupingStore.preferenceKey);
    platform.failKey = EpubGroupingStore.preferenceKey;
    platform.failValue =
        snapshot.preferences[EpubGroupingStore.preferenceKey]!.value;
    await expectLater(
      service.restore(snapshot, {BackupCategory.settings}),
      throwsA(isA<SettingsBackupException>()),
    );
    SharedPreferences.resetStatic();
    expect(
      (await SharedPreferences.getInstance()).getString(
        EpubGroupingStore.preferenceKey,
      ),
      before,
    );
    expect((await store.groupBooks(_books)).single.title, '保留分组');
  });
}
