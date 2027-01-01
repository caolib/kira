part of '../app_log_page.dart';

class _LogSettingsPanel extends StatefulWidget {
  const _LogSettingsPanel({
    required this.loggingEnabled,
    required this.minimumLevel,
    required this.onLoggingEnabledChanged,
    required this.onMinimumLevelChanged,
  });

  final bool loggingEnabled;
  final AppLogLevel minimumLevel;
  final ValueChanged<bool> onLoggingEnabledChanged;
  final ValueChanged<AppLogLevel?> onMinimumLevelChanged;

  @override
  State<_LogSettingsPanel> createState() => _LogSettingsPanelState();
}

class _LogSettingsPanelState extends State<_LogSettingsPanel> {
  late bool _loggingEnabled;
  late AppLogLevel _minimumLevel;

  @override
  void initState() {
    super.initState();
    _loggingEnabled = widget.loggingEnabled;
    _minimumLevel = widget.minimumLevel;
  }

  @override
  void didUpdateWidget(covariant _LogSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loggingEnabled != widget.loggingEnabled) {
      _loggingEnabled = widget.loggingEnabled;
    }
    if (oldWidget.minimumLevel != widget.minimumLevel) {
      _minimumLevel = widget.minimumLevel;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsSection(
            key: const ValueKey('log-recording-settings-card'),
            child: Column(
              children: [
                SettingAnchor(
                  id: 'log.appLogRecordLogs',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(AppGlyph.factCheckOutlined),
                    title: Text(l10n.appLogRecordLogs),
                    value: _loggingEnabled,
                    onChanged: (value) {
                      setState(() => _loggingEnabled = value);
                      widget.onLoggingEnabledChanged(value);
                    },
                  ),
                ),
                SettingAnchor(
                  id: 'log.appLogLevel',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(AppGlyph.settings),
                    title: Text(l10n.appLogLevel),
                    trailing: SelectTile<AppLogLevel>(
                      value: _minimumLevel,
                      foregroundColor: _levelColor(context, _minimumLevel),
                      leadingIcon: _levelGlyph(_minimumLevel),
                      items: _levelItems(context, l10n),
                      onChanged: (level) {
                        if (level == _minimumLevel) return;
                        setState(() => _minimumLevel = level);
                        widget.onMinimumLevelChanged(level);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogFilterPanel extends StatelessWidget {
  const _LogFilterPanel({
    required this.controller,
    required this.levelFilter,
    required this.searchQuery,
    required this.onLevelChanged,
    required this.onSearchChanged,
    required this.onSettings,
    required this.onRefresh,
    required this.onExport,
    required this.onClear,
    this.exporting = false,
    this.clearing = false,
  });

  final TextEditingController controller;
  final AppLogLevel? levelFilter;
  final String searchQuery;
  final ValueChanged<AppLogLevel?> onLevelChanged;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSettings;
  final VoidCallback onRefresh;
  final VoidCallback onExport;
  final VoidCallback onClear;
  final bool exporting;
  final bool clearing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Column(
          children: [
            TextField(
              controller: controller,
              onChanged: onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(AppGlyph.search),
                suffixIcon: searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.aiConfigClear,
                        icon: const Icon(AppGlyph.close),
                        onPressed: () {
                          controller.clear();
                          onSearchChanged('');
                        },
                      ),
                border: OutlineInputBorder(borderRadius: AppRadius.mdR),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                IconButton(
                  tooltip: l10n.settingsTooltip,
                  onPressed: onSettings,
                  icon: const Icon(AppGlyph.gear),
                ),
                IconButton(
                  tooltip: l10n.refreshButton,
                  onPressed: onRefresh,
                  icon: const Icon(AppGlyph.refresh),
                ),
                IconButton(
                  tooltip: l10n.appLogExportTooltip,
                  onPressed: exporting ? null : onExport,
                  icon: const Icon(AppGlyph.download),
                ),
                IconButton(
                  tooltip: l10n.appLogClearLogsTooltip,
                  onPressed: clearing ? null : onClear,
                  color: InkTheme.maybeOf(context)?.danger,
                  icon: const Icon(AppGlyph.delete),
                ),
                const Spacer(),
                // 等级沿用卡片图标那套颜色，菜单项与胶囊保持一致。
                SelectTile<AppLogLevel?>(
                  value: levelFilter,
                  foregroundColor: levelFilter == null
                      ? cs.onSurfaceVariant
                      : _levelColor(context, levelFilter!),
                  leadingIcon: levelFilter == null
                      ? AppGlyph.layersOutlined
                      : _levelGlyph(levelFilter!),
                  items: [
                    SelectItem(
                      null,
                      l10n.appLogAllLevels,
                      icon: AppGlyph.layersOutlined,
                    ),
                    ..._levelItems(context, l10n),
                  ],
                  onChanged: onLevelChanged,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

List<SelectItem<AppLogLevel>> _levelItems(
  BuildContext context,
  AppLocalizations l10n,
) => [
  for (final level in AppLogLevel.values)
    SelectItem(
      level,
      level.displayName(l10n),
      icon: _levelGlyph(level),
      color: _levelColor(context, level),
    ),
];

IconData _levelGlyph(AppLogLevel level) {
  return switch (level) {
    AppLogLevel.debug => AppGlyph.bugReportOutlined,
    AppLogLevel.info => AppGlyph.about,
    AppLogLevel.warning => AppGlyph.warning,
    AppLogLevel.error => AppGlyph.errorOutline,
  };
}

Color _levelColor(BuildContext context, AppLogLevel level) {
  final cs = Theme.of(context).colorScheme;
  return switch (level) {
    AppLogLevel.debug => cs.onSurfaceVariant,
    AppLogLevel.info => InkTheme.maybeOf(context)?.info ?? cs.primary,
    AppLogLevel.warning =>
      InkTheme.maybeOf(context)?.warning ?? Colors.amber.shade700,
    AppLogLevel.error => cs.error,
  };
}

bool _entryMatches(AppLogEntry entry, String query, AppLocalizations l10n) {
  bool contains(String? text) =>
      text != null && text.toLowerCase().contains(query);

  if (contains(entry.message) ||
      contains(entry.source) ||
      contains(entry.level.idLabel) ||
      contains(entry.level.displayName(l10n)) ||
      contains(entry.stackTrace)) {
    return true;
  }
  for (final item in entry.context.entries) {
    if (contains(item.key) || contains(item.value)) return true;
  }
  return false;
}
