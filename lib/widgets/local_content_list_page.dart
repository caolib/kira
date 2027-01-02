import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/app_platform.dart';
import '../utils/cover_brightness_filter.dart';
import '../utils/download_manager.dart' show LocalComicEntry;
import '../utils/folder_opener.dart';
import '../utils/network_error.dart';
import '../utils/toast.dart';
import 'app_back_button.dart';
import 'app_loading_indicator.dart';
import 'cover_selection_badge.dart';
import 'fab_frame.dart';

/// Abstraction over local content entries for the list page.
abstract class LocalContentEntry {
  String get pathWord;
  String get name;
  String? get coverPath;
  int get downloadedCount;
  String get subtitle;
  IconData get fallbackIcon;
}

/// Adapter for [LocalComicEntry].
class ComicLocalContentEntry implements LocalContentEntry {
  final LocalComicEntry _entry;

  const ComicLocalContentEntry(this._entry);

  @override
  String get pathWord => _entry.info.comic.pathWord;

  @override
  String get name => _entry.info.comic.name;

  @override
  String? get coverPath => _entry.info.coverPath;

  @override
  int get downloadedCount => _entry.downloadedCount;

  @override
  String get subtitle => _entry.info.comic.authors.isNotEmpty
      ? _entry.info.comic.authors.map((item) => item.name).join(' / ')
      : _entry.info.comic.pathWord;

  @override
  IconData get fallbackIcon => AppGlyph.brokenCover;
}

class LocalContentListPage extends StatefulWidget {
  final bool embedded;

  /// Joins a parent scroll view while preserving the same cards and actions.
  final bool asSliver;

  /// 内嵌于下载中心时的尾部悬浮按钮（如下载设置），与"打开下载位置"
  /// 按钮同行排布、位于其右侧。
  final Widget? trailingAction;
  final String title;
  final String emptyTitle;
  final String emptySubtitle;
  final String downloadFolderName;

  /// 可选：返回实际下载根目录（如漫画侧用 DownloadManager.rootPath，
  /// 以支持自定义保存目录）；null 时回退到 `downloadFolderName` 拼接。
  final String? Function()? downloadFolderPath;

  /// 可选：返回用户配置的自定义下载目录（null 表示使用应用内部默认目录）。
  /// 用于在 Android 上判断当前是否保存于应用外部目录。
  final String? Function()? customDownloadFolderPath;

  final String deleteDialogTitle;
  final String Function(int) deleteDialogContent;
  final String deleteToastPrefix;
  final String deleteToastSuffix;
  final String heroTagPrefix;
  final double gridAspectRatio;
  final String unitLabel;

  // Functional callbacks that abstract the domain type
  final ChangeNotifier downloadManager;
  final Future<void> Function() initDownloads;
  final List<LocalContentEntry> Function() getLocalItems;
  final Future<void> Function(Set<String> pathWords) deleteLocalItems;
  final void Function(BuildContext context, String pathWord) onOpenDetail;

  const LocalContentListPage({
    super.key,
    this.embedded = false,
    this.asSliver = false,
    this.trailingAction,
    required this.title,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.downloadFolderName,
    this.downloadFolderPath,
    this.customDownloadFolderPath,
    required this.deleteDialogTitle,
    required this.deleteDialogContent,
    required this.deleteToastPrefix,
    required this.deleteToastSuffix,
    required this.heroTagPrefix,
    required this.gridAspectRatio,
    required this.unitLabel,
    required this.downloadManager,
    required this.initDownloads,
    required this.getLocalItems,
    required this.deleteLocalItems,
    required this.onOpenDetail,
  }) : assert(!asSliver || embedded);

  @override
  State<LocalContentListPage> createState() => _LocalContentListPageState();
}

class _LocalContentListPageState extends State<LocalContentListPage> {
  final Set<String> _selectedPathWords = {};
  bool _selectionMode = false;
  bool _deleting = false;
  bool _loading = true;

  bool get _canOpenDownloadFolder => FolderOpener.canOpenDownloadFolder(
    customPath: AppPlatform.isDesktop
        ? null
        : widget.customDownloadFolderPath?.call(),
    effectivePath: AppPlatform.isDesktop
        ? null
        : widget.downloadFolderPath?.call(),
  );

  @override
  void initState() {
    super.initState();
    widget.downloadManager.addListener(_handleChanged);
    unawaited(_initialize());
  }

  @override
  void dispose() {
    widget.downloadManager.removeListener(_handleChanged);
    super.dispose();
  }

  void _handleChanged() {
    if (!mounted) return;
    final valid = widget.getLocalItems().map((item) => item.pathWord).toSet();
    _selectedPathWords.removeWhere((pathWord) => !valid.contains(pathWord));
    if (_selectedPathWords.isEmpty) {
      _selectionMode = false;
    }
    setState(() {});
  }

