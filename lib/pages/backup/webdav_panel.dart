import 'package:flutter/material.dart';

import '../../backup/backup_auto_sync_config.dart';
import '../../backup/backup_schedule.dart';
import '../../backup/webdav_config.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_typography.dart';
import '../../theme/ink_theme.dart';
import '../../widgets/error_retry_view.dart';
import '../../widgets/section_header.dart';
import '../../widgets/setting_search_target.dart';
import '../../widgets/setting_tile_group.dart';
import 'backup_auto_sync_controls.dart';
import 'backup_labels.dart';
import 'backup_schedule_controls.dart';
import 'webdav_retention_dialog.dart';

class WebDavPanel extends StatefulWidget {
  final WebDavConfig? config;
  final List<WebDavBackupEntry> entries;

  /// WebDAV 总开关：关闭时下面的连接设置、自动化与远端列表全部收起来。
  final bool enabled;

  /// 有备份操作在跑时为 false：此时连总开关也锁住，避免中途改设置。
  final bool interactive;
  final bool canUpload;
  final bool listed;

  /// 仅远端备份列表正在拉取中：不锁整页开关、设置或上传，只在列表区展示加载态。
  final bool listing;
  final BackupSchedule schedule;
  final BackupAutoSyncConfig autoSync;
  final BackupAutoSyncStatus? lastAutoSyncStatus;
  final bool autoSyncReady;
  final String? autoSyncHint;
  final int retentionLimit;

  /// 定时备份的开启条件：服务器已配置，且加密开启时有可用密码。
  final bool scheduleReady;

  /// 定时备份不可开启或当前跳过执行的原因提示，可为空。
  final String? scheduleHint;

  /// 未加密定时备份尚未确认明文敏感项时提供点击确认入口；否则为空。
  final VoidCallback? onConfirmUnencryptedSensitive;

  /// 备份文件加密设置，并入 WebDAV 设置区一起展示。
  final Widget? encryptionControls;
  final String? error;
  final ValueChanged<bool>? onToggle;
  final VoidCallback onConfigure;
  final VoidCallback onTest;
  final VoidCallback onUpload;
  final Future<void> Function() onRefresh;
  final ValueChanged<WebDavBackupEntry> onRestore;
  final ValueChanged<WebDavBackupEntry> onDelete;
  final Future<void> Function(List<WebDavBackupEntry>) onDeleteSelected;
  final ValueChanged<BackupSchedule> onScheduleChanged;
  final ValueChanged<BackupAutoSyncConfig> onAutoSyncChanged;
  final ValueChanged<int> onRetentionChanged;

  const WebDavPanel({
    super.key,
    required this.config,
    required this.entries,
    required this.enabled,
    required this.interactive,
    required this.canUpload,
    required this.listed,
    this.listing = false,
    required this.schedule,
    required this.autoSync,
    this.lastAutoSyncStatus,
    required this.autoSyncReady,
    this.autoSyncHint,
    required this.retentionLimit,
    required this.scheduleReady,
    required this.error,
    this.scheduleHint,
    this.onConfirmUnencryptedSensitive,
    this.encryptionControls,
    required this.onToggle,
    required this.onConfigure,
    required this.onTest,
    required this.onUpload,
    required this.onRefresh,
    required this.onRestore,
    required this.onDelete,
    required this.onDeleteSelected,
    required this.onScheduleChanged,
    required this.onAutoSyncChanged,
    required this.onRetentionChanged,
  });

  @override
  State<WebDavPanel> createState() => _WebDavPanelState();
}

class _WebDavPanelState extends State<WebDavPanel> {
  static const double _remoteListMaxHeight = 280;

  final _selected = <String>{};
  final _remoteListScrollController = ScrollController();
  bool _selecting = false;
  bool _deleting = false;

  bool get _interactive => widget.interactive && !_deleting;

