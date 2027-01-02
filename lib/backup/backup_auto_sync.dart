import 'dart:async';

import 'package:flutter/foundation.dart';

import '../utils/app_logger.dart';
import '../utils/settings_backup.dart';
import 'backup_auto_sync_config.dart';
import 'backup_codec.dart';
import 'backup_controller.dart';
import 'backup_settings.dart';
import 'webdav_config.dart';

enum BackupAutoSyncEventKind {
  restored,
  skippedEncryptedNoPassword,
  skippedEncryptedWrongPassword,
  failed,
}

class BackupAutoSyncEvent {
  final BackupAutoSyncEventKind kind;
  final String? fileName;
  final DateTime? backupTime;
  final Object? error;

  const BackupAutoSyncEvent({
    required this.kind,
    this.fileName,
    this.backupTime,
    this.error,
  });
}

/// 冷启动与切回前台时自动检查 WebDAV 最新备份：若上传时间在用户设定的最近时间窗口内，
/// 且非本机上传、尚未同步过，则按本机已选「备份内容」静默恢复并通知界面。
class BackupAutoSyncService extends ChangeNotifier {
  static const defaultResumeCooldown = Duration(seconds: 60);

  /// 允许跨设备间少量时钟偏移（上传端比本机快最多 5 分钟）。
  static const _maxFutureClockSkew = Duration(minutes: 5);

  final BackupSettings settings;
  final BackupController controller;
  final DateTime Function() now;
  final Duration resumeCooldown;

  final _listeners = <void Function(BackupAutoSyncEvent)>[];

  bool _checking = false;
  bool _syncing = false;
  bool _disposed = false;
  DateTime? _lastCheckAt;

  BackupAutoSyncService({
    required this.settings,
    required this.controller,
    DateTime Function()? now,
    this.resumeCooldown = defaultResumeCooldown,
    void Function(BackupAutoSyncEvent event)? onEvent,
  }) : now = now ?? DateTime.now {
    if (onEvent != null) _listeners.add(onEvent);
  }

  bool get checking => _checking;

  /// 仅涵盖实际下载到恢复结束；后台列目录、检查时间窗和去重不提示。
  bool get syncing => _syncing;

  void addEventListener(void Function(BackupAutoSyncEvent event) listener) {
    _listeners.add(listener);
  }

  void removeEventListener(void Function(BackupAutoSyncEvent event) listener) {
    _listeners.remove(listener);
  }

