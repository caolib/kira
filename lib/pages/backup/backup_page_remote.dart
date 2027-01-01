part of '../backup_page.dart';

extension _BackupPageRemote on _BackupPageState {
  bool get _listing => _listingCancel != null;

  bool get _shouldAutoRefreshRemote =>
      _webDav && _webDavEnabled && _config != null && !_listing;

  void _cancelListing() {
    _listGeneration++;
    _listingCancel?.cancel();
    _listingCancel = null;
  }

  // 只在连接变更保存成功后，随连接信息一起重置列表。关闭开关仅取消请求。
  void _resetRemoteList() {
    _entries = [];
    _listed = false;
    _listError = null;
  }

  Future<void> _updateRetentionLimit(int value) => _perform(() async {
    await _settings.saveRetentionLimit(value);
    if (!mounted) return;
    _setState(() => _retentionLimit = value);
  });

  Future<void> _restoreRemote(WebDavBackupEntry entry) => _perform(() async {
    final bytes = await _controller.download(_config!, _credentials, entry);
    if (await _decodeAndRestore(bytes)) {
      await _settings.recordLastSyncedFileName(entry.name);
    }
  });

  /// 非阻塞拉取远端文件列表：仅在 WebDAV 列表区展示加载或错误态，不锁住整页。
  Future<void> _refreshRemote() async {
    final config = _config;
    if (config == null || !_webDavEnabled) return;
    _listingCancel?.cancel();
    final cancel = CancelToken();
    final generation = ++_listGeneration;
    _setState(() {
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
      _setState(() {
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
      _setState(
        () => _listError = backupErrorMessage(
          error,
          AppLocalizations.of(context)!,
        ),
      );
    } finally {
      if (generation == _listGeneration) {
        _listingCancel = null;
        if (mounted) _setState(() {});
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
        _setState(
          () => _entries.removeWhere((item) => item.name == entry.name),
        );
      },
    );
    _toast(l10n.backupDeleted);
  }
}
