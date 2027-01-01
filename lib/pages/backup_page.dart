import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/backup_auto_sync.dart';
import '../backup/backup_auto_sync_config.dart';
import '../backup/backup_category.dart';
import '../backup/backup_codec.dart';
import '../backup/backup_controller.dart';
import '../backup/backup_document.dart';
import '../backup/backup_error.dart';
import '../backup/backup_schedule.dart';
import '../backup/backup_scheduler.dart';
import '../backup/backup_settings.dart';
import '../backup/webdav_config.dart';
import '../l10n/app_localizations.dart';
import '../providers/backup_providers.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/setting_search_target.dart';
import 'backup/backup_content_controls.dart';
import 'backup/backup_labels.dart';
import 'backup/backup_password_dialog.dart';
import 'backup/backup_preview_dialog.dart';
import 'backup/backup_restore_dialog.dart';
import 'backup/webdav_connection_dialog.dart';
import 'backup/webdav_panel.dart';

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  late final BackupController _controller;
  late final BackupScheduler _scheduler;
  late final BackupAutoSyncService _autoSyncService;
  late final BackupSettings _settings;

  /// 持久化备份内容勾选，首次或未保存过时默认全选；手动、定时与自动同步共用。
  final _selected = BackupCategory.values.toSet();
  Map<BackupCategory, int>? _sizes;
  BackupSchedule _schedule = const BackupSchedule();
  BackupAutoSyncConfig _autoSync = const BackupAutoSyncConfig();
  BackupAutoSyncStatus? _lastAutoSyncStatus;
  int _retentionLimit = 0;
  WebDavConfig? _config;
  WebDavCredentials _credentials = const WebDavCredentials(
    username: '',
    password: '',
  );
  List<WebDavBackupEntry> _entries = [];
  String _password = '';
  bool _remember = false;
  bool _encrypted = true;
  bool _autoAllowUnencryptedSensitive = false;
  bool _webDav = true;
  bool _webDavEnabled = false;
  bool _working = true;
  bool _listed = false;
  bool _searchTargetHandled = false;
  String? _searchTarget;
  CancelToken? _listingCancel;
  int _listGeneration = 0;
  Object? _loadError;
  String? _listError;
  Future<void> _selectionWriteChain = Future<void>.value();
  int _selectionRevision = 0;

  bool get _listing => _listingCancel != null;

  void _cancelListing() {
    _listGeneration++;
    _listingCancel?.cancel();
    _listingCancel = null;
  }

  @override
  void initState() {
    super.initState();
    _controller = ref.read(backupControllerProvider)..addListener(_onChanged);
    _scheduler = ref.read(backupSchedulerProvider);
    _autoSyncService = ref.read(backupAutoSyncProvider)
      ..addListener(_onAutoSyncChanged);
    _settings = ref.read(backupSettingsProvider);
    unawaited(_loadSettings());
    unawaited(_loadSizes());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_searchTargetHandled) return;
    _searchTargetHandled = true;
    _searchTarget = SettingSearchScope.targetOf(context);
    const localTargets = {
      'backup.backupLocal',
      'backup.backupSaveLocal',
      'backup.backupImportLocal',
    };
    if (localTargets.contains(_searchTarget)) {
      _webDav = false;
    }
  }

  @override
  void dispose() {
    _listingCancel?.cancel();
    _autoSyncService.removeListener(_onAutoSyncChanged);
    _controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onAutoSyncChanged() {
    if (!mounted || _autoSyncService.checking) return;
    unawaited(_reloadAutoSyncStatus());
  }

  Future<void> _reloadAutoSyncStatus() async {
    try {
      final data = await _settings.load();
      if (!mounted) return;
      setState(() => _lastAutoSyncStatus = data.lastAutoSyncStatus);
      if (data.lastAutoSyncStatus?.outcome == BackupAutoSyncOutcome.restored) {
        unawaited(_loadSizes());
      }
    } catch (error, stack) {
      _recordFailure(error, stack);
    }
  }

  /// 定时备份也在跑同一个控制器，此时页面上的按钮一并禁用、显示其进度。
  bool get _busy => _working || _controller.busy;

  /// 加密开启时，定时备份必须有可用密码（记住的或本次运行内输入的）。
  bool get _passwordReady =>
      !_encrypted || _password.isNotEmpty || _settings.sessionPassword != null;

  /// 开启定时备份的前置条件：至少勾选一个分类，且加密开启时有可用密码。
  bool get _scheduleReady => _selected.isNotEmpty && _passwordReady;

  /// 开启自动同步的前置条件：至少勾选一个分类。
  bool get _autoSyncReady => _selected.isNotEmpty;

  /// 与 [BackupSettingsData.effectiveAutoCategories] 保持一致，判断定时备份
  /// 实际可上传的分类是否为空。
  Set<BackupCategory> get _effectiveAutoCategories => {
    for (final category in _selected)
      if (_encrypted || _autoAllowUnencryptedSensitive || !category.isSensitive)
        category,
  };

  /// 升级前已开启「未加密 + 定时备份」但尚未确认明文敏感项时展示确认入口。
  bool get _hasUnconfirmedAutoSensitive =>
      _webDavEnabled &&
      _schedule.enabled &&
      !_encrypted &&
      !_autoAllowUnencryptedSensitive &&
      _selected.any((category) => category.isSensitive);

  String? _scheduleHint(AppLocalizations l10n) {
    if (_schedule.enabled) {
      if (_selected.isEmpty) return l10n.backupScheduleEmptyHint;
      return null;
    }
    if (_selected.isEmpty) return l10n.backupScheduleCategoryRequired;
    if (_encrypted && !_passwordReady) {
      return l10n.backupSchedulePasswordRequired;
    }
    return null;
  }

  String? _autoSyncHint(AppLocalizations l10n) {
    if (_selected.isEmpty) return l10n.backupScheduleCategoryRequired;
    return null;
  }

  Future<void> _loadSettings() async {
    setState(() {
      _working = true;
      _loadError = null;
    });
    var shouldRefresh = false;
    try {
      final data = await _settings.load();
      if (!mounted) return;
      _config = data.connection;
      _credentials = data.credentials;
      _webDavEnabled = data.webDavEnabled;
      _encrypted = data.encrypted;
      _password = data.rememberedPassword ?? '';
      _remember = data.rememberedPassword != null;
      _schedule = data.schedule;
      _autoSync = data.autoSync;
      _lastAutoSyncStatus = data.lastAutoSyncStatus;
      _retentionLimit = data.retentionLimit;
      _selected
        ..clear()
        ..addAll(data.selectedCategories);
      _autoAllowUnencryptedSensitive = data.autoAllowUnencryptedSensitive;
      // 加密设置并入 WebDAV 设置区；WebDAV 关闭时该区域不展示，
      // 从设置搜索进入时落到同样展示加密设置的本地页签。
      if (!data.webDavEnabled &&
          (_searchTarget == 'backup.backupEncryption' ||
              _searchTarget == 'backup.backupPassword')) {
        _webDav = false;
      }
      shouldRefresh = _webDav && _webDavEnabled && _config != null && !_listing;
    } catch (error) {
      _loadError = error;
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (shouldRefresh && mounted) {
      unawaited(_refreshRemote());
    }
  }

  /// Sizes are a preview: a failure only leaves the list without them, the
  /// export path reports the real error.
  Future<void> _loadSizes() async {
    try {
      final summaries = await _controller.measureCategories();
      if (!mounted) return;
      setState(() {
        _sizes = {
          for (final entry in summaries.entries)
            entry.key: entry.value.rawBytes,
        };
      });
    } catch (error) {
      // Leave [_sizes] unset; the list simply shows no sizes.
      _recordFailure(error);
    }
  }

  /// The toast is transient, so record the failing code as well — otherwise an
  /// unreproducible failure leaves nothing to look at. Only backup exceptions
  /// are recorded: they carry a code and never any payload.
  void _recordFailure(Object error, [StackTrace? stack]) {
    if (error is! SettingsBackupException && error is! WebDavException) return;
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: error is WebDavException ? 'backup.webdav' : 'backup.page',
      ),
    );
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _working = true);
    try {
      await action();
    } catch (error, stack) {
      if (mounted) {
        showToast(
          context,
          backupErrorMessage(error, AppLocalizations.of(context)!),
          isError:
              error is! SettingsBackupException ||
              error.code != SettingsBackupErrorCode.cancelled,
        );
      }
      _recordFailure(error, stack);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _toast(String message) {
    if (mounted) showToast(context, message);
  }

  Future<bool> _editPassword() async {
    final choice = await showDialog<BackupPasswordChoice>(
      context: context,
      builder: (_) =>
          BackupPasswordDialog(initialPassword: _password, remember: _remember),
    );
    if (choice == null) return false;
    await _settings.saveEncryption(
      encrypted: _encrypted,
      remember: choice.remember,
      password: choice.password,
    );
    if (!mounted) return false;
    setState(() {
      _password = choice.password;
      _remember = choice.remember;
    });
    // 密码刚变得可用，之前因缺密码跳过的定时备份可以重新评估了。
    _scheduler.poke();
    return true;
  }

  Future<bool> _confirmAndSaveAutoSensitive() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      l10n.backupScheduleSensitiveWarningTitle,
      l10n.backupScheduleSensitiveWarning,
      l10n.backupAcceptRisk,
    );
    if (!confirmed || !mounted) return false;
    await _settings.saveAutoAllowUnencryptedSensitive(true);
    if (!mounted) return false;
    setState(() => _autoAllowUnencryptedSensitive = true);
    return true;
  }

  Future<void> _confirmUnencryptedSensitiveFromBanner() => _perform(() async {
    if (await _confirmAndSaveAutoSensitive()) {
      _scheduler.poke();
    }
  });

  Future<void> _updateSelected(Set<BackupCategory> next) async {
    if (_busy) return;
    final addsSensitive = next.any(
      (category) => category.isSensitive && !_selected.contains(category),
    );
    if (addsSensitive &&
        _webDavEnabled &&
        _schedule.enabled &&
        !_encrypted &&
        !_autoAllowUnencryptedSensitive) {
      var allowed = false;
      await _perform(() async {
        allowed = await _confirmAndSaveAutoSensitive();
      });
      if (!allowed || !mounted) return;
    }
    final wasEffectiveEmpty = _effectiveAutoCategories.isEmpty;
    final revision = ++_selectionRevision;
    setState(() {
      _selected
        ..clear()
        ..addAll(next);
    });
    final isEffectiveEmpty = _effectiveAutoCategories.isEmpty;
    final snapshot = Set<BackupCategory>.of(next);
    _selectionWriteChain = _selectionWriteChain.catchError((Object _) {}).then((
      _,
    ) async {
      try {
        await _settings.saveSelectedCategories(snapshot);
        if (wasEffectiveEmpty != isEffectiveEmpty) {
          _scheduler.poke();
        }
      } catch (error, stack) {
        _recordFailure(error, stack);
        if (!mounted) return;
        showToast(
          context,
          backupErrorMessage(error, AppLocalizations.of(context)!),
          isError: true,
        );
        if (revision == _selectionRevision) {
          try {
            final persisted = await _settings.load();
            if (!mounted || revision != _selectionRevision) return;
            setState(() {
              _selected
                ..clear()
                ..addAll(persisted.selectedCategories);
            });
          } catch (reloadError, reloadStack) {
            _recordFailure(reloadError, reloadStack);
          }
        }
      }
    });
    await _selectionWriteChain;
  }

  /// 不走 [_perform]：开关与间隔是逐键提交的，短暂置忙会让输入框失焦。
  Future<void> _updateSchedule(BackupSchedule schedule) async {
    final enabling = !_schedule.enabled && schedule.enabled;
    if (enabling &&
        _webDavEnabled &&
        !_encrypted &&
        !_autoAllowUnencryptedSensitive &&
        _selected.any((category) => category.isSensitive)) {
      var allowed = false;
      await _perform(() async {
        allowed = await _confirmAndSaveAutoSensitive();
      });
      if (!allowed || !mounted) return;
    }
    final previous = _schedule;
    setState(() => _schedule = schedule);
    try {
      await _settings.saveSchedule(schedule);
    } catch (error, stack) {
      if (mounted) {
        setState(() => _schedule = previous);
        showToast(
          context,
          backupErrorMessage(error, AppLocalizations.of(context)!),
          isError: true,
        );
      }
      _recordFailure(error, stack);
      return;
    }
    // 开关或间隔刚变过，立刻按新节奏复查一次到期情况。
    _scheduler.poke();
  }

  Future<void> _updateAutoSync(BackupAutoSyncConfig config) async {
    final previous = _autoSync;
    setState(() => _autoSync = config);
    try {
      await _settings.saveAutoSync(config);
      if (config.enabled) {
        await _settings.ensureDeviceId();
      }
    } catch (error, stack) {
      if (mounted) {
        setState(() => _autoSync = previous);
        showToast(
          context,
          backupErrorMessage(error, AppLocalizations.of(context)!),
          isError: true,
        );
      }
      _recordFailure(error, stack);
    }
  }

  Future<void> _configure() async {
    final choice = await showDialog<(WebDavConfig?, WebDavCredentials)>(
      context: context,
      builder: (_) =>
          WebDavConnectionDialog(config: _config, credentials: _credentials),
    );
    if (choice == null) return;
    final config = choice.$1;
    // 连接设置留空保存 = 清除：地址与账号密码一起删掉。
    if (config == null) {
      _cancelListing();
      await _settings.clearConnection();
      if (!mounted) return;
      setState(() {
        _config = null;
        _credentials = const WebDavCredentials(username: '', password: '');
        _autoSync = _autoSync.copyWith(enabled: false);
        _lastAutoSyncStatus = null;
        _entries = [];
        _listed = false;
        _listError = null;
      });
      _toast(AppLocalizations.of(context)!.backupWebDavCleared);
      _scheduler.poke();
      return;
    }
    _cancelListing();
    await _settings.saveConnection(config, choice.$2);
    if (!mounted) return;
    setState(() {
      _config = config;
      _credentials = choice.$2;
      _entries = [];
      _listed = false;
      _listError = null;
    });
    if (_webDavEnabled) {
      unawaited(_refreshRemote());
    }
  }

  Future<void> _toggleWebDav(bool value) async {
    if (value &&
        _schedule.enabled &&
        !_encrypted &&
        !_autoAllowUnencryptedSensitive &&
        _selected.any((category) => category.isSensitive)) {
      var allowed = false;
      await _perform(() async {
        allowed = await _confirmAndSaveAutoSensitive();
      });
      if (!allowed || !mounted) return;
    }
    setState(() => _webDavEnabled = value);
    try {
      await _settings.saveEnabled(value);
    } catch (error, stack) {
      if (!mounted) return;
      setState(() => _webDavEnabled = !value);
      showToast(
        context,
        backupErrorMessage(error, AppLocalizations.of(context)!),
        isError: true,
      );
      _recordFailure(error, stack);
      return;
    }
    // 关掉开关会取消已排期的定时器——没有这一步，关闭前武装的那一次仍会上传。
    if (value) {
      _scheduler.poke();
      if (_config != null) unawaited(_refreshRemote());
    } else {
      _cancelListing();
      _scheduler.suspend();
    }
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context)!.cancelButton),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: InkTheme.maybeOf(context)?.dangerButtonStyle,
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _export({required bool remote}) async {
    if (_encrypted && _password.isEmpty && !await _editPassword()) return;
    final deviceId = remote ? await _settings.ensureDeviceId() : null;
    final prepared = await _controller.prepare(
      Set.of(_selected),
      deviceId: deviceId,
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => BackupPreviewDialog(
        prepared: prepared,
        encrypted: _encrypted,
        actionLabel: remote ? l10n.backupUpload : l10n.backupSaveLocal,
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!_encrypted &&
        _selected.any((category) => category.isSensitive) &&
        !await _confirm(
          l10n.backupSensitiveWarningTitle,
          l10n.backupSensitiveWarning,
          l10n.backupAcceptRisk,
        )) {
      return;
    }
    final encoded = await _controller.encode(
      prepared,
      password: _encrypted ? _password : null,
    );
    if (!mounted) return;
    if (remote) {
      WebDavBackupEntry entry;
      try {
        entry = await _controller.upload(
          _config!,
          _credentials,
          encoded,
          retentionLimit: _retentionLimit,
        );
        await _settings.recordUploadedFileName(entry.name);
        _toast(l10n.backupUploaded);
      } on BackupRetentionException catch (failure) {
        entry = failure.entry;
        await _settings.recordUploadedFileName(entry.name);
        unawaited(
          AppLogger.instance.recordWarning(
            failure.error,
            stackTrace: failure.stackTrace,
            source: 'backup.webdav.retention',
          ),
        );
        if (!mounted) return;
        showToast(
          context,
          l10n.backupRetentionFailed(backupErrorMessage(failure.error, l10n)),
          isError: true,
        );
      }
      if (!mounted) return;
      setState(() => _entries = [entry, ..._entries]);
      unawaited(_refreshRemote());
    } else {
      final saved = await FilePicker.saveFile(
        fileName: BackupCodec.uniqueFileName(encoded.extension),
        bytes: encoded.bytes,
      );
      if (saved != null) _toast(l10n.backupSaved);
    }
  }

  Future<void> _importLocal() async {
    final file = await FilePicker.pickFile(
      dialogTitle: AppLocalizations.of(context)!.backupImportLocal,
    );
    if (file == null || !mounted) return;
    await _decodeAndRestore(await _controller.readLocal(file));
  }

  Future<bool> _decodeAndRestore(Uint8List bytes) async {
    var password = _password;
    BackupDocument? document;
    while (document == null) {
      if (!mounted) return false;
      if (BackupCodec.isEncrypted(bytes) && password.isEmpty) {
        final choice = await showDialog<BackupPasswordChoice>(
          context: context,
          builder: (_) => const BackupPasswordDialog(decrypting: true),
        );
        if (choice == null) return false;
        password = choice.password;
      }
      try {
        document = await _controller.decode(bytes, password: password);
      } on SettingsBackupException catch (error) {
        if (error.code != SettingsBackupErrorCode.authenticationFailed) rethrow;
        if (!mounted) return false;
        showToast(
          context,
          error.localizedMessage(AppLocalizations.of(context)!),
          isError: true,
        );
        password = '';
      }
    }
    if (!mounted) return false;
    if (document.categories.isEmpty) {
      throw const SettingsBackupException(SettingsBackupErrorCode.noCategories);
    }
    // Nothing is displayed or written before decryption, decompression and
    // full format validation have all completed.
    final categories = await showDialog<Set<BackupCategory>>(
      context: context,
      builder: (_) => BackupRestoreDialog(document: document!),
    );
    if (categories == null || !mounted) return false;
    await _controller.restore(document, categories);
    // The restored data replaces the local one, so the sizes changed too.
    await _loadSizes();
    if (mounted) _toast(AppLocalizations.of(context)!.backupRestored);
    return true;
  }

  /// 非阻塞拉取远端文件列表：仅在 WebDAV 列表区展示加载或错误态，不锁住整页。
  Future<void> _refreshRemote() async {
    final config = _config;
    if (config == null || !_webDavEnabled) return;
    _listingCancel?.cancel();
    final cancel = CancelToken();
    final generation = ++_listGeneration;
    setState(() {
      _listingCancel = cancel;
      _listError = null;
    });
    try {
      final entries = await _controller.list(
        config,
        _credentials,
        cancel: cancel,
      );
      if (!mounted || generation != _listGeneration || cancel.isCancelled) {
        return;
      }
      setState(() {
        _entries = entries;
        _listed = true;
        _listError = null;
      });
    } catch (error, stack) {
      if (cancel.isCancelled ||
          (error is SettingsBackupException &&
              error.code == SettingsBackupErrorCode.cancelled)) {
        return;
      }
      _recordFailure(error, stack);
      if (!mounted || generation != _listGeneration) return;
      setState(
        () => _listError = backupErrorMessage(
          error,
          AppLocalizations.of(context)!,
        ),
      );
    } finally {
      if (generation == _listGeneration) {
        _listingCancel = null;
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _deleteRemote(List<WebDavBackupEntry> entries) async {
    if (entries.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      l10n.backupDeleteTitle,
      entries.length == 1
          ? l10n.backupDeleteWarning(entries.single.name)
          : l10n.backupDeleteSelectedWarning(entries.length),
      l10n.deleteButton,
    );
    if (!confirmed || !mounted) return;
    _cancelListing();
    await _controller.deleteMany(
      _config!,
      _credentials,
      entries,
      onDeleted: (entry) {
        if (!mounted) return;
        setState(() => _entries.removeWhere((item) => item.name == entry.name));
      },
    );
    _toast(l10n.backupDeleted);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(backupControllerProvider);
    final l10n = AppLocalizations.of(context)!;
    final encryptionControls = BackupEncryptionControls(
      enabled: !_busy,
      encrypted: _encrypted,
      passwordSet: _password.isNotEmpty,
      passwordRemembered: _remember,
      onEncryptionChanged: (value) => _perform(() async {
        if (!value &&
            _webDavEnabled &&
            _schedule.enabled &&
            !_autoAllowUnencryptedSensitive &&
            _selected.any((c) => c.isSensitive)) {
          if (!await _confirmAndSaveAutoSensitive()) return;
        }
        await _settings.saveEncryption(
          encrypted: value,
          remember: _remember,
          password: _password,
        );
        if (mounted) setState(() => _encrypted = value);
        if (!value && _webDavEnabled && _schedule.enabled) {
          _scheduler.poke();
        }
      }),
      onPassword: () => _perform(() async {
        await _editPassword();
      }),
    );
    final contentControls = BackupContentControls(
      selected: _selected,
      sizes: _sizes,
      enabled: !_busy,
      onSelect: (category, selected) {
        final next = Set<BackupCategory>.of(_selected);
        if (selected) {
          next.add(category);
        } else {
          next.remove(category);
        }
        unawaited(_updateSelected(next));
      },
      onSelectAll: (value) => unawaited(
        _updateSelected(value ? BackupCategory.values.toSet() : {}),
      ),
      // WebDAV 页签把加密设置并入 WebDAV 设置区；本地页签仍放在内容下方。
      encryption: _webDav ? null : encryptionControls,
    );

    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(
          leading: AppBackButton.implied(context),
          title: Text(l10n.backupTitle),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48 + AppSpacing.md),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: true,
                          label: Text(l10n.backupWebDav),
                          icon: const Icon(AppGlyph.cloudOutlined),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text(l10n.backupLocal),
                          icon: const Icon(AppGlyph.folderOutlined),
                        ),
                      ],
                      selected: {_webDav},
                      onSelectionChanged: _busy
                          ? null
                          : (value) {
                              setState(() => _webDav = value.single);
                              // 切到 WebDAV 页签时自动拉取一次远端列表，不阻塞整页操作。
                              if (_webDav &&
                                  _webDavEnabled &&
                                  _config != null &&
                                  !_listing) {
                                unawaited(_refreshRemote());
                              }
                            },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: _controller.busy
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LinearProgressIndicator(value: _controller.progress),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _controller.cancelling
                                  ? l10n.backupCancelling
                                  : backupOperationLabel(
                                      _controller.operation,
                                      l10n,
                                    ),
                            ),
                          ),
                          if (_controller.canCancel)
                            TextButton(
                              onPressed: _controller.cancelling
                                  ? null
                                  : _controller.cancel,
                              child: Text(l10n.cancelButton),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            : null,
        body: _loadError != null
            ? ErrorRetryView(
                icon: AppGlyph.cloudOff,
                message: backupErrorMessage(_loadError!, l10n),
                onRetry: _loadSettings,
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SettingsListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      if (_webDav) ...[
                        if (_webDavEnabled) ...[
                          contentControls,
                          const SizedBox(height: AppSpacing.xxl),
                        ],
                        WebDavPanel(
                          key: ValueKey((_config?.root, _credentials.username)),
                          config: _config,
                          entries: _entries,
                          retentionLimit: _retentionLimit,
                          onRetentionChanged: (value) => _perform(() async {
                            await _settings.saveRetentionLimit(value);
                            if (!mounted) return;
                            setState(() => _retentionLimit = value);
                          }),
                          enabled: _webDavEnabled,
                          interactive: !_busy,
                          canUpload: _selected.isNotEmpty,
                          listed: _listed,
                          listing: _listing,
                          schedule: _schedule,
                          autoSync: _autoSync,
                          lastAutoSyncStatus: _lastAutoSyncStatus,
                          autoSyncReady: _autoSyncReady,
                          autoSyncHint: _autoSyncHint(l10n),
                          scheduleReady: _scheduleReady,
                          scheduleHint: _scheduleHint(l10n),
                          onConfirmUnencryptedSensitive:
                              _hasUnconfirmedAutoSensitive
                              ? _confirmUnencryptedSensitiveFromBanner
                              : null,
                          encryptionControls: encryptionControls,
                          error: _listError,
                          onToggle: _toggleWebDav,
                          onConfigure: () => _perform(_configure),
                          onTest: () => _perform(() async {
                            await _controller.test(_config!, _credentials);
                            _toast(l10n.backupTestSucceeded);
                          }),
                          onUpload: () => _perform(() => _export(remote: true)),
                          onRefresh: _refreshRemote,
                          onRestore: (entry) => _perform(() async {
                            final bytes = await _controller.download(
                              _config!,
                              _credentials,
                              entry,
                            );
                            if (await _decodeAndRestore(bytes)) {
                              await _settings.recordLastSyncedFileName(
                                entry.name,
                              );
                            }
                          }),
                          onDelete: (entry) =>
                              _perform(() => _deleteRemote([entry])),
                          onDeleteSelected: (entries) =>
                              _perform(() => _deleteRemote(entries)),
                          onScheduleChanged: _updateSchedule,
                          onAutoSyncChanged: _updateAutoSync,
                        ),
                      ] else ...[
                        SettingAnchor(
                          id: 'backup.backupLocal',
                          child: Wrap(
                            spacing: AppSpacing.md,
                            runSpacing: AppSpacing.md,
                            children: [
                              SettingAnchor(
                                id: 'backup.backupSaveLocal',
                                child: FilledButton.icon(
                                  onPressed: _busy || _selected.isEmpty
                                      ? null
                                      : () => _perform(
                                          () => _export(remote: false),
                                        ),
                                  icon: const Icon(AppGlyph.download),
                                  label: Text(l10n.backupSaveLocal),
                                ),
                              ),
                              SettingAnchor(
                                id: 'backup.backupImportLocal',
                                child: OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _perform(_importLocal),
                                  icon: const Icon(AppGlyph.fileOpenOutlined),
                                  label: Text(l10n.backupImportLocal),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        contentControls,
                      ],
                      const SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
