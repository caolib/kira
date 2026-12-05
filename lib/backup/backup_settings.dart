import 'dart:async';
import 'dart:convert';

import '../models/secure_credential_store.dart';
import '../utils/app_logger.dart';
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
  final BackupPreferences _preferences;
  final SecureCredentialStore _secrets;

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
  ) async {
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
    await saveEnabled(true);
  }

  Future<void> saveEnabled(bool enabled) =>
      _preferences.write(enabledKey, enabled);

  /// 清除连接设置：地址、账号密码，以及指向它的定时备份与上次运行时刻。
  /// 先删凭据再删地址：中途失败最坏只剩一个没有密码的地址，重填即可。
  ///
  /// 总开关显式写回开启：清空后停在「未设置服务器」的配置流程里（页面不用跳回
  /// 收起状态），也避免显式值缺失时按「没有配置」推断成关闭。
  Future<void> clearConnection() async {
    await _secrets.writeWebDavCredentials(null);
    final prefs = await _preferences.readAll();
    for (final key in [configKey, scheduleEnabledKey, lastAutoBackupKey]) {
      if (prefs.containsKey(key)) await _preferences.remove(key);
    }
    await _preferences.write(enabledKey, true);
  }

  Future<void> saveEncryption({
    required bool encrypted,
    required bool remember,
    required String password,
  }) async {
    _sessionPassword = password.isEmpty ? null : password;
    await _secrets.writeBackupPassword(remember ? password : null);
    await _preferences.write(encryptionKey, encrypted);
  }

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
      _writeDurable(selectedCategoriesKey, [
        for (final category in BackupCategory.values)
          if (categories.contains(category)) category.name,
      ], sourcePrefix: 'backup.categories');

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

  /// 可用的备份密码：已持久化的优先，其次是本次运行内输入过的。
  Future<String?> activePassword() async =>
      (await _secrets.readBackupPassword()) ?? _sessionPassword;
}