  void _emit(BackupAutoSyncEvent event) {
    if (_disposed) return;
    for (final listener in List.of(_listeners)) {
      listener(event);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// 检查一次 WebDAV 最新备份并在满足条件时静默恢复。
  /// [force] 为 true 时跳过切回前台冷却（用于冷启动与主动验证）。
  Future<void> checkNow({bool force = false}) async {
    final revision = settings.autoSyncRevision;
    if (_disposed || _checking || revision == null) return;
    bool isCurrent() => !_disposed && settings.autoSyncRevision == revision;

    final BackupSettingsData data;
    try {
      data = await settings.load();
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'backup.auto_sync.load',
        ),
      );
      return;
    }
    if (!isCurrent() || _checking) return;
    final config = data.connection;
    if (!data.webDavEnabled ||
        !data.autoSync.enabled ||
        config == null ||
        data.selectedCategories.isEmpty) {
      return;
    }
    final moment = now();
    if (!force &&
        _lastCheckAt != null &&
        moment.difference(_lastCheckAt!) < resumeCooldown) {
      return;
    }
    if (controller.busy) return;

    _checking = true;
    _lastCheckAt = moment;
    _notify();
    try {
      final deviceId = data.deviceId ?? await settings.ensureDeviceId();
      if (!isCurrent()) return;
      final entries = await controller.list(config, data.credentials);
      if (!isCurrent()) return;
      final latest = _pickLatestEntry(entries);
      if (latest == null) {
        await _recordStatus(
          BackupAutoSyncStatus(
            at: now(),
            outcome: BackupAutoSyncOutcome.upToDate,
          ),
        );
        return;
      }

      final uploadedAt = _entryTime(latest);
      if (uploadedAt == null) return;
      final age = now().toUtc().difference(uploadedAt.toUtc());
      if (age > data.autoSync.window || age < -_maxFutureClockSkew) {
        await _recordStatus(
          BackupAutoSyncStatus(
            at: now(),
            outcome: BackupAutoSyncOutcome.upToDate,
            fileName: latest.name,
            backupTime: uploadedAt,
          ),
        );
        return;
      }

      // 列表阶段零下载判定：本机上传过或已同步过同一文件直接跳过。
      if (data.uploadedFileNames.contains(latest.name) ||
          data.lastSyncedFileName == latest.name) {
        await _recordStatus(
          BackupAutoSyncStatus(
            at: now(),
            outcome: BackupAutoSyncOutcome.upToDate,
            fileName: latest.name,
            backupTime: uploadedAt,
          ),
        );
        return;
      }

      String? password;
      if (latest.encrypted) {
        password = await settings.activePassword();
        if (!isCurrent()) return;
        if (password == null || password.isEmpty) {
          await _handleEncryptedSkipped(
            isCurrent: isCurrent,
            data: data,
            latest: latest,
            uploadedAt: uploadedAt,
            missingPassword: true,
          );
          return;
        }
      }

      if (!isCurrent() || controller.busy) return;
      _syncing = true;
      _notify();
      if (!isCurrent()) return;
      final bytes = await controller.download(config, data.credentials, latest);
      if (!isCurrent()) return;

      final encryptedPayload = BackupCodec.isEncrypted(bytes);
      if (encryptedPayload && (password == null || password.isEmpty)) {
        password = await settings.activePassword();
        if (!isCurrent()) return;
        if (password == null || password.isEmpty) {
          await _handleEncryptedSkipped(
            isCurrent: isCurrent,
            data: data,
            latest: latest,
            uploadedAt: uploadedAt,
            missingPassword: true,
          );
          return;
        }
      }

      final BackupDocument document;
      try {
        document = await controller.decode(
          bytes,
          password: encryptedPayload ? password : null,
        );
      } on SettingsBackupException catch (error) {
        if (!isCurrent()) return;
        if (error.code == SettingsBackupErrorCode.authenticationFailed) {
          await _handleEncryptedSkipped(
            isCurrent: isCurrent,
            data: data,
            latest: latest,
            uploadedAt: uploadedAt,
            missingPassword: false,
          );
          return;
        }
        rethrow;
      }
      if (!isCurrent()) return;

      // 二次校验文档内 device_id，避免环形表淘汰后误恢复本机旧上传。
      if (document.deviceId != null && document.deviceId == deviceId) {
        await settings.recordUploadedFileName(latest.name);
        if (!isCurrent()) return;
        await _recordStatus(
          BackupAutoSyncStatus(
            at: now(),
            outcome: BackupAutoSyncOutcome.upToDate,
            fileName: latest.name,
            backupTime: uploadedAt,
          ),
        );
        return;
      }

      final categories = document.categories.intersection(
        data.selectedCategories,
      );
      if (categories.isNotEmpty) {
        await controller.restore(document, categories, canStart: isCurrent);
        if (!isCurrent()) return;
      }
      await settings.recordLastSyncedFileName(latest.name);
      if (!isCurrent()) return;
      await _recordStatus(
        BackupAutoSyncStatus(
          at: now(),
          outcome: categories.isEmpty
              ? BackupAutoSyncOutcome.upToDate
              : BackupAutoSyncOutcome.restored,
          fileName: latest.name,
          backupTime: uploadedAt,
        ),
      );
      if (!isCurrent() || categories.isEmpty) return;
      _emit(
        BackupAutoSyncEvent(
          kind: BackupAutoSyncEventKind.restored,
          fileName: latest.name,
          backupTime: uploadedAt,
        ),
      );
    } catch (error, stack) {
      if (error is SettingsBackupException &&
          (error.code == SettingsBackupErrorCode.busy ||
              error.code == SettingsBackupErrorCode.cancelled)) {
        return;
      }
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'backup.auto_sync',
        ),
      );
      if (!isCurrent()) return;
      await _recordStatus(
        BackupAutoSyncStatus(at: now(), outcome: BackupAutoSyncOutcome.failed),
      );
      if (!isCurrent()) return;
      _emit(
        BackupAutoSyncEvent(kind: BackupAutoSyncEventKind.failed, error: error),
      );
    } finally {
      if (!isCurrent()) _lastCheckAt = null;
      _syncing = false;
      _checking = false;
      _notify();
    }
  }

  Future<void> _handleEncryptedSkipped({
    required bool Function() isCurrent,
    required BackupSettingsData data,
    required WebDavBackupEntry latest,
    required DateTime uploadedAt,
    required bool missingPassword,
  }) async {
    await _recordStatus(
      BackupAutoSyncStatus(
        at: now(),
        outcome: missingPassword
            ? BackupAutoSyncOutcome.skippedEncryptedNoPassword
            : BackupAutoSyncOutcome.skippedEncryptedWrongPassword,
        fileName: latest.name,
        backupTime: uploadedAt,
      ),
    );
    if (!isCurrent() || data.lastEncryptedNotifiedFileName == latest.name) {
      return;
    }
    await settings.recordEncryptedNotifiedFileName(latest.name);
    if (!isCurrent()) return;
    _emit(
      BackupAutoSyncEvent(
        kind: missingPassword
            ? BackupAutoSyncEventKind.skippedEncryptedNoPassword
            : BackupAutoSyncEventKind.skippedEncryptedWrongPassword,
        fileName: latest.name,
        backupTime: uploadedAt,
      ),
    );
  }

  Future<void> _recordStatus(BackupAutoSyncStatus status) async {
    try {
      await settings.recordAutoSyncStatus(status);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'backup.auto_sync.status.save',
        ),
      );
    }
  }

  static DateTime? _entryTime(WebDavBackupEntry entry) =>
      entry.generatedAt ?? entry.modified;

  static WebDavBackupEntry? _pickLatestEntry(List<WebDavBackupEntry> entries) {
    if (entries.isEmpty) return null;
    WebDavBackupEntry? best;
    DateTime? bestTime;
    for (final entry in entries) {
      final time = _entryTime(entry);
      if (best == null) {
        best = entry;
        bestTime = time;
        continue;
      }
      if (time != null && (bestTime == null || time.isAfter(bestTime))) {
        best = entry;
        bestTime = time;
      }
    }
    return best;
  }

  @override
  void dispose() {
    _disposed = true;
    _listeners.clear();
    super.dispose();
  }
}
