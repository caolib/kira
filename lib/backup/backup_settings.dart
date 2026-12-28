import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../models/secure_credential_store.dart';
import '../utils/app_logger.dart';
import 'backup_auto_sync_config.dart';
import 'backup_category.dart';
import 'backup_preferences.dart';
import 'backup_schedule.dart';
import 'webdav_config.dart';

class BackupSettingsData {
  static const defaultCategories = <BackupCategory>{
    BackupCategory.settings,
    BackupCategory.readingHistory,
    BackupCategory.readingStatistics,
    BackupCategory.bookmarks,
    BackupCategory.account,
    BackupCategory.aiConnection,
  };

  final WebDavConfig? connection;
  final WebDavCredentials credentials;

  /// WebDAV 总开关。关闭时整条远端链路停摆，也不展示任何连接配置。
  /// 从未动过开关时按「是否已保存过服务器」推断：老配置仍按开启对待。
  final bool webDavEnabled;
  final bool encrypted;
  final String? rememberedPassword;
  final BackupSchedule schedule;
  final int retentionLimit; // 0 表示不限，仅用于远端备份。
  final DateTime? lastAutoBackupAt;

  /// 用户持久化的备份内容勾选；手动（本地/WebDAV）与定时备份共用。
  final Set<BackupCategory> selectedCategories;

  /// 是否已在本机确认过允许定时备份未加密上传敏感分类（账号 / AI 连接）。
  /// 仅影响定时备份，手动未加密导出仍每次提示。
  final bool autoAllowUnencryptedSensitive;

  /// 自动同步最近配置变化配置（仅本机生效，不参与备份）。
  final BackupAutoSyncConfig autoSync;

  /// 本机唯一设备标识（仅本机生效，不参与备份）。
  final String? deviceId;

  /// 本机已上传到 WebDAV 的备份文件名环形表，用于在 PROPFIND 阶段零下载识别本机上传。
  final List<String> uploadedFileNames;

  /// 最近一次已同步/手动恢复的远端备份文件名，用于去重避免重复恢复。
  final String? lastSyncedFileName;

  /// 最近一次因缺密码/密码不匹配而跳过并已提示过的远端加密文件名，避免反复弹窗。
  final String? lastEncryptedNotifiedFileName;

  /// 最近一次自动同步执行摘要。
  final BackupAutoSyncStatus? lastAutoSyncStatus;

  const BackupSettingsData({
    this.connection,
    this.credentials = const WebDavCredentials(username: '', password: ''),
    this.webDavEnabled = false,
    this.encrypted = true,
    this.rememberedPassword,
    this.schedule = const BackupSchedule(),
    this.retentionLimit = 0,
    this.lastAutoBackupAt,
    this.selectedCategories = defaultCategories,
    this.autoAllowUnencryptedSensitive = false,
    this.autoSync = const BackupAutoSyncConfig(),
    this.deviceId,
    this.uploadedFileNames = const [],
    this.lastSyncedFileName,
    this.lastEncryptedNotifiedFileName,
    this.lastAutoSyncStatus,
  });

  /// 定时备份实际会上传的分类：遵循持久化勾选；未加密且尚未确认明文风险时
  /// 跳过敏感分类（兼容升级前已开启未加密定时的老用户）。
  Set<BackupCategory> get effectiveAutoCategories => {
    for (final category in selectedCategories)
      if (encrypted || autoAllowUnencryptedSensitive || !category.isSensitive)
        category,
  };

  /// 勾选含敏感分类、未加密且本机尚未确认允许明文定时上传。
  bool get hasUnconfirmedAutoSensitive =>
      !encrypted &&
      !autoAllowUnencryptedSensitive &&
      selectedCategories.any((category) => category.isSensitive);
}

/// backup_* is local-only user configuration, not business cache.
/// Credentials use the app-private prefs-backed credential store and remain
/// excluded from the portable backup whitelist.
class BackupSettings {
  static const configKey = 'backup_webdav_config_v1';
  static const enabledKey = 'backup_webdav_enabled';
  static const encryptionKey = 'backup_encryption_enabled';
  static const scheduleEnabledKey = 'backup_auto_enabled';
  static const scheduleValueKey = 'backup_auto_interval_value';
  static const scheduleUnitKey = 'backup_auto_interval_unit';
  static const lastAutoBackupKey = 'backup_auto_last_at';
  static const retentionLimitKey = 'backup_webdav_retention_limit';
  static const selectedCategoriesKey = 'backup_selected_categories_v1';
  static const autoAllowUnencryptedSensitiveKey =
      'backup_auto_allow_unencrypted_sensitive';
  static const autoSyncEnabledKey = 'backup_auto_sync_enabled';
  static const autoSyncWindowMinutesKey = 'backup_auto_sync_window_minutes';
  static const deviceIdKey = 'backup_device_id_v1';
  static const uploadedFileNamesKey = 'backup_webdav_uploaded_names_v1';
  static const lastSyncedFileNameKey = 'backup_auto_sync_last_file_v1';
  static const lastEncryptedNotifiedFileNameKey =
      'backup_auto_sync_encrypted_notified_v1';
  static const lastAutoSyncStatusKey = 'backup_auto_sync_status_v1';
  static const _maxUploadedFileNames = 50;
  final BackupPreferences _preferences;
  final SecureCredentialStore _secrets;

