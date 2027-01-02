import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_runtime.dart';
import 'package:kira/models/novel_reader_status_settings.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/reading_history.dart';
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

  SettingsBackupService createService() => SettingsBackupService(
    journal: MemoryBackupJournal(),
    runtime: TestBackupRuntime(delegate: SettingsBackupRuntime()),
  );

  Map<String, dynamic> decodeBackup(String backup) {
    final decoded = jsonDecode(backup);
    if (decoded is! Map) fail('backup is not a JSON object');
    return Map<String, dynamic>.from(decoded);
  }

  Map<String, dynamic> preferencesOf(Map<String, dynamic> backup) {
    final preferences = backup['preferences'];
    if (preferences is! Map) fail('preferences is not a JSON object');
    return Map<String, dynamic>.from(preferences);
  }

  test(
    'update frequency round-trips while timestamps stay on this device',
    () async {
      final user = UserManager();
      await user.init();
      final service = createService();
      final now = DateTime.utc(2026, 11, 6);
      await user.recordUpdateCheckSuccess('stable', at: now);
      await user.recordUpdateCheckSuccess('beta', at: now);
      for (final frequency in UpdateCheckFrequency.values) {
        await user.setUpdateCheckFrequency(frequency);
        final backup = await service.exportPlainText();
        final preferences = preferencesOf(decodeBackup(backup));
        expect(preferences['auto_check_update_frequency'], {
          'type': 'string',
          'value': frequency.name,
        });
        expect(
          preferences.containsKey('auto_check_update_last_success_stable'),
          isFalse,
        );
        expect(
          preferences.containsKey('auto_check_update_last_success_beta'),
          isFalse,
        );
        expect(
          service.inspectPlainText(backup).preferenceCount,
          greaterThan(0),
        );
        await user.setUpdateCheckFrequency(UpdateCheckFrequency.startup);
        await service.importPlainText(backup);
        // The test runtime skips global reloads; reload the owning store here.
        await user.init(persistMigrations: false);
        expect(user.updateCheckFrequency, frequency);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getInt('auto_check_update_last_success_stable'),
          now.millisecondsSinceEpoch,
        );
        expect(
          prefs.getInt('auto_check_update_last_success_beta'),
          now.millisecondsSinceEpoch,
        );
      }
    },
  );

  test('restoring an old update toggle replaces a newer frequency', () async {
    final user = UserManager();
    await user.init();
    final service = createService();
    for (final enabled in [false, true]) {
      await user.setUpdateCheckFrequency(UpdateCheckFrequency.monthly);
      final legacy = decodeBackup(await service.exportPlainText());
      final preferences = preferencesOf(legacy)
        ..remove('auto_check_update_frequency')
        ..['auto_check_update'] = {'type': 'bool', 'value': enabled};
      legacy['preferences'] = preferences;
      await service.importPlainText(jsonEncode(legacy));
      await user.init(persistMigrations: false);
      expect(
        user.updateCheckFrequency,
        enabled ? UpdateCheckFrequency.startup : UpdateCheckFrequency.never,
      );
    }
  });

  test('exports only portable app settings by default', () async {
    final prefs = await SharedPreferences.getInstance();
    await SecureCredentialStore().writeToken('10018');
    await SecureCredentialStore().writePassword('password-1');
    await prefs.setString('zhipu_api_key', 'api-key-1');
    await prefs.setBool('auto_login', true);
    await prefs.setBool('image_viewer_auto_rotate_landscape', true);
    await prefs.setInt('image_viewer_landscape_rotation', -1);
    await prefs.setString('cache_home', '{"stale":false}');
    await prefs.setString(
      'cache_manga_chapter_detail_v1_comic-a_chapter-3',
      '{"chapter":{"contents":[{"url":"https://example.com/1.jpg"}]}}',
    );
    await ReadingHistory.save(
      pathWord: 'comic-a',
      group: ReadingHistory.defaultGroup,
      chapterUuid: 'chapter-3',
      chapterName: '第3话',
      page: 5,
      totalPage: 20,
    );

    final backup = await createService().exportPlainText();
    final decoded = decodeBackup(backup);
    final preferences = preferencesOf(decoded);

    expect(decoded['categories'], ['settings']);
    expect(preferences.containsKey('user_token'), isFalse);
    expect(preferences.containsKey('saved_password'), isFalse);
    expect(preferences.containsKey('zhipu_api_key'), isFalse);
    expect(preferences.containsKey('auto_login'), isFalse);
    expect(preferences['image_viewer_auto_rotate_landscape']?['value'], true);
    expect(preferences['image_viewer_landscape_rotation']?['value'], -1);
    expect(preferences.containsKey('reading_history_comic-a'), isFalse);
    expect(preferences.containsKey('cache_home'), isFalse);
    expect(
      preferences.containsKey(
        'cache_manga_chapter_detail_v1_comic-a_chapter-3',
      ),
      isFalse,
    );
  });

  test(
    'comment page count is portable and removed auto-load key is excluded',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('comment_initial_pages', 5);
      await prefs.setBool('comment_auto_load_all', true);
      final service = createService();
      final backup = await service.exportPlainText();
      final preferences = preferencesOf(decodeBackup(backup));
      expect(preferences['comment_initial_pages']?['value'], 5);
      expect(preferences.containsKey('comment_auto_load_all'), isFalse);

      await prefs.setInt('comment_initial_pages', 1);
      await service.importPlainText(backup);
      expect(prefs.getInt('comment_initial_pages'), 5);

      final legacy = decodeBackup(backup);
      final legacyPreferences = preferencesOf(legacy);
      legacyPreferences['comment_auto_load_all'] = {
        'type': 'bool',
        'value': true,
      };
      legacy['preferences'] = legacyPreferences;
      await prefs.remove('comment_auto_load_all');
      await service.importPlainText(jsonEncode(legacy));
      expect(prefs.getInt('comment_initial_pages'), 5);
      expect(prefs.containsKey('comment_auto_load_all'), isFalse);
    },
  );

  test('节点偏好可跨旧备份恢复，跳过线路编号和运行缓存', () async {
    final user = UserManager();
    await user.init();
    final prefs = await SharedPreferences.getInstance();
    await user.setFixedNodeHost('mapi.hotmangasd.com');
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    await prefs.setInt('api_route', 1);
    await prefs.setString('cache_hot_api_last_host', '"mapi.hotmangasg.com"');
    final service = createService();
    final legacy = decodeBackup(await service.exportPlainText());
    final entries = preferencesOf(legacy);
    expect(entries.containsKey('api_route'), isFalse);
    expect(entries.containsKey('cache_hot_api_last_host'), isFalse);
    expect(entries['network_selection_mode'], {'type': 'int', 'value': 1});
    expect(entries['network_fixed_node_host'], {
      'type': 'string',
      'value': 'mapi.hotmangasd.com',
    });
    entries['api_route'] = {'type': 'int', 'value': 0};
    legacy['preferences'] = entries;
    await prefs.remove('api_route');
    await user.setNetworkSelectionMode(NetworkSelectionMode.automatic);
    await user.setFixedNodeHost(null);
    await service.importPlainText(jsonEncode(legacy));
    await user.init(persistMigrations: false);
    expect(user.networkSelectionMode, NetworkSelectionMode.fixedNode);
    expect(user.fixedNodeHost, 'mapi.hotmangasd.com');
    expect(prefs.containsKey('api_route'), isFalse);
  });

  test('reader overlay colors round-trip as integer preferences', () async {
    final prefs = await SharedPreferences.getInstance();
    final manga = ReaderSettings();
    final novel = NovelReaderStatusSettings();
    await manga.initFromPrefs(prefs);
    await novel.initFromPrefs(prefs);
    const colors = {
      'reader_status_overlay_foreground': 0xFFF5F5F5,
      'reader_status_overlay_background': 0xFF102030,
      'novel_status_overlay_foreground': 0xFF203040,
      'novel_status_overlay_background': 0xFFE8DCC8,
    };
    await manga.setStatusOverlayForeground(
      colors['reader_status_overlay_foreground'],
    );
    await manga.setStatusOverlayBackground(
      colors['reader_status_overlay_background'],
    );
    await novel.setStatusOverlayForeground(
      colors['novel_status_overlay_foreground'],
    );
    await novel.setStatusOverlayBackground(
      colors['novel_status_overlay_background'],
    );

    final service = createService();
    final backup = await service.exportPlainText();
    final preferences = preferencesOf(decodeBackup(backup));
    for (final entry in colors.entries) {
      expect(BackupSchema.categoryOf(entry.key), BackupCategory.settings);
      expect(preferences[entry.key], {'type': 'int', 'value': entry.value});
    }
    expect(service.inspectPlainText(backup).preferenceCount, greaterThan(0));

    await manga.setStatusOverlayForeground(null);
    await manga.setStatusOverlayBackground(null);
    await novel.setStatusOverlayForeground(null);
    await novel.setStatusOverlayBackground(null);
    final defaultColorsBackup = await service.exportPlainText();
    final defaultPreferences = preferencesOf(decodeBackup(defaultColorsBackup));
    for (final key in colors.keys) {
      expect(defaultPreferences.containsKey(key), isFalse);
    }

    await service.importPlainText(backup);
    for (final entry in colors.entries) {
      expect(prefs.getInt(entry.key), entry.value);
    }
    await manga.initFromPrefs(prefs);
    await novel.initFromPrefs(prefs);
    expect(
      manga.statusOverlayForeground,
      colors['reader_status_overlay_foreground'],
    );
    expect(
      manga.statusOverlayBackground,
      colors['reader_status_overlay_background'],
    );
    expect(
      novel.statusOverlayForeground,
      colors['novel_status_overlay_foreground'],
    );
    expect(
      novel.statusOverlayBackground,
      colors['novel_status_overlay_background'],
    );

    await service.importPlainText(defaultColorsBackup);
    for (final key in colors.keys) {
      expect(prefs.containsKey(key), isFalse);
    }
    await manga.initFromPrefs(prefs);
    await novel.initFromPrefs(prefs);
    expect(manga.statusOverlayForeground, isNull);
    expect(manga.statusOverlayBackground, isNull);
    expect(novel.statusOverlayForeground, isNull);
    expect(novel.statusOverlayBackground, isNull);
  });

  test('exports sensitive settings only when requested', () async {
    final prefs = await SharedPreferences.getInstance();
    await SecureCredentialStore().writeToken('10018');
    await SecureCredentialStore().writePassword('password-1');
    await prefs.setString('zhipu_api_key', 'api-key-1');
    await prefs.setString(
      'ai_providers',
      jsonEncode([
        {'id': 'openai', 'name': 'OpenAI', 'apiKey': '10158'},
      ]),
    );
    await prefs.setBool('auto_login', true);

    final backup = await createService().exportPlainText(
      options: const SettingsBackupOptions(includeSensitive: true),
    );
    final decoded = decodeBackup(backup);
    final preferences = preferencesOf(decoded);
    final summary = createService().inspectPlainText(backup);

    expect(decoded['categories'], containsAll(['account', 'aiConnection']));
    expect(summary.sensitivePreferenceCount, 5);
    expect(preferences['user_token']?['value'], '10018');
    expect(preferences['saved_password']?['value'], 'password-1');
    expect(preferences['zhipu_api_key']?['value'], 'api-key-1');
    expect(preferences.containsKey('ai_providers'), isTrue);
    expect(preferences['auto_login']?['value'], true);
  });

  test('inspect rejects empty, fenced-only, and non-JSON input', () {
    final service = createService();
    expect(
      () => service.inspectPlainText(''),
      throwsA(
        isA<SettingsBackupException>().having(
          (e) => e.code,
          'code',
          SettingsBackupErrorCode.emptyFile,
        ),
      ),
    );
    expect(
      () => service.inspectPlainText('```\n```'),
      throwsA(
        isA<SettingsBackupException>().having(
          (e) => e.code,
          'code',
          SettingsBackupErrorCode.emptyFile,
        ),
      ),
    );
    expect(
      () => service.inspectPlainText('not-json'),
      throwsA(
        isA<SettingsBackupException>().having(
          (e) => e.code,
          'code',
          SettingsBackupErrorCode.invalidJson,
        ),
      ),
    );
  });

  test(
    'double page preferences round-trip through export and import',
    () async {
      final user = UserManager();
      await user.init();
      final service = createService();

      // 先改到非默认值，导出，再改成另一组值确认导入能把它覆盖回去。
      await user.setReaderDoublePage(true);
      await user.setReaderDoublePageCoverAlone(false);
      final backup = await service.exportPlainText();
      final preferences = preferencesOf(decodeBackup(backup));
      expect(preferences['reader_double_page'], {
        'type': 'bool',
        'value': true,
      });
      expect(preferences['reader_double_page_cover_alone'], {
        'type': 'bool',
        'value': false,
      });

      await user.setReaderDoublePage(false);
      await user.setReaderDoublePageCoverAlone(true);
      await service.importPlainText(
        backup,
        categories: {BackupCategory.settings},
      );
      user.reader.resetPrefsCache();
      await user.init(persistMigrations: false);

      expect(user.readerDoublePage, isTrue);
      expect(user.readerDoublePageCoverAlone, isFalse);
    },
  );

  test('import overrides user settings and keeps cache untouched', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_token', '10000');
    await prefs.setBool('auto_login', false);
    await prefs.setString('cache_home', '{"stale":true}');
    await prefs.setString(
      'cache_manga_chapter_detail_v1_comic-b_chapter-8',
      '{"chapter":{"contents":[{"url":"https://example.com/old.jpg"}]}}',
    );

    final backup = jsonEncode({
      'app': 'kira',
      'kind': 'settings_backup',
      'version': 1,
      'exported_at': '2026-05-06T10:00:00.000Z',
      'preferences': {
        'user_token': {'type': 'string', 'value': '67890'},
        'auto_login': {'type': 'bool', 'value': true},
        'image_viewer_auto_rotate_landscape': {'type': 'bool', 'value': true},
        'image_viewer_landscape_rotation': {'type': 'int', 'value': -1},
        'reading_history_comic-b': {
          'type': 'string',
          'value': jsonEncode({
            'chapterUuid': 'chapter-8',
            'chapterName': '第8话',
            'page': 9,
            'totalPage': 30,
          }),
        },
      },
    });

    final summary = await createService().importPlainText(
      backup,
      categories: {
        BackupCategory.settings,
        BackupCategory.account,
        BackupCategory.readingHistory,
      },
    );
    final record = await ReadingHistory.get('comic-b');

    expect(summary.preferenceCount, 5);
    expect(await SecureCredentialStore().readToken(), '67890');
    expect(prefs.containsKey('user_token'), isFalse);
    expect(prefs.getBool('auto_login'), isTrue);
    expect(prefs.getBool('image_viewer_auto_rotate_landscape'), isTrue);
    expect(prefs.getInt('image_viewer_landscape_rotation'), -1);
    expect(record?.chapterUuid, 'chapter-8');
    expect(record?.page, 9);
    expect(prefs.getString('cache_home'), '{"stale":true}');
    expect(
      prefs.getString('cache_manga_chapter_detail_v1_comic-b_chapter-8'),
      '{"chapter":{"contents":[{"url":"https://example.com/old.jpg"}]}}',
    );
  });

  test(
    'clearAllPreferences removes settings, reading history, and cache',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await SecureCredentialStore().writeToken('10018');
      await prefs.setString('cache_home', '{"stale":false}');
      await ReadingHistory.save(
        pathWord: 'comic-c',
        chapterUuid: 'chapter-12',
        chapterName: '第12话',
        page: 4,
        totalPage: 18,
      );

      final removedCount = await createService().clearAllPreferences();

      expect(removedCount, 3);
      expect(prefs.getKeys(), isEmpty);
      expect(await ReadingHistory.get('comic-c'), isNull);
    },
  );
}
