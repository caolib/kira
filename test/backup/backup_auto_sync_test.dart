import 'dart:async';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_auto_sync.dart';
import 'package:kira/backup/backup_auto_sync_config.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/backup/backup_controller.dart';
import 'package:kira/backup/backup_settings.dart';
import 'package:kira/backup/webdav_config.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/utils/novel_reading_store.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'backup_test_support.dart';

class _FakeRemoteController extends BackupController {
  final List<WebDavBackupEntry> entries;
  final Map<String, Uint8List> payloads;
  Object? listError;
  int listCalls = 0;
  int downloadCalls = 0;
  int decodeCalls = 0;
  int restoreCalls = 0;
  BackupOperation? blockedAt;
  final entered = Completer<void>();
  final resume = Completer<void>();

  Future<void> _waitAt(BackupOperation operation) async {
    if (blockedAt != operation) return;
    blockedAt = null;
    entered.complete();
    await resume.future;
  }

  Set<BackupCategory>? lastRestoredCategories;

  _FakeRemoteController({
    required super.service,
    required super.codec,
    required this.entries,
    required this.payloads,
  });

  @override
  Future<List<WebDavBackupEntry>> list(
    WebDavConfig config,
    WebDavCredentials credentials, {
    CancelToken? cancel,
  }) async {
    listCalls++;
    await _waitAt(BackupOperation.listing);
    if (listError != null) throw listError!;
    return List.of(entries);
  }

  @override
  Future<Uint8List> download(
    WebDavConfig config,
    WebDavCredentials credentials,
    WebDavBackupEntry entry,
  ) async {
    downloadCalls++;
    await _waitAt(BackupOperation.downloading);
    final bytes = payloads[entry.name];
    if (bytes == null) {
      throw const WebDavException(WebDavErrorCode.notFound, status: 404);
    }
    return bytes;
  }

  @override
  Future<BackupDocument> decode(Uint8List bytes, {String? password}) async {
    decodeCalls++;
    await _waitAt(BackupOperation.decoding);
    return super.decode(bytes, password: password);
  }

  @override
  Future<void> restore(
    BackupDocument document,
    Set<BackupCategory> categories, {
    bool Function()? canStart,
  }) async {
    restoreCalls++;
    lastRestoredCategories = Set.of(categories);
    await super.restore(document, categories, canStart: canStart);
  }
}

Future<Uint8List> _encodeRemoteBackup({
  required BackupCodec codec,
  required Map<String, Object> values,
  required Set<BackupCategory> categories,
  String? deviceId,
  String? password,
}) async {
  final doc = BackupDocument(
    categories: categories,
    preferences: {
      for (final entry in values.entries)
        entry.key: BackupPreference.fromValue(entry.value),
    },
    exportedAt: DateTime.utc(2026, 12, 11, 10),
    deviceId: deviceId,
  );
  final prepared = await codec.prepare(doc);
  final encoded = await codec.encode(prepared, password: password);
  return encoded.bytes;
}