  // 备份页与自动同步共用这个实例。写入开始即淘汰旧任务，写入期间不取快照；
  // 即使开关很快切回原值也不能复用旧任务。设备 ID、同步结果等不是配置变更。
  int _autoSyncRevision = 0;
  int _pendingConfigWrites = 0;
  int? get autoSyncRevision =>
      _pendingConfigWrites == 0 ? _autoSyncRevision : null;

  Future<void> _changeSyncConfig(Future<void> Function() write) async {
    ++_autoSyncRevision;
    ++_pendingConfigWrites;
    try {
      await write();
    } finally {
      --_pendingConfigWrites;
    }
  }

  /// 本次运行内确认过的密码。未勾选「记住密码」时不落盘，只在内存里供
  /// 定时备份复用。
  String? _sessionPassword;
  String? get sessionPassword => _sessionPassword;

  BackupSettings({
    BackupPreferences? preferences,
    SecureCredentialStore? secrets,
  }) : _preferences = preferences ?? SharedBackupPreferences(),
       _secrets = secrets ?? SecureCredentialStore();

  Future<BackupSettingsData> load() async {
    final prefs = await _preferences.readAll();
    final raw = prefs[configKey];
    WebDavConfig? config;
    if (raw is String) {
      final data = jsonDecode(raw);
      if (data is Map<String, dynamic> && data['server'] is String) {
        final server = data['server'];
        final directory = data['directory'];
        config = WebDavConfig(
          serverUrl: server is String ? server : '',
          directory: directory is String ? directory : '',
          allowHttp: data['allowHttp'] == true,
        );
      }
    }
    var credentials = const WebDavCredentials(username: '', password: '');
    final secret = await _secrets.readWebDavCredentials();
    if (secret != null && config != null) {
      final data = jsonDecode(secret);
      // Bind credentials to the server address. Even an interrupted config
      // save cannot pair a previous password with a different destination.
      if (data is Map<String, dynamic> &&
          data['server'] == config.server.toString()) {
        final username = data['username'];
        final password = data['password'];
        credentials = WebDavCredentials(
          username: username is String ? username : '',
          password: password is String ? password : '',
        );
      }
    }
    // 写过的开关值说了算；从没动过时，已保存过服务器的老配置视为开启，
    // 全新用户（没有配置）才是关闭。
    final rawEnabled = prefs[enabledKey];
    final rawValue = prefs[scheduleValueKey];
    final rawLast = prefs[lastAutoBackupKey];
    final rawLimit = prefs[retentionLimitKey];
    // 单位不再被当前版本认识时，数值也一并回到默认，避免出现「10 天」这类
    // 从已删除单位直接换算出来的怪间隔。
    final unit = BackupSchedule.tryFromName(prefs[scheduleUnitKey]);
    final rawAutoSyncWindow = prefs[autoSyncWindowMinutesKey];
    final rawDeviceId = prefs[deviceIdKey];
    final rawLastSynced = prefs[lastSyncedFileNameKey];
    final rawEncryptedNotified = prefs[lastEncryptedNotifiedFileNameKey];
    BackupAutoSyncStatus? lastAutoSyncStatus;
    final rawStatus = prefs[lastAutoSyncStatusKey];
    if (rawStatus is String && rawStatus.isNotEmpty) {
      try {
        lastAutoSyncStatus = BackupAutoSyncStatus.fromJson(
          jsonDecode(rawStatus),
        );
      } catch (error, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'backup.auto_sync.status.parse',
          ),
        );
      }
    }
    return BackupSettingsData(
      connection: config,
      credentials: credentials,
      webDavEnabled: rawEnabled is bool ? rawEnabled : config != null,
      encrypted: prefs[encryptionKey] != false,
      retentionLimit: rawLimit is int && rawLimit > 0 ? rawLimit : 0,
      rememberedPassword: await _secrets.readBackupPassword(),
      schedule: BackupSchedule(
        enabled: prefs[scheduleEnabledKey] == true,
        value: unit == null || rawValue is! int
            ? BackupSchedule.defaultValue
            : BackupSchedule.clampValue(rawValue),
        unit: unit ?? BackupIntervalUnit.days,
      ),
      lastAutoBackupAt: rawLast is int
          ? DateTime.fromMillisecondsSinceEpoch(rawLast)
          : null,
      selectedCategories: _parseSelectedCategories(
        prefs[selectedCategoriesKey],
      ),
      autoAllowUnencryptedSensitive:
          prefs[autoAllowUnencryptedSensitiveKey] == true,
      autoSync: BackupAutoSyncConfig(
        enabled: prefs[autoSyncEnabledKey] == true,
        windowMinutes: rawAutoSyncWindow is int
            ? BackupAutoSyncConfig.clampWindowMinutes(rawAutoSyncWindow)
            : BackupAutoSyncConfig.defaultWindowMinutes,
      ),
      deviceId: rawDeviceId is String && rawDeviceId.isNotEmpty
          ? rawDeviceId
          : null,
      uploadedFileNames: _parseStringList(prefs[uploadedFileNamesKey]),
      lastSyncedFileName: rawLastSynced is String && rawLastSynced.isNotEmpty
          ? rawLastSynced
          : null,
      lastEncryptedNotifiedFileName:
          rawEncryptedNotified is String && rawEncryptedNotified.isNotEmpty
          ? rawEncryptedNotified
          : null,
      lastAutoSyncStatus: lastAutoSyncStatus,
    );
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return const [];
    return List.unmodifiable(
      raw.whereType<String>().where((item) => item.isNotEmpty),
    );
  }

  /// 未保存过或值损坏（非列表）时默认全选；显式保存空列表时返回空集合；
  /// 忽略未知枚举名以兼容版本切换。
  static Set<BackupCategory> _parseSelectedCategories(Object? raw) {
    if (raw is! List) return BackupCategory.values.toSet();
    final byName = {
      for (final category in BackupCategory.values) category.name: category,
    };
    return {
      for (final item in raw)
        if (item is String) ?byName[item],
    };
  }

  /// 保存连接设置。凭据写在服务器地址之前：中途失败时，地址一变就认不出旧
  /// 密码（见 [load] 的绑定规则），不会出现密码配上新服务器的情况。
  Future<void> saveConnection(
    WebDavConfig config,
    WebDavCredentials credentials,
  ) => _changeSyncConfig(() async {
    if (credentials.username.contains(':') ||
        credentials.username.contains(RegExp(r'[\r\n]'))) {
      throw const WebDavException(WebDavErrorCode.invalidConfiguration);
    }
    await _secrets.writeWebDavCredentials(
      jsonEncode({
        'server': config.server.toString(),
        'username': credentials.username,
        'password': credentials.password,
      }),
    );
    await _preferences.write(
      configKey,
      jsonEncode({
        'server': config.server.toString(),
        'directory': config.directory,
        'allowHttp': config.allowHttp,
      }),
    );
    await _preferences.write(enabledKey, true);
  });

  Future<void> saveEnabled(bool enabled) =>
      _changeSyncConfig(() => _preferences.write(enabledKey, enabled));

  /// 清除连接设置：地址、账号密码，以及指向它的定时备份与上次运行时刻。
  /// 先删凭据再删地址：中途失败最坏只剩一个没有密码的地址，重填即可。
  ///
  /// 总开关显式写回开启：清空后停在「未设置服务器」的配置流程里（页面不用跳回
  /// 收起状态），也避免显式值缺失时按「没有配置」推断成关闭。
  Future<void> clearConnection() => _changeSyncConfig(() async {
    await _secrets.writeWebDavCredentials(null);
    final prefs = await _preferences.readAll();
    for (final key in [
      configKey,
      scheduleEnabledKey,
      lastAutoBackupKey,
      autoSyncEnabledKey,
      uploadedFileNamesKey,
      lastSyncedFileNameKey,
      lastEncryptedNotifiedFileNameKey,
      lastAutoSyncStatusKey,
    ]) {
      if (prefs.containsKey(key)) await _preferences.remove(key);
    }
    await _preferences.write(enabledKey, true);
  });

  Future<void> saveEncryption({
    required bool encrypted,
    required bool remember,
    required String password,
  }) => _changeSyncConfig(() async {
    _sessionPassword = password.isEmpty ? null : password;
    await _secrets.writeBackupPassword(remember ? password : null);
    await _preferences.write(encryptionKey, encrypted);
  });

  Future<void> saveRetentionLimit(int limit) async {
    RangeError.checkNotNegative(limit, 'limit');
    await _writeDurable(
      retentionLimitKey,
      limit,
      sourcePrefix: 'backup.retention',
    );
  }

  /// 保存已选备份分类（显式白名单，按枚举顺序持久化，未来新增分类不自动勾选）。
  Future<void> saveSelectedCategories(Set<BackupCategory> categories) =>
      _changeSyncConfig(
        () => _writeDurable(selectedCategoriesKey, [
          for (final category in BackupCategory.values)
            if (categories.contains(category)) category.name,
        ], sourcePrefix: 'backup.categories'),
      );

  /// 保存「本机允许定时备份未加密上传敏感分类」的确认状态。
  Future<void> saveAutoAllowUnencryptedSensitive(bool allow) => _writeDurable(
    autoAllowUnencryptedSensitiveKey,
    allow,
    sourcePrefix: 'backup.auto_sensitive',
  );

  Future<void> _writeDurable(
    String key,
    Object value, {
    required String sourcePrefix,
  }) async {
    try {
      await _preferences.write(key, value);
    } catch (error, stack) {
      if (_preferences case final SharedBackupPreferences prefs) {
        try {
          await prefs.reloadFromDisk();
        } catch (reloadError, reloadStack) {
          unawaited(
            AppLogger.instance.recordWarning(
              reloadError,
              stackTrace: reloadStack,
              source: '$sourcePrefix.reload',
            ),
          );
        }
      }
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: '$sourcePrefix.save',
        ),
      );
      rethrow;
    }
  }

  Future<void> saveSchedule(BackupSchedule schedule) async {
    await _preferences.write(
      scheduleValueKey,
      BackupSchedule.clampValue(schedule.value),
    );
    await _preferences.write(scheduleUnitKey, schedule.unit.name);
    await _preferences.write(scheduleEnabledKey, schedule.enabled);
  }

  /// 记下最近一次成功的定时备份时刻，跨进程重启后据此判断是否已到期。
  Future<void> markAutoBackup(DateTime at) =>
      _preferences.write(lastAutoBackupKey, at.millisecondsSinceEpoch);

  /// 保存自动同步开关与时间窗口。
  Future<void> saveAutoSync(BackupAutoSyncConfig config) =>
      _changeSyncConfig(() async {
        await _writeDurable(
          autoSyncWindowMinutesKey,
          BackupAutoSyncConfig.clampWindowMinutes(config.windowMinutes),
          sourcePrefix: 'backup.auto_sync.window',
        );
        await _writeDurable(
          autoSyncEnabledKey,
          config.enabled,
          sourcePrefix: 'backup.auto_sync.enabled',
        );
      });

  /// 确保本机存在持久化设备 ID（仅本机存储，不随备份迁移）。
  Future<String> ensureDeviceId() async {
    final prefs = await _preferences.readAll();
    final existing = prefs[deviceIdKey];
    if (existing is String && existing.isNotEmpty) return existing;
    final random = Random.secure();
    final id = List<String>.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _preferences.write(deviceIdKey, id);
    return id;
  }

  /// 记录本机已上传到 WebDAV 的备份文件名，保持有界环形表。
  Future<void> recordUploadedFileName(String name) async {
    if (name.isEmpty) return;
    final prefs = await _preferences.readAll();
    final current = _parseStringList(prefs[uploadedFileNamesKey]);
    final next = <String>[
      name,
      for (final item in current)
        if (item != name) item,
    ];
    final trimmed = next.length > _maxUploadedFileNames
        ? next.sublist(0, _maxUploadedFileNames)
        : next;
    await _preferences.write(uploadedFileNamesKey, trimmed);
  }

  Future<void> recordLastSyncedFileName(String name) =>
      _preferences.write(lastSyncedFileNameKey, name);

  Future<void> recordEncryptedNotifiedFileName(String name) =>
      _preferences.write(lastEncryptedNotifiedFileNameKey, name);

  Future<void> recordAutoSyncStatus(BackupAutoSyncStatus status) =>
      _preferences.write(lastAutoSyncStatusKey, jsonEncode(status.toJson()));

  /// 可用的备份密码：已持久化的优先，其次是本次运行内输入过的。
  Future<String?> activePassword() async =>
      (await _secrets.readBackupPassword()) ?? _sessionPassword;
}