  @override
  void dispose() {
    _remoteListScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(WebDavPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_selecting) return;
    if (widget.listing ||
        !widget.enabled ||
        widget.config == null ||
        widget.entries.isEmpty) {
      _clearSelection();
    } else if (_selected.isNotEmpty) {
      // 父页可能就地修改 entries。只移除已消失的文件，取消确认或部分失败时仍可重试。
      _selected.retainAll(widget.entries.map((entry) => entry.name).toSet());
      if (_selected.isEmpty) _selecting = false;
    }
  }

  void _clearSelection() {
    _selecting = false;
    _selected.clear();
  }

  Future<void> _refresh() async {
    if (!_interactive || widget.listing || widget.config == null) return;
    if (_selecting) setState(_clearSelection);
    await widget.onRefresh();
  }

  Future<void> _deleteSelected() async {
    if (!_interactive || _selected.isEmpty) return;
    final entries = widget.entries
        .where((entry) => _selected.contains(entry.name))
        .toList(growable: false);
    if (entries.isEmpty) return;
    setState(() => _deleting = true);
    try {
      await widget.onDeleteSelected(entries);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _editRetention() async {
    final initialLimit = widget.retentionLimit;
    final limit = await showDialog<int>(
      context: context,
      builder: (_) => WebDavRetentionDialog(initialLimit: initialLimit),
    );
    if (mounted &&
        widget.enabled &&
        _interactive &&
        limit != null &&
        limit != widget.retentionLimit) {
      widget.onRetentionChanged(limit);
    }
  }

  Widget _selectionBar(AppLocalizations l10n) {
    final allSelected = _selected.length == widget.entries.length;
    return Wrap(
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(l10n.backupSelectedCount(_selected.length)),
        ),
        TextButton(
          onPressed: !_interactive
              ? null
              : () => setState(() {
                  if (allSelected) {
                    _selected.clear();
                  } else {
                    _selected.addAll(widget.entries.map((entry) => entry.name));
                  }
                }),
          child: Text(
            allSelected ? l10n.downloadQueueDeselectAll : l10n.selectAll,
          ),
        ),
        TextButton.icon(
          onPressed: _interactive && _selected.isNotEmpty
              ? _deleteSelected
              : null,
          style: TextButton.styleFrom(
            foregroundColor: AppStatusColors.danger(
              Theme.of(context).colorScheme,
            ),
          ),
          icon: const Icon(AppGlyph.delete),
          label: Text(l10n.deleteButton),
        ),
        TextButton(
          onPressed: _interactive ? () => setState(_clearSelection) : null,
          child: Text(l10n.cancelButton),
        ),
      ],
    );
  }

