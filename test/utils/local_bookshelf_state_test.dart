import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:kira/utils/local_bookshelf_state.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
  });
  tearDown(teardownSecureCredentialStoreForTest);

  test('缺失状态保留导入区默认展开，读取不写入默认值', () async {
    expect(
      await LocalBookshelfState().readCollapsed(),
      LocalBookshelfState.defaultCollapsed,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(LocalBookshelfState.storageKey), isFalse);
  });

  test('默认 prefs 后端重建恢复各区块，包括全部展开与全部折叠', () async {
    final state = LocalBookshelfState();
    final prefs = await SharedPreferences.getInstance();
    for (final collapsed in <Set<LocalBookshelfSection>>[
      {},
      LocalBookshelfSection.values.toSet(),
      {LocalBookshelfSection.novel},
    ]) {
      await state.saveCollapsed(collapsed);
      expect(prefs.getStringList(LocalBookshelfState.storageKey), [
        for (final section in LocalBookshelfSection.values)
          if (collapsed.contains(section)) section.name,
      ]);
      expect(await LocalBookshelfState().readCollapsed(), collapsed);
    }
  });

  test('串行保存快照，等待中的读取不会取得旧状态', () async {
    final preferences = _ControlledPreferences();
    final state = LocalBookshelfState(preferences: preferences);
    final gate = Completer<void>();
    preferences.gate = gate;
    final collapsed = {LocalBookshelfSection.comic};
    final first = state.saveCollapsed(collapsed);
    collapsed.add(LocalBookshelfSection.imported);
    await preferences.started.future;
    final second = state.saveCollapsed({LocalBookshelfSection.novel});
    final read = state.readCollapsed();
    expect(preferences.writes, 1);
    gate.complete();
    await Future.wait([first, second]);
    expect(await read, {LocalBookshelfSection.novel});
    expect(preferences.saved.first, ['comic']);
    expect(preferences.writes, 2);
  });

  for (final initiallySaved in [false, true]) {
    test('写失败补偿平台缓存，保留原始异常并可重试：原键存在 $initiallySaved', () async {
      final original = {LocalBookshelfSection.imported};
      if (initiallySaved) await LocalBookshelfState().saveCollapsed(original);
      final preferences = _ControlledPreferences()..failNext = true;
      final state = LocalBookshelfState(preferences: preferences);
      await expectLater(
        state.saveCollapsed({LocalBookshelfSection.comic}),
        throwsStateError,
      );
      expect(
        await LocalBookshelfState().readCollapsed(),
        initiallySaved ? original : LocalBookshelfState.defaultCollapsed,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(LocalBookshelfState.storageKey), initiallySaved);
      final error = StateError('prefs write exception');
      preferences.error = error;
      await expectLater(
        state.saveCollapsed({LocalBookshelfSection.novel}),
        throwsA(same(error)),
      );
      expect(
        await LocalBookshelfState().readCollapsed(),
        initiallySaved ? original : LocalBookshelfState.defaultCollapsed,
      );
      await state.saveCollapsed({LocalBookshelfSection.novel});
      expect(await LocalBookshelfState().readCollapsed(), {
        LocalBookshelfSection.novel,
      });
    });
  }

  test('折叠状态不进入任何备份分类，导出、解析和恢复均不改本机状态', () async {
    final state = LocalBookshelfState();
    await state.saveCollapsed({LocalBookshelfSection.comic});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('reader_mode', 1);
    final service = SettingsBackupService(
      journal: MemoryBackupJournal(),
      runtime: TestBackupRuntime(),
    );
    final raw = await service.exportPlainText(
      options: SettingsBackupOptions(categories: BackupCategory.values.toSet()),
    );
    final document = BackupDocument.parse(raw);
    expect(BackupSchema.categoryOf(LocalBookshelfState.storageKey), isNull);
    expect(BackupSchema.typeOf(LocalBookshelfState.storageKey), isNull);
    expect(
      document.preferences.containsKey(LocalBookshelfState.storageKey),
      isFalse,
    );
    expect(document.preferences['reader_mode']?.value, 1);
    await state.saveCollapsed({LocalBookshelfSection.imported});
    await prefs.setInt('reader_mode', 2);
    await service.restore(document, {BackupCategory.settings});
    expect(prefs.getInt('reader_mode'), 1);
    expect(await LocalBookshelfState().readCollapsed(), {
      LocalBookshelfSection.imported,
    });
  });
}

class _ControlledPreferences extends AppPreferences {
  final started = Completer<void>();
  final saved = <List<String>>[];
  Completer<void>? gate;
  bool failNext = false;
  Object? error;
  int writes = 0;

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    writes++;
    saved.add(List.of(value));
    if (!started.isCompleted) started.complete();
    final waiting = gate;
    gate = null;
    await waiting?.future;
    final written = await super.setStringList(key, value);
    final failure = error;
    error = null;
    if (failure != null) throw failure;
    if (failNext) {
      failNext = false;
      return false;
    }
    return written;
  }
}
