part of '../backup_page.dart';

extension _BackupPageSections on _BackupPageState {
  void _selectDestination(Set<bool> value) {
    _setState(() => _webDav = value.single);
    // 切到 WebDAV 页签时自动拉取一次远端列表，不阻塞整页操作。
    if (_shouldAutoRefreshRemote) {
      unawaited(_refreshRemote());
    }
  }

  PreferredSizeWidget _buildDestinationTabs(AppLocalizations l10n) =>
      PreferredSize(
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
                  onSelectionChanged: _busy ? null : _selectDestination,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _buildProgress(AppLocalizations l10n) => SafeArea(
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
                      : backupOperationLabel(_controller.operation, l10n),
                ),
              ),
              if (_controller.canCancel)
                TextButton(
                  onPressed: _controller.cancelling ? null : _controller.cancel,
                  child: Text(l10n.cancelButton),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildEncryptionControls() => BackupEncryptionControls(
    enabled: !_busy,
    encrypted: _encrypted,
    passwordSet: _password.isNotEmpty,
    passwordRemembered: _remember,
    onEncryptionChanged: _updateEncryption,
    onPassword: () => _perform(() async {
      await _editPassword();
    }),
  );

  Widget _buildContentControls(Widget encryptionControls) =>
      BackupContentControls(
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

  Widget _buildWebDavPanel(AppLocalizations l10n, Widget encryptionControls) =>
      WebDavPanel(
        key: ValueKey((_config?.root, _credentials.username)),
        config: _config,
        entries: _entries,
        retentionLimit: _retentionLimit,
        onRetentionChanged: _updateRetentionLimit,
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
        onConfirmUnencryptedSensitive: _hasUnconfirmedAutoSensitive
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
        onRestore: _restoreRemote,
        onDelete: (entry) => _perform(() => _deleteRemote([entry])),
        onDeleteSelected: (entries) => _perform(() => _deleteRemote(entries)),
        onScheduleChanged: _updateSchedule,
        onAutoSyncChanged: _updateAutoSync,
      );

  Widget _buildLocalActions(AppLocalizations l10n) => SettingAnchor(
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
                : () => _perform(() => _export(remote: false)),
            icon: const Icon(AppGlyph.download),
            label: Text(l10n.backupSaveLocal),
          ),
        ),
        SettingAnchor(
          id: 'backup.backupImportLocal',
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _perform(_importLocal),
            icon: const Icon(AppGlyph.fileOpenOutlined),
            label: Text(l10n.backupImportLocal),
          ),
        ),
      ],
    ),
  );
}