  Widget _entryTile(WebDavBackupEntry entry, AppLocalizations l10n) {
    final title = Text(
      entry.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final metadata = [
      if (entry.size case final size?) formatBackupBytes(size),
      if (entry.modified case final time?) formatBackupTime(time),
    ].join(' · ');
    final subtitle = metadata.isEmpty
        ? null
        : Text(
            metadata,
            style: AppTypography.meta(Theme.of(context).textTheme),
          );
    if (_selecting) {
      return CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        title: title,
        subtitle: subtitle,
        value: _selected.contains(entry.name),
        onChanged: !_interactive
            ? null
            : (checked) => setState(() {
                if (checked == true) {
                  _selected.add(entry.name);
                } else {
                  _selected.remove(entry.name);
                }
              }),
      );
    }
    return ListTile(
      leading: const Icon(AppGlyph.descriptionOutlined),
      title: title,
      subtitle: subtitle,
      trailing: PopupMenuButton<String>(
        icon: const Icon(AppGlyph.moreHorizRounded),
        enabled: _interactive,
        onSelected: (action) => action == 'restore'
            ? widget.onRestore(entry)
            : widget.onDelete(entry),
        itemBuilder: (context) => [
          PopupMenuItem(value: 'restore', child: Text(l10n.backupRestore)),
          PopupMenuItem(
            value: 'delete',
            child: Text(
              l10n.deleteButton,
              style: TextStyle(color: InkTheme.maybeOf(context)?.danger),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBar(AppLocalizations l10n, bool connected) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        SettingAnchor(
          id: 'backup.backupUpload',
          child: FilledButton.icon(
            onPressed: connected && widget.canUpload ? widget.onUpload : null,
            icon: const Icon(AppGlyph.backup),
            label: Text(l10n.backupUpload),
          ),
        ),
        if (!_selecting &&
            !widget.listing &&
            widget.entries.isNotEmpty &&
            widget.error == null)
          OutlinedButton.icon(
            onPressed: connected
                ? () => setState(() => _selecting = true)
                : null,
            icon: const Icon(AppGlyph.checklist),
            label: Text(l10n.backupSelectFiles),
          ),
        SettingAnchor(
          id: 'backup.backupTestConnection',
          child: OutlinedButton.icon(
            onPressed: connected ? widget.onTest : null,
            icon: const Icon(AppGlyph.lanOutlined),
            label: Text(l10n.backupTestConnection),
          ),
        ),
      ],
    );
  }

  Widget _remoteListSection(AppLocalizations l10n, bool connected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingAnchor(
          id: 'backup.backupRemoteFilesSection',
          child: SectionHeader(
            title: l10n.backupRemoteFilesSection,
            icon: AppGlyph.cloudDoneOutlined,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (widget.error case final message?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: ErrorRetryView(message: message, onRetry: _refresh),
          )
        else if (widget.listing && widget.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox.square(
                  dimension: AppIconSize.sm,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(child: Text(l10n.backupListing)),
              ],
            ),
          )
        else if (widget.entries.isNotEmpty || connected) ...[
          if (_selecting) _selectionBar(l10n),
          _remoteList(l10n),
        ],
      ],
    );
  }

  // 只转交列表底部没用完的位移和惯性。顶部下拉仍由 RefreshIndicator 处理。
  bool _forwardBottomScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.extentAfter > 0) {
      return false;
    }
    final outer = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (outer == null || outer.extentAfter <= 0) return false;

    final double velocity;
    if (notification is OverscrollNotification && notification.overscroll > 0) {
      outer.pointerScroll(notification.overscroll);
      velocity = notification.velocity;
    } else if (notification is ScrollEndNotification) {
      // 手指离开前已经触底时，内层不会再启动惯性滚动。
      velocity = -(notification.dragDetails?.primaryVelocity ?? 0);
    } else {
      return false;
    }
    if (velocity > 0 && outer is ScrollPositionWithSingleContext) {
      outer.goBallistic(velocity);
    }
    return false;
  }

