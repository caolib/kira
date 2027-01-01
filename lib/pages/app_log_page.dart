import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_expansion_arrow.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/settings_section.dart';

part 'app_log/controls.dart';
part 'app_log/entries.dart';

class AppLogPage extends StatefulWidget {
  const AppLogPage({super.key, this.logger});

  final AppLogger? logger;

  @override
  State<AppLogPage> createState() => _AppLogPageState();
}

class _AppLogPageState extends State<AppLogPage> {
  late Future<List<AppLogEntry>> _entriesFuture;
  bool _exporting = false;
  bool _clearing = false;
  bool _loggingEnabled = AppLogger.defaultLoggingEnabled;
  AppLogLevel _minimumLevel = AppLogger.defaultMinimumLevel;
  AppLogLevel? _levelFilter;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  AppLogger get _logger => widget.logger ?? AppLogger.instance;
  bool _searchTargetHandled = false;
  final _settingsRevision = ValueNotifier<int>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targetId = SettingSearchScope.targetOf(context);
    if (_searchTargetHandled || targetId?.startsWith('log.') != true) return;
    _searchTargetHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showSettings(context, targetId: targetId);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _settingsRevision.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loggingEnabled = _logger.loggingEnabled;
    _minimumLevel = _logger.minimumLevel;
    _entriesFuture = _logger.readEntries();
    unawaited(_loadSettings());
  }

  Future<void> _loadSettings() async {
    await _logger.init();
    if (!mounted) return;
    setState(() {
      _loggingEnabled = _logger.loggingEnabled;
      _minimumLevel = _logger.minimumLevel;
    });
    _settingsRevision.value++;
  }

  Future<void> _refresh() async {
    final future = _logger.readEntries();
    setState(() {
      _entriesFuture = future;
    });
    await future;
  }

  /// 目录初始化失败后的重试：先让 logger 重新初始化，再重新读取。
  Future<void> _retry() async {
    await _logger.retryInit();
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _exportLogs() async {
    final l10n = AppLocalizations.of(context)!;
    if (_exporting) return;
    setState(() {
      _exporting = true;
    });

    try {
      final text = await _logger.exportText();
      if (!mounted) return;
      if (text.trim().isEmpty) {
        showToast(context, l10n.appLogEmpty, isError: true);
        return;
      }

      final saved = await FilePicker.saveFile(
        fileName: _exportFileName(),
        bytes: Uint8List.fromList(utf8.encode(text)),
        mimeType: 'text/plain',
      );
      if (saved != null && mounted) {
        showToast(context, l10n.appLogExported);
      }
    } catch (e) {
      if (mounted) {
        showToast(context, l10n.appLogExportFailed('$e'), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  static String _exportFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'kira_logs_${now.year}${two(now.month)}${two(now.day)}'
        '_${two(now.hour)}${two(now.minute)}${two(now.second)}.txt';
  }

  Future<void> _clearLogs() async {
    final l10n = AppLocalizations.of(context)!;
    if (_clearing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.appLogClearTitle),
        content: Text(l10n.appLogClearContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
            child: Text(l10n.cacheClearButton),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _clearing = true;
    });
    try {
      await _logger.clear();
      await _refresh();
      if (mounted) {
        showToast(context, l10n.appLogCleared);
      }
    } catch (e) {
      if (mounted) {
        showToast(context, l10n.appLogClearFailed('$e'), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _clearing = false;
        });
      }
    }
  }

  Future<void> _setLoggingEnabled(bool enabled) async {
    setState(() {
      _loggingEnabled = enabled;
    });
    await _logger.setLoggingEnabled(enabled);
  }

  Future<void> _setMinimumLevel(AppLogLevel? level) async {
    if (level == null || level == _minimumLevel) return;
    setState(() {
      _minimumLevel = level;
    });
    await _logger.setMinimumLevel(level);
  }

  void _showSettings(BuildContext context, {String? targetId}) {
    final searchTarget = targetId ?? SettingSearchScope.targetOf(context);
    showAppSheet<void>(
      context,
      title: AppLocalizations.of(context)!.appLogSettingsTitle,
      child: SettingSearchScope(
        targetId: searchTarget,
        child: ValueListenableBuilder<int>(
          valueListenable: _settingsRevision,
          builder: (_, _, _) => _LogSettingsPanel(
            loggingEnabled: _loggingEnabled,
            minimumLevel: _minimumLevel,
            onLoggingEnabledChanged: _setLoggingEnabled,
            onMinimumLevelChanged: (level) {
              _setMinimumLevel(level);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.errorLogTitle),
      ),
      body: Column(
        children: [
          _LogFilterPanel(
            controller: _searchController,
            levelFilter: _levelFilter,
            searchQuery: _searchQuery,
            exporting: _exporting,
            clearing: _clearing,
            onLevelChanged: (level) => setState(() => _levelFilter = level),
            onSearchChanged: (query) => setState(() => _searchQuery = query),
            onSettings: () => _showSettings(context),
            onRefresh: _refresh,
            onExport: _exportLogs,
            onClear: _clearLogs,
          ),
          Expanded(
            child: FutureBuilder<List<AppLogEntry>>(
              future: _entriesFuture,
              builder: (context, snapshot) =>
                  _buildEntries(context, snapshot, l10n),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntries(
    BuildContext context,
    AsyncSnapshot<List<AppLogEntry>> snapshot,
    AppLocalizations l10n,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const Center(child: AppLoadingIndicator());
    }

    // 读取失败必须与「没有日志」区分开：否则目录不可用会被当成
    // 一切正常，用户拿不到任何可提供的证据。
    if (snapshot.hasError) {
      return ErrorRetryView(
        message: '${snapshot.error}',
        onRetry: () => unawaited(_retry()),
      );
    }

    final entries = snapshot.data ?? const <AppLogEntry>[];
    final query = _searchQuery.trim().toLowerCase();
    final filtered = entries.where((entry) {
      if (_levelFilter != null && entry.level != _levelFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return _entryMatches(entry, query, l10n);
    }).toList();

    // 关闭记录时不能跟平时长得一样：否则用户会把「没开记录」看成
    // 「没有出错」，反而拿不到本该留下的证据。已有记录仍然可读、
    // 可导出，所以只在完全没内容时用整屏空态。
    if (!_loggingEnabled && entries.isEmpty) {
      return _LogDisabledView(
        onEnable: () => unawaited(_setLoggingEnabled(true)),
      );
    }

    if (filtered.isEmpty) {
      final theme = Theme.of(context);
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 96),
            Icon(
              AppGlyph.checkCircle,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Text(
                l10n.appLogEmpty,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        // 关闭记录但仍有历史记录时，先给一条提示再列出来。
        itemCount: filtered.length + (_loggingEnabled ? 0 : 1),
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          if (!_loggingEnabled && index == 0) {
            return _LogDisabledBanner(
              onEnable: () => unawaited(_setLoggingEnabled(true)),
            );
          }
          final entry = filtered[index - (_loggingEnabled ? 0 : 1)];
          return _LogEntryCard(entry: entry);
        },
      ),
    );
  }
}