  Future<void> _initialize() async {
    await widget.initDownloads();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// 全选/取消全选切换：若当前已全选则清空选中（保持选中态），否则全选。
  void _toggleSelectAll(List<LocalContentEntry> items) {
    final allIds = items.map((item) => item.pathWord).toSet();
    final allSelected =
        allIds.isNotEmpty && allIds.every(_selectedPathWords.contains);
    setState(() {
      _selectionMode = true;
      _selectedPathWords
        ..clear()
        ..addAll(allSelected ? const <String>{} : allIds);
    });
  }

  Future<void> _openDownloadFolder() async {
    try {
      final configuredPath =
          widget.downloadFolderPath?.call() ??
          widget.customDownloadFolderPath?.call();
      final path = (configuredPath != null && configuredPath.trim().isNotEmpty)
          ? configuredPath
          : '${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}${widget.downloadFolderName}';
      final result = await FolderOpener.open(path);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      switch (result.status) {
        case OpenFolderStatus.opened:
          return;
        case OpenFolderStatus.copiedPathFallback:
          showToast(
            context,
            l10n.openFolderPathCopied(result.path),
            duration: const Duration(seconds: 3),
          );
        case OpenFolderStatus.failed:
          showToast(
            context,
            l10n.openFolderFailed(result.errorMessage ?? ''),
            isError: true,
          );
      }
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: st,
          source: 'local_content_list.open_folder',
        ),
      );
      if (!mounted) return;
      showToast(
        context,
        AppLocalizations.of(context)!.openFolderFailed(e.toString()),
        isError: true,
      );
    }
  }

  Future<void> _deleteSelected() async {
    if (_deleting || _selectedPathWords.isEmpty) return;
    // 弹窗打开期间及逐本删除时，管理器通知都可能改变页面上的选择。
    final targets = Set<String>.unmodifiable(_selectedPathWords);
    final l10n = AppLocalizations.of(context)!;
    final title = widget.deleteDialogTitle;
    final content = widget.deleteDialogContent(targets.length);
    setState(() => _deleting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await _deleteItems(targets, l10n);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _deleteItems(Set<String> targets, AppLocalizations l10n) async {
    Object? failure;
    try {
      await widget.deleteLocalItems(targets);
    } catch (error, stack) {
      failure = error;
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'local_content_list.delete',
        ),
      );
    }
    if (!mounted) return;
    // 按最终清单核对结果，既不依赖通知时序，也不把未删除的作品算作成功。
    final remaining = widget
        .getLocalItems()
        .map((item) => item.pathWord)
        .where(targets.contains)
        .toSet();
    final removed = targets.length - remaining.length;
    setState(() {
      _selectedPathWords
        ..clear()
        ..addAll(remaining);
      _selectionMode = remaining.isNotEmpty;
    });
    if (failure != null || remaining.isNotEmpty) {
      final result = l10n.localDeleteResult(removed, remaining.length);
      final detail = NetworkError.describe(failure, l10n: l10n);
      showToast(
        context,
        detail.isEmpty ? result : '$result：$detail',
        isError: true,
      );
      return;
    }
    showToast(
      context,
      '${widget.deleteToastPrefix}$removed${widget.deleteToastSuffix}',
    );
  }

  Widget _selectionToolbar(List<LocalContentEntry> items) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.selectedItems(_selectedPathWords.length),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
        ..._selectionActions(items, l10n),
      ],
    );
  }

  List<Widget> _selectionActions(
    List<LocalContentEntry> items,
    AppLocalizations l10n,
  ) => [
    IconButton(
      onPressed: _deleting || items.isEmpty
          ? null
          : () => _toggleSelectAll(items),
      icon: const Icon(AppGlyph.selectAll),
      tooltip: l10n.selectAll,
    ),
    IconButton(
      onPressed: _deleting || _selectedPathWords.isEmpty
          ? null
          : _deleteSelected,
      icon: const Icon(AppGlyph.delete),
      color: InkTheme.maybeOf(context)?.danger,
      tooltip: l10n.deleteButton,
    ),
    IconButton(
      onPressed: _deleting
          ? null
          : () => setState(() {
              _selectionMode = false;
              _selectedPathWords.clear();
            }),
      icon: const Icon(AppGlyph.close),
      tooltip: l10n.cancelButton,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final items = widget.getLocalItems();

    final grid = SliverPadding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 150,
          childAspectRatio: widget.gridAspectRatio,
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
        ),
        itemCount: items.length,
        itemBuilder: (_, index) {
          final item = items[index];
          final pathWord = item.pathWord;
          final selected = _selectedPathWords.contains(pathWord);
          return _LocalContentCard(
            entry: item,
            unitLabel: widget.unitLabel,
            selected: selected,
            selectionMode: _selectionMode,
            onTap: _deleting
                ? null
                : () {
                    if (_selectionMode) {
                      setState(() {
                        if (selected) {
                          _selectedPathWords.remove(pathWord);
                        } else {
                          _selectedPathWords.add(pathWord);
                        }
                        if (_selectedPathWords.isEmpty) _selectionMode = false;
                      });
                      return;
                    }
                    widget.onOpenDetail(context, pathWord);
                  },
            onLongPress: _deleting
                ? null
                : () => setState(() {
                    _selectionMode = true;
                    _selectedPathWords.add(pathWord);
                  }),
          );
        },
      ),
    );

    final body = _loading
        ? const Center(child: AppLoadingIndicator())
        : items.isEmpty
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  AppGlyph.downloadDone,
                  size: 56,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(widget.emptyTitle, style: tt.titleMedium),
                const SizedBox(height: 6),
                Text(
                  widget.emptySubtitle,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          )
        : CustomScrollView(slivers: [grid]);

    if (widget.asSliver) {
      final trailing = widget.trailingAction;
      return SliverMainAxisGroup(
        slivers: [
          if (_selectionMode || trailing != null)
            PinnedHeaderSliver(
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: _selectionMode
                      ? _selectionToolbar(items)
                      : Align(
                          alignment: Alignment.centerRight,
                          child: trailing,
                        ),
                ),
              ),
            ),
          if (_loading || items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: body,
              ),
            )
          else
            grid,
        ],
      );
    }

    if (widget.embedded) {
      final l10n = AppLocalizations.of(context)!;
      // 选中态：叠加底部操作条（全选/删除/取消），并隐藏右下角悬浮按钮。
      if (_selectionMode) {
        final ink = InkTheme.maybeOf(context);
        return Stack(
          children: [
            body,
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Material(
                elevation: ink == null ? 6 : 0,
                shape: ink == null
                    ? RoundedRectangleBorder(borderRadius: AppRadius.lgR)
                    : RoundedRectangleBorder(
                        side: BorderSide(color: ink.border, width: 2),
                      ),
                color: cs.surfaceContainerHigh,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: _selectionToolbar(items),
                ),
              ),
            ),
          ],
        );
      }
      // 不支持打开目录时（如移动端未设置应用外部目录），尾部按钮单独悬浮于右下角。
      final trailing = widget.trailingAction;
      if (!_canOpenDownloadFolder) {
        if (trailing == null) return body;
        return Stack(
          children: [
            body,
            Positioned(right: 16, bottom: 16, child: trailing),
          ],
        );
      }
      return Stack(
        children: [
          body,
          Positioned(
            right: 16,
            bottom: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FabFrame(
                  child: FloatingActionButton.extended(
                    heroTag: '${widget.heroTagPrefix}_open_folder',
                    onPressed: _openDownloadFolder,
                    icon: const Icon(AppGlyph.folderOpen, size: 20),
                    label: Text(
                      l10n.openDownloadFolder,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.md),
                  trailing,
                ],
              ],
            ),
          ),
        ],
      );
    }

    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(
          _selectionMode
              ? l10n.selectedItems(_selectedPathWords.length)
              : widget.title,
        ),
        actions: [
          if (!_selectionMode && items.isNotEmpty)
            IconButton(
              onPressed: _deleting
                  ? null
                  : () => setState(() => _selectionMode = true),
              icon: const Icon(AppGlyph.checklist),
              tooltip: l10n.batchManage,
            ),
          if (_selectionMode) ..._selectionActions(items, l10n),
        ],
      ),
      body: body,
    );
  }
}

class _LocalContentCard extends StatelessWidget {
  final LocalContentEntry entry;
  final String unitLabel;
  final bool selected;
  final bool selectionMode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _LocalContentCard({
    required this.entry,
    required this.unitLabel,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final coverPath = entry.coverPath;
    final radius = AppRadius.resolve(context, AppRadius.lgR);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? cs.primary : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: radius,
                      child: SizedBox.expand(
                        child: coverPath != null && File(coverPath).existsSync()
                            ? CoverBrightnessFilter(
                                child: Image.file(
                                  File(coverPath),
                                  fit: BoxFit.cover,
                                ),
                              )
                            : ColoredBox(
                                color: cs.surfaceContainerHighest,
                                child: Icon(
                                  entry.fallbackIcon,
                                  color: cs.onSurfaceVariant,
                                  size: 32,
                                ),
                              ),
                      ),
                    ),
                    if (selectionMode)
                      PositionedDirectional(
                        top: AppSpacing.sm,
                        end: AppSpacing.sm,
                        child: CoverSelectionBadge(selected: selected),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.bodySmall,
              ),
              const SizedBox(height: 2),
              Text(
                entry.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                AppLocalizations.of(
                  context,
                )!.downloadedCountUnit(entry.downloadedCount, unitLabel),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