  Widget _remoteList(AppLocalizations l10n) {
    Widget list = SingleChildScrollView(
      controller: _remoteListScrollController,
      primary: false,
      physics: const ClampingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      child: widget.entries.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Text(
                widget.listed
                    ? l10n.backupNoRemoteFiles
                    : l10n.backupRemoteFilesHint,
                textAlign: TextAlign.center,
              ),
            )
          : SettingTileGroup(
              showFrame: false,
              children: [
                for (final entry in widget.entries) _entryTile(entry, l10n),
              ],
            ),
    );
    if (widget.entries.isNotEmpty) {
      list = ClipRRect(
        borderRadius: AppRadius.resolve(context, AppRadius.lgR),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _remoteListMaxHeight),
          child: Scrollbar(
            controller: _remoteListScrollController,
            thumbVisibility: widget.entries.length > 4,
            child: list,
          ),
        ),
      );
      // 外框固定在视口，只有行和分隔线随列表滚动。
      final frame = Theme.of(context).cardTheme.shape;
      if (InkTheme.maybeOf(context) != null && frame != null) {
        list = DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: frame),
          child: list,
        );
      }
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _forwardBottomScroll,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(overscroll: false, scrollbars: false),
          child: list,
        ),
      ),
    );
  }

  Widget _settingsSection(AppLocalizations l10n, WebDavConfig? config) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingAnchor(
          id: 'backup.backupWebDavSettingsSection',
          child: SectionHeader(
            title: l10n.backupWebDavSettingsSection,
            icon: AppGlyph.cloudOutlined,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingTileGroup(
          children: [
            SettingAnchor(
              id: 'backup.backupWebDav',
              child: SwitchListTile(
                secondary: const Icon(AppGlyph.cloudOutlined),
                title: Text(l10n.backupWebDav),
                value: widget.enabled,
                onChanged: _interactive ? widget.onToggle : null,
              ),
            ),
            SettingAnchor(
              id: 'backup.backupWebDavConfiguration',
              child: SettingAnchor(
                id: 'backup.backupWebDavServer',
                child: SettingAnchor(
                  id: 'backup.backupWebDavDirectory',
                  child: SettingAnchor(
                    id: 'backup.backupWebDavUsername',
                    child: SettingAnchor(
                      id: 'backup.backupWebDavPassword',
                      child: SettingAnchor(
                        id: 'backup.backupWebDavPresetTitle',
                        child: ListTile(
                          leading: const Icon(AppGlyph.gear),
                          title: Text(l10n.backupWebDavConfiguration),
                          subtitle: Text(
                            config?.root.toString() ??
                                l10n.backupWebDavNotConfigured,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(AppGlyph.more),
                          enabled: _interactive,
                          onTap: widget.onConfigure,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SettingAnchor(
              id: 'backup.backupRetentionTitle',
              child: SettingAnchor(
                id: 'backup.backupRetentionUnlimited',
                child: ListTile(
                  leading: const Icon(AppGlyph.inventory2Outlined),
                  title: Text(l10n.backupRetentionTitle),
                  subtitle: Text(
                    widget.retentionLimit == 0
                        ? l10n.backupRetentionUnlimited
                        : l10n.backupRetentionCount(widget.retentionLimit),
                  ),
                  trailing: const Icon(AppGlyph.more),
                  enabled: _interactive,
                  onTap: _editRetention,
                ),
              ),
            ),
          ],
        ),
        if (widget.encryptionControls != null) ...[
          const SizedBox(height: AppSpacing.md),
          widget.encryptionControls!,
        ],
      ],
    );
  }

  Widget _automationSection(AppLocalizations l10n, bool connected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingAnchor(
          id: 'backup.backupAutomationSection',
          child: SectionHeader(
            title: l10n.backupAutomationSection,
            icon: AppGlyph.refresh,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        BackupAutoSyncControls(
          config: widget.autoSync,
          lastStatus: widget.lastAutoSyncStatus,
          canEnable: connected && widget.autoSyncReady,
          enabled: _interactive,
          hint: widget.autoSyncHint,
          onChanged: widget.onAutoSyncChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        BackupScheduleControls(
          schedule: widget.schedule,
          canEnable: connected && widget.scheduleReady,
          enabled: _interactive,
          hint: widget.scheduleHint,
          onConfirmUnencryptedSensitive: widget.onConfirmUnencryptedSensitive,
          onChanged: widget.onScheduleChanged,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final config = widget.config;
    final connected = widget.enabled && _interactive && config != null;
    if (!widget.enabled) {
      // 关闭时整个 WebDAV 页只保留总开关，其余设置与提示都不展示。
      return SettingTileGroup(
        children: [
          SettingAnchor(
            id: 'backup.backupWebDav',
            child: SwitchListTile(
              secondary: const Icon(AppGlyph.cloudOutlined),
              title: Text(l10n.backupWebDav),
              value: widget.enabled,
              onChanged: _interactive ? widget.onToggle : null,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部高频操作区：上传按钮置顶。
        _actionBar(l10n, connected),
        const SizedBox(height: AppSpacing.lg),
        if (config != null) ...[
          _remoteListSection(l10n, connected),
          const SizedBox(height: AppSpacing.xxl),
          _automationSection(l10n, connected),
          const SizedBox(height: AppSpacing.xxl),
          _settingsSection(l10n, config),
        ] else ...[
          // 尚未配置服务器时将连接设置优先展示，减少初次配置滚动距离。
          _settingsSection(l10n, config),
          const SizedBox(height: AppSpacing.xxl),
          _automationSection(l10n, connected),
        ],
      ],
    );
  }
}
