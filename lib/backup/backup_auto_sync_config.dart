/// WebDAV 启动/切回前台自动同步最近配置变化的本地配置。
class BackupAutoSyncConfig {
  static const defaultWindowMinutes = 30;
  static const minWindowMinutes = 1;
  static const maxWindowMinutes = 10080; // 7 天

  /// 常用时间窗口预设（分钟）：15 分钟 / 30 分钟 / 1 小时 / 6 小时 / 24 小时。
  static const presetMinutes = <int>[15, 30, 60, 360, 1440];

  final bool enabled;
  final int windowMinutes;

  const BackupAutoSyncConfig({
    this.enabled = false,
    this.windowMinutes = defaultWindowMinutes,
  });

  Duration get window => Duration(minutes: clampWindowMinutes(windowMinutes));

  static int clampWindowMinutes(int value) =>
      value.clamp(minWindowMinutes, maxWindowMinutes);

  BackupAutoSyncConfig copyWith({bool? enabled, int? windowMinutes}) =>
      BackupAutoSyncConfig(
        enabled: enabled ?? this.enabled,
        windowMinutes: windowMinutes == null
            ? this.windowMinutes
            : clampWindowMinutes(windowMinutes),
      );

  @override
  bool operator ==(Object other) =>
      other is BackupAutoSyncConfig &&
      other.enabled == enabled &&
      other.windowMinutes == windowMinutes;

  @override
  int get hashCode => Object.hash(enabled, windowMinutes);
}

enum BackupAutoSyncOutcome {
  restored,
  upToDate,
  skippedEncryptedNoPassword,
  skippedEncryptedWrongPassword,
  failed,
}

/// 最近一次自动同步执行摘要（仅存本机偏好，供备份页展示状态）。
class BackupAutoSyncStatus {
  final DateTime at;
  final BackupAutoSyncOutcome outcome;
  final String? fileName;
  final DateTime? backupTime;

  const BackupAutoSyncStatus({
    required this.at,
    required this.outcome,
    this.fileName,
    this.backupTime,
  });

  Map<String, Object?> toJson() => {
    'at': at.toUtc().millisecondsSinceEpoch,
    'outcome': outcome.name,
    if (fileName != null) 'fileName': fileName,
    if (backupTime != null)
      'backupTime': backupTime!.toUtc().millisecondsSinceEpoch,
  };

  static BackupAutoSyncStatus? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final atMs = raw['at'];
    final outcomeName = raw['outcome'];
    if (atMs is! int || outcomeName is! String) return null;
    final outcome = BackupAutoSyncOutcome.values
        .where((item) => item.name == outcomeName)
        .firstOrNull;
    if (outcome == null) return null;
    final fileName = raw['fileName'];
    final backupTimeMs = raw['backupTime'];
    return BackupAutoSyncStatus(
      at: DateTime.fromMillisecondsSinceEpoch(atMs, isUtc: true),
      outcome: outcome,
      fileName: fileName is String && fileName.isNotEmpty ? fileName : null,
      backupTime: backupTimeMs is int
          ? DateTime.fromMillisecondsSinceEpoch(backupTimeMs, isUtc: true)
          : null,
    );
  }
}