String _generatedName(DateTime utc, String suffix, {bool encrypted = false}) {
  final compact = utc.toUtc().toIso8601String().replaceAll(RegExp('[-:.]'), '');
  final hex = suffix.padLeft(24, '0');
  return 'kira-$compact-$hex.${encrypted ? 'kirabak' : 'json.gz'}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  final baseNow = DateTime.utc(2026, 12, 11, 10, 20);
  final webDavConfig = WebDavConfig(serverUrl: 'https://dav.example/kira/');
  const creds = WebDavCredentials(username: 'u', password: 'p');

  Future<
    ({
      MemoryBackupPreferences prefs,
      BackupSettings settings,
      _FakeRemoteController controller,
      BackupCodec codec,
      List<BackupAutoSyncEvent> events,
      BackupAutoSyncService service,
    })
  >
  createHarness({
    required List<WebDavBackupEntry> entries,
    required Map<String, Uint8List> payloads,
    DateTime Function()? now,
    bool enabled = true,
    int windowMinutes = 30,
    Set<BackupCategory> selectedCategories = const {
      BackupCategory.readingHistory,
      BackupCategory.settings,
    },
  }) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(webDavConfig, creds);
    await settings.saveAutoSync(
      BackupAutoSyncConfig(enabled: enabled, windowMinutes: windowMinutes),
    );
    await settings.saveSelectedCategories(selectedCategories);
    final codec = BackupCodec(
      cryptography: Cryptography.instance,
      iterations: 1000,
    );
    final backupService = SettingsBackupService(
      preferences: prefs,
      journal: MemoryBackupJournal(),
      runtime: TestBackupRuntime(),
    );
    final controller = _FakeRemoteController(
      service: backupService,
      codec: codec,
      entries: entries,
      payloads: payloads,
    );
    final events = <BackupAutoSyncEvent>[];
    final service = BackupAutoSyncService(
      settings: settings,
      controller: controller,
      now: now ?? () => baseNow,
      onEvent: events.add,
    );
    return (
      prefs: prefs,
      settings: settings,
      controller: controller,
      codec: codec,
      events: events,
      service: service,
    );
  }

  const localHistory =
      '{"chapterUuid":"ch1","chapterName":"第1话","page":1,"updatedAt":1700000000000}';
  const remoteHistory =
      '{"chapterUuid":"ch2","chapterName":"第2话","page":9,"updatedAt":1700000000000}';
  void testInvalidation(
    BackupOperation stage,
    String label,
    Future<void> Function(BackupSettings) change, {
    bool retry = false,
  }) {
    test('${stage.name} 期间$label，旧任务静默失效且不标记已同步', () async {
      final name = _generatedName(baseNow, 'a');
      final h = await createHarness(
        entries: [WebDavBackupEntry(name: name)],
        payloads: {},
      );
      addTearDown(h.controller.dispose);
      addTearDown(h.service.dispose);
      h.controller.payloads[name] = await _encodeRemoteBackup(
        codec: h.codec,
        categories: {BackupCategory.readingHistory},
        values: {'reading_history_demo': remoteHistory},
      );
      h.prefs.values['reading_history_demo'] = localHistory;
      h.controller.blockedAt = stage;
      final checking = h.service.checkNow();
      await h.controller.entered.future.timeout(const Duration(seconds: 5));
      expect(h.service.syncing, stage != BackupOperation.listing);
      await change(h.settings);
      h.controller.resume.complete();
      await checking;
      expect(
        h.controller.downloadCalls,
        stage == BackupOperation.listing ? 0 : 1,
      );
      expect(
        h.controller.decodeCalls,
        stage == BackupOperation.decoding ? 1 : 0,
      );
      expect(h.controller.restoreCalls, 0);
      expect(h.prefs.values['reading_history_demo'], localHistory);
      final stored = await h.settings.load();
      expect(stored.lastSyncedFileName, isNull);
      expect(stored.lastAutoSyncStatus, isNull);
      expect(h.events, isEmpty);
      expect(h.service.checking, isFalse);
      expect(h.service.syncing, isFalse);
      if (retry) {
        await h.service.checkNow();
        expect(h.controller.restoreCalls, 1);
        expect(h.prefs.values['reading_history_demo'], remoteHistory);
      }
    });
  }

  testInvalidation(
    BackupOperation.listing,
    '关闭自动同步',
    (s) => s.saveAutoSync(const BackupAutoSyncConfig()),
  );
  testInvalidation(BackupOperation.listing, '关闭后立即重开', (s) async {
    await s.saveAutoSync(const BackupAutoSyncConfig());
    await s.saveAutoSync(const BackupAutoSyncConfig(enabled: true));
  }, retry: true);
  testInvalidation(
    BackupOperation.listing,
    '关闭 WebDAV',
    (s) => s.saveEnabled(false),
  );
  testInvalidation(BackupOperation.listing, '清除连接', (s) => s.clearConnection());
  testInvalidation(
    BackupOperation.listing,
    '更换凭据',
    (s) => s.saveConnection(
      webDavConfig,
      const WebDavCredentials(username: 'other', password: 'p'),
    ),
  );
  testInvalidation(
    BackupOperation.downloading,
    '更换服务器',
    (s) => s.saveConnection(
      WebDavConfig(serverUrl: 'https://other.invalid/'),
      creds,
    ),
  );
  testInvalidation(
    BackupOperation.decoding,
    '取消勾选阅读历史',
    (s) => s.saveSelectedCategories({BackupCategory.settings}),
  );
  testInvalidation(
    BackupOperation.decoding,
    '修改时间窗口',
    (s) => s.saveAutoSync(
      const BackupAutoSyncConfig(enabled: true, windowMinutes: 15),
    ),
  );
  testInvalidation(
    BackupOperation.decoding,
    '修改备份密码',
    (s) =>
        s.saveEncryption(encrypted: true, remember: false, password: 'changed'),
  );

  test('清除连接后迟到的错误不回写同步状态，也不弹失败提示', () async {
    final h = await createHarness(entries: [], payloads: {});
    addTearDown(h.controller.dispose);
    addTearDown(h.service.dispose);
    h.controller
      ..blockedAt = BackupOperation.listing
      ..listError = const WebDavException(WebDavErrorCode.connection);
    final checking = h.service.checkNow();
    await h.controller.entered.future.timeout(const Duration(seconds: 5));
    await h.settings.clearConnection();
    h.controller.resume.complete();
    await checking;
    expect((await h.settings.load()).lastAutoSyncStatus, isNull);
    expect(h.events, isEmpty);
  });

  test('控制器通知恢复阶段时关闭同步，不进入恢复事务', () async {
    final name = _generatedName(baseNow, 'a');
    final h = await createHarness(
      entries: [WebDavBackupEntry(name: name)],
      payloads: {},
    );
    addTearDown(h.controller.dispose);
    addTearDown(h.service.dispose);
    h.controller.payloads[name] = await _encodeRemoteBackup(
      codec: h.codec,
      categories: {BackupCategory.readingHistory},
      values: {'reading_history_demo': remoteHistory},
    );
    h.prefs.values['reading_history_demo'] = localHistory;
    late Future<void> disabling;
    h.controller.addListener(() {
      if (h.controller.operation == BackupOperation.restoring) {
        disabling = h.settings.saveEnabled(false);
      }
    });
    await h.service.checkNow();
    await disabling;
    expect(h.prefs.values['reading_history_demo'], localHistory);
    expect((await h.settings.load()).lastSyncedFileName, isNull);
    expect(h.controller.busy, isFalse);
    expect(h.events, isEmpty);
  });

  test('配置仍在写入时不允许从旧快照启动同步，写入失败后可重新检查', () async {
    final h = await createHarness(entries: [], payloads: {});
    addTearDown(h.controller.dispose);
    addTearDown(h.service.dispose);
    await h.settings.ensureDeviceId();
    final gate = Completer<void>();
    h.prefs.beforeWrite = () async {
      h.prefs.beforeWrite = null;
      await gate.future;
      throw StateError('write failed');
    };
    final saving = expectLater(h.settings.saveEnabled(false), throwsStateError);
    await h.service.checkNow(force: true);
    gate.complete();
    await saving;
    expect(h.controller.listCalls, 0);
    await h.service.checkNow(force: true);
    expect(h.controller.listCalls, 1);
  });

  test('其他设备在时间窗内上传的备份会自动恢复并按勾选分类取交集，且同文件只恢复一次', () async {
    final codec = BackupCodec(
      cryptography: Cryptography.instance,
      iterations: 1000,
    );
    final uploadTime = baseNow.subtract(const Duration(minutes: 10));
    final fileName = _generatedName(uploadTime, 'a');
    final bytes = await _encodeRemoteBackup(
      codec: codec,
      deviceId: 'phone-device',
      categories: {BackupCategory.readingHistory, BackupCategory.settings},
      values: {
        'banner_visible': false,
        'reading_history_demo':
            '{"chapterUuid":"ch2","chapterName":"第2话","page":9,"updatedAt":1700000000000}',
      },
    );

    final h = await createHarness(
      entries: [WebDavBackupEntry(name: fileName, modified: uploadTime)],
      payloads: {fileName: bytes},
      selectedCategories: {BackupCategory.readingHistory},
    );
    addTearDown(() {
      h.service.dispose();
      h.controller.dispose();
    });

    final syncing = <bool>[];
    h.service.addListener(() => syncing.add(h.service.syncing));
    await h.service.checkNow(force: true);

    expect(syncing, [false, true, false]);
    expect(h.controller.listCalls, 1);
    expect(h.controller.downloadCalls, 1);
    expect(h.controller.restoreCalls, 1);
    expect(h.controller.lastRestoredCategories, {
      BackupCategory.readingHistory,
    });
    final stored = await h.prefs.readAll();
    expect(stored['reading_history_demo'], isNotNull);
    expect(stored.containsKey('banner_visible'), isFalse);
    expect(h.events.single.kind, BackupAutoSyncEventKind.restored);
    final loaded = await h.settings.load();
    expect(loaded.lastSyncedFileName, fileName);
    expect(loaded.lastAutoSyncStatus?.outcome, BackupAutoSyncOutcome.restored);

    // 再次检查同一文件：列表阶段直接去重，不展示同步浮条。
    syncing.clear();
    await h.service.checkNow(force: true);
    expect(syncing, isNot(contains(true)));
    expect(h.controller.listCalls, 2);
    expect(h.controller.downloadCalls, 1);
    expect(h.controller.restoreCalls, 1);
  });

  test('本机已上传文件在列表阶段零下载跳过；环形表缺失时靠 device_id 兜底跳过', () async {
    final codec = BackupCodec(
      cryptography: Cryptography.instance,
      iterations: 1000,
    );
    final uploadTime = baseNow.subtract(const Duration(minutes: 5));
    final fileName = _generatedName(uploadTime, 'b');

    final h = await createHarness(
      entries: [WebDavBackupEntry(name: fileName, modified: uploadTime)],
      payloads: {},
    );
    addTearDown(() {
      h.service.dispose();
      h.controller.dispose();
    });
    final localId = await h.settings.ensureDeviceId();
    h.controller.payloads[fileName] = await _encodeRemoteBackup(
      codec: codec,
      deviceId: localId,
      categories: {BackupCategory.settings},
      values: {'banner_visible': false},
    );

    // 情况 1：命中本机已上传文件名列表 -> 零下载跳过。
    await h.settings.recordUploadedFileName(fileName);
    await h.service.checkNow(force: true);
    expect(h.controller.downloadCalls, 0);
    expect(h.controller.restoreCalls, 0);

    // 情况 2：清空上传记录，靠文档 device_id 兜底识别为本机上传，跳过恢复并回填列表。
    await h.prefs.remove(BackupSettings.uploadedFileNamesKey);
    await h.service.checkNow(force: true);
    expect(h.controller.downloadCalls, 1);
    expect(h.controller.restoreCalls, 0);
    expect((await h.settings.load()).uploadedFileNames, contains(fileName));

    // 回填后再查恢复零下载。
    await h.service.checkNow(force: true);
    expect(h.controller.downloadCalls, 1);
  });

  test('超出时间窗口的远端备份不会下载或恢复', () async {
    final uploadTime = baseNow.subtract(const Duration(minutes: 45));
    final fileName = _generatedName(uploadTime, 'c');

    final h = await createHarness(
      entries: [WebDavBackupEntry(name: fileName, modified: uploadTime)],
      payloads: {},
    );
    addTearDown(() {
      h.service.dispose();
      h.controller.dispose();
    });

    await h.service.checkNow(force: true);
    expect(h.controller.listCalls, 1);
    expect(h.controller.downloadCalls, 0);
    expect(h.controller.restoreCalls, 0);
    expect(h.events, isEmpty);
  });

  test('加密备份：缺密码或密码不匹配时跳过且只轻提示一次，记住正确密码后自动解密恢复', () async {
    final codec = BackupCodec(
      cryptography: Cryptography.instance,
      iterations: 1000,
    );
    final uploadTime = baseNow.subtract(const Duration(minutes: 3));
    final fileName = _generatedName(uploadTime, 'd', encrypted: true);
    final bytes = await _encodeRemoteBackup(
      codec: codec,
      deviceId: 'other-device',
      password: 'correct-password',
      categories: {BackupCategory.settings},
      values: {'banner_visible': false},
    );

    final h = await createHarness(
      entries: [WebDavBackupEntry(name: fileName, modified: uploadTime)],
      payloads: {fileName: bytes},
    );
    addTearDown(() {
      h.service.dispose();
      h.controller.dispose();
    });

    // 无密码：零下载跳过并提示一次。
    await h.service.checkNow(force: true);
    expect(h.controller.downloadCalls, 0);
    expect(h.events, hasLength(1));
    expect(
      h.events.last.kind,
      BackupAutoSyncEventKind.skippedEncryptedNoPassword,
    );

    // 同一文件再次触发：不重复提示。
    await h.service.checkNow(force: true);
    expect(h.events, hasLength(1));

    // 换一个加密文件 + 错误密码：提示密码不匹配一次。
    final fileName2 = _generatedName(
      baseNow.subtract(const Duration(minutes: 2)),
      'e',
      encrypted: true,
    );
    h.controller.entries.insert(0, WebDavBackupEntry(name: fileName2));
    h.controller.payloads[fileName2] = bytes;
    await h.settings.saveEncryption(
      encrypted: true,
      remember: true,
      password: 'wrong-password',
    );
    await h.service.checkNow(force: true);
    expect(h.controller.downloadCalls, 1);
    expect(h.controller.restoreCalls, 0);
    expect(h.events, hasLength(2));
    expect(
      h.events.last.kind,
      BackupAutoSyncEventKind.skippedEncryptedWrongPassword,
    );

    // 保存正确密码后即可自动解密恢复。
    await h.settings.saveEncryption(
      encrypted: true,
      remember: true,
      password: 'correct-password',
    );
    await h.service.checkNow(force: true);
    expect(h.controller.restoreCalls, 1);
    expect(h.events.last.kind, BackupAutoSyncEventKind.restored);
  });

  test('开始下载后失败，清除进行中状态并保留失败事件', () async {
    final h = await createHarness(
      entries: [WebDavBackupEntry(name: _generatedName(baseNow, 'a'))],
      payloads: {},
    );
    addTearDown(h.controller.dispose);
    addTearDown(h.service.dispose);
    final syncing = <bool>[];
    h.service.addListener(() => syncing.add(h.service.syncing));
    await h.service.checkNow();
    expect(syncing, [false, true, false]);
    expect(h.events.single.kind, BackupAutoSyncEventKind.failed);
  });

  test('切回前台冷却避免高频请求；网络失败发失败提示且不记为已同步', () async {
    var clock = baseNow;
    final uploadTime = baseNow.subtract(const Duration(minutes: 5));
    final fileName = _generatedName(uploadTime, 'f');
    final codec = BackupCodec(
      cryptography: Cryptography.instance,
      iterations: 1000,
    );
    final bytes = await _encodeRemoteBackup(
      codec: codec,
      deviceId: 'other-device',
      categories: {BackupCategory.settings},
      values: {'banner_visible': false},
    );

    final h = await createHarness(
      entries: [WebDavBackupEntry(name: fileName, modified: uploadTime)],
      payloads: {fileName: bytes},
      now: () => clock,
    );
    addTearDown(() {
      h.service.dispose();
      h.controller.dispose();
    });

    h.controller.listError = const WebDavException(WebDavErrorCode.connection);
    await h.service.checkNow();
    expect(h.controller.listCalls, 1);
    expect(h.events.single.kind, BackupAutoSyncEventKind.failed);

    // 冷却期内再次切回前台不重复请求。
    clock = clock.add(const Duration(seconds: 30));
    await h.service.checkNow();
    expect(h.controller.listCalls, 1);

    // 冷却过后网络恢复，自动重试并成功恢复。
    h.controller.listError = null;
    clock = clock.add(const Duration(seconds: 40));
    await h.service.checkNow();
    expect(h.controller.listCalls, 2);
    expect(h.controller.restoreCalls, 1);
    expect(h.events.last.kind, BackupAutoSyncEventKind.restored);
  });

  test('NovelReadingStore 恢复期间暂停写入，恢复完成后触发 changes 与 restored 通知', () async {
    SharedPreferences.setMockInitialValues({});
    final store = NovelReadingStore();
    var changesCount = 0;
    var restoredCount = 0;
    void onChanges() => changesCount++;
    void onRestored() => restoredCount++;
    NovelReadingStore.changes.addListener(onChanges);
    NovelReadingStore.restored.addListener(onRestored);
    addTearDown(() {
      NovelReadingStore.changes.removeListener(onChanges);
      NovelReadingStore.restored.removeListener(onRestored);
      NovelReadingStore.resumeAfterRestore();
    });

    await NovelReadingStore.pauseForRestore();
    await store.saveProgress(
      NovelReadingProgress(
        pathWord: 'novel-a',
        name: 'A',
        cover: '',
        volumeId: 'v1',
        volumeName: 'Vol 1',
        chapterName: 'Ch 1',
        entryIndex: 3,
        updatedAt: DateTime.utc(2026, 12, 11, 10),
      ),
    );
    expect(await store.readProgress('novel-a'), isNull);

    NovelReadingStore.notifyRestored();
    NovelReadingStore.resumeAfterRestore();
    expect(changesCount, 1);
    expect(restoredCount, 1);
  });
}
