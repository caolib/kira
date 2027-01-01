import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/novel/novel_api.dart' show novelErrorMessage;
import '../l10n/app_localizations.dart';
import '../models/novel_reader_rich.dart';
import '../models/novel_reading_progress.dart';
import '../providers/novel_providers.dart';
import '../repositories/novel_reader_source.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/cover_brightness_filter.dart';
import '../utils/novel_download_manager.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/local_content_list_page.dart';
import '../widgets/local_novel_detail_layout.dart';
import '../widgets/novel_volume_catalog.dart';
import 'comic_detail_page.dart' show ChapterCard, comicDetailUsesTwoPane;

/// 本机永久保存的轻小说；不按当前账号过滤，和漫画本地书架保持一致。
class LocalNovelsPage extends ConsumerStatefulWidget {
  const LocalNovelsPage({
    super.key,
    this.embedded = false,
    this.asSliver = false,
    this.trailingAction,
  }) : assert(!asSliver || embedded);

  final bool embedded;
  final bool asSliver;
  final Widget? trailingAction;

  @override
  ConsumerState<LocalNovelsPage> createState() => _LocalNovelsPageState();
}

class _LocalNovelsPageState extends ConsumerState<LocalNovelsPage> {
  late final NovelDownloadManager _downloads = ref.read(
    novelDownloadManagerProvider,
  );

  Future<void> _deleteNovels(Set<String> pathWords) async {
    // 单本失败不影响后续作品。首个错误连同原始堆栈交给列表记录并展示。
    AsyncError? firstFailure;
    for (final pathWord in pathWords) {
      try {
        await _downloads.deleteNovel(pathWord);
      } catch (error, stack) {
        if (firstFailure == null) {
          firstFailure = AsyncError(error, stack);
        } else {
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'local_novel.delete',
            ),
          );
        }
      }
    }
    if (firstFailure != null) {
      Error.throwWithStackTrace(firstFailure.error, firstFailure.stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LocalContentListPage(
      embedded: widget.embedded,
      asSliver: widget.asSliver,
      trailingAction: widget.trailingAction,
      title: l10n.novelLocalTitle,
      emptyTitle: l10n.novelNoLocalTitle,
      emptySubtitle: l10n.novelNoLocalSubtitle,
      downloadFolderName: 'novel_downloads',
      downloadFolderPath: () => _downloads.rootPath,
      customDownloadFolderPath: () => _downloads.customSaveDirectory,
      deleteDialogTitle: l10n.novelDeleteLocalTitle,
      deleteDialogContent: l10n.novelDeleteLocalContent,
      deleteToastPrefix: l10n.deleteToastPrefix,
      deleteToastSuffix: l10n.novelDeleteToastSuffix,
      heroTagPrefix: 'local_novels',
      gridAspectRatio: 0.58,
      unitLabel: l10n.novelVolumeUnit,
      downloadManager: _downloads,
      initDownloads: _downloads.init,
      getLocalItems: () => _downloads.localNovels
          .map((entry) => NovelLocalContentEntry(entry))
          .toList(),
      deleteLocalItems: _deleteNovels,
      onOpenDetail: (context, pathWord) => context.pushNamed(
        AppRoutes.localNovelDetail,
        pathParameters: {'pathWord': pathWord},
      ),
    );
  }
}

/// Adapter for downloaded novels, mirroring [ComicLocalContentEntry].
class NovelLocalContentEntry implements LocalContentEntry {
  final LocalNovelInfo _info;

  const NovelLocalContentEntry(this._info);

  @override
  String get pathWord => _info.pathWord;

  @override
  String get name => _info.name;

  @override
  String? get coverPath => _info.coverPath;

  @override
  int get downloadedCount => _info.downloadedCount;

  @override
  String get subtitle {
    final authors = _info.book.authors
        .map((author) => author.name)
        .where((name) => name.trim().isNotEmpty);
    return authors.isNotEmpty ? authors.join(' / ') : _info.pathWord;
  }

  @override
  IconData get fallbackIcon => AppGlyph.novel;
}

/// 本地轻小说详情：分卷列表、续读、逐卷删除与失败重试。
/// 交互与 [LocalComicDetailPage] 对齐，数据来自小说下载 store。
class LocalNovelDetailPage extends ConsumerStatefulWidget {
  const LocalNovelDetailPage({super.key, required this.pathWord});

  final String pathWord;

  @override
  ConsumerState<LocalNovelDetailPage> createState() =>
      _LocalNovelDetailPageState();
}

class _LocalNovelDetailPageState extends ConsumerState<LocalNovelDetailPage> {
  late final NovelDownloadManager _downloads = ref.read(
    novelDownloadManagerProvider,
  );
  final Set<String> _selectedVolumeIds = {};
  bool _selectionMode = false;
  bool _opening = false;
  bool _deleting = false;
  int _progressRequest = 0;
  bool _briefExpanded = false;
  bool _didPopAfterDeletion = false;
  NovelReadingProgress? _progress;

  @override
  void initState() {
    super.initState();
    _downloads.addListener(_handleChanged);
    unawaited(_loadProgress());
  }

  @override
  void dispose() {
    _downloads.removeListener(_handleChanged);
    super.dispose();
  }

  Future<void> _loadProgress() async {
    final request = ++_progressRequest;
    try {
      final progress = await ref
          .read(novelReadingStoreProvider)
          .readProgress(widget.pathWord);
      if (!mounted || request != _progressRequest) return;
      setState(() => _progress = progress);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'local_novel.progress',
        ),
      );
    }
  }

  void _toggleVolumeSelection(String id) {
    if (_deleting) return;
    setState(() {
      if (!_selectedVolumeIds.add(id)) _selectedVolumeIds.remove(id);
      if (_selectedVolumeIds.isEmpty) _selectionMode = false;
    });
  }

  void _selectVolume(String id) {
    if (_deleting) return;
    setState(() {
      _selectionMode = true;
      _selectedVolumeIds.add(id);
    });
  }

  void _handleChanged() {
    if (!mounted) return;
    final valid = _downloads.localVolumeIds(widget.pathWord);
    if (valid.isEmpty) {
      // 弹窗和清单写入期间可能暂时为空，等本批结果确定后再退出。
      if (_deleting ||
          _didPopAfterDeletion ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _didPopAfterDeletion = true;
      Navigator.pop(context);
      return;
    }
    _selectedVolumeIds.removeWhere((id) => !valid.contains(id));
    if (_selectedVolumeIds.isEmpty) _selectionMode = false;
    setState(() {});
  }

  Future<void> _openVolume(
    String volumeId, {
    NovelReaderTarget? target,
    bool resume = false,
  }) async {
    if (_opening || _deleting) return;
    setState(() => _opening = true);
    try {
      await context.pushNamed(
        AppRoutes.novelReader,
        pathParameters: {'pathWord': widget.pathWord, 'volumeId': volumeId},
        extra: NovelReaderExtra(
          name: _downloads.localInfo(widget.pathWord)?.name ?? '',
          cover: _downloads.localInfo(widget.pathWord)?.book.cover ?? '',
          entryIndex: target?.entryIndex ?? 0,
          initialParagraphIndex: target?.paragraphIndex ?? 0,
          resume: resume,
          preferDownloads: true,
          noDetailBelow: true,
        ),
      );
      if (mounted) await _loadProgress();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _retryVolume(String volumeId) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await _downloads.requeueVolume(widget.pathWord, volumeId);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'local_novel.retry',
        ),
      );
      if (mounted) {
        showToast(
          context,
          l10n.novelDownloadEnqueueFailed(novelErrorMessage(error)),
          isError: true,
        );
      }
      return;
    }
    if (!mounted) return;
    showToast(context, l10n.retryButton);
  }

  Future<void> _deleteSelected() async {
    if (_deleting || _selectedVolumeIds.isEmpty) return;
    final pathWord = widget.pathWord;
    final selected = List<String>.unmodifiable(_selectedVolumeIds);
    final count = selected.length;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _deleting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.novelDeleteLocalVolumesTitle),
          content: Text(l10n.novelDeleteLocalVolumesContent(count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              style: InkTheme.maybeOf(dialogContext)?.dangerButtonStyle,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || widget.pathWord != pathWord) return;

      var removed = 0;
      final failed = <String>{};
      Object? firstError;
      for (final id in selected) {
        try {
          if (await _downloads.deleteLocalVolume(pathWord, id)) removed++;
        } catch (error, stack) {
          failed.add(id);
          firstError ??= error;
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'local_novel.delete_volume',
            ),
          );
        }
      }
      if (!mounted || widget.pathWord != pathWord) return;
      _selectedVolumeIds
        ..clear()
        ..addAll(failed);
      if (failed.isEmpty) {
        showToast(context, l10n.novelDeletedVolumesToast(removed));
      } else {
        showToast(
          context,
          l10n.novelDeletedVolumesResult(
            removed,
            failed.length,
            novelErrorMessage(firstError, fallback: l10n.downloadDeleteFailed),
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        _deleting = false;
        if (widget.pathWord == pathWord) {
          _selectionMode = _selectedVolumeIds.isNotEmpty;
          _handleChanged();
        } else {
          setState(() {
            _selectionMode = false;
            _selectedVolumeIds.clear();
          });
        }
      }
    }
  }

  String? get _resumeVolumeId {
    final progress = _progress;
    if (progress == null || progress.volumeId.isEmpty) return null;
    return _downloads
            .localVolumeIds(widget.pathWord)
            .contains(progress.volumeId)
        ? progress.volumeId
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final local = _downloads.localInfo(widget.pathWord);
    if (local == null || _downloads.localVolumeIds(widget.pathWord).isEmpty) {
      return const Scaffold(body: Center(child: AppLoadingIndicator()));
    }
    final book = local.book;
    final volumes = _downloads.localVolumes(widget.pathWord);
    final readVolumeIds = {
      ...?_progress?.readVolumeIds,
      if (_progress?.volumeId.isNotEmpty == true) _progress!.volumeId,
    };
    final size = MediaQuery.sizeOf(context);
    final isWide = comicDetailUsesTwoPane(size);
    final infoSlivers = <Widget>[
      SliverToBoxAdapter(
        child: LocalNovelDetailHeader(
          title: book.name,
          authors: [
            for (final author in book.authors)
              if (author.name.trim().isNotEmpty) author.name,
          ],
          cover: local.coverPath != null && File(local.coverPath!).existsSync()
              ? CoverBrightnessFilter(
                  child: Image.file(File(local.coverPath!), fit: BoxFit.cover),
                )
              : ColoredBox(
                  color: cs.surfaceContainerHighest,
                  child: Icon(AppGlyph.novel, color: cs.onSurfaceVariant),
                ),
        ),
      ),
      if (book.brief.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Builder(
              builder: (context) {
                final expanded = _briefExpanded || isWide;
                return GestureDetector(
                  onTap: () => setState(() => _briefExpanded = !_briefExpanded),
                  child: Text(
                    book.brief,
                    maxLines: expanded ? null : 3,
                    overflow: expanded ? null : TextOverflow.ellipsis,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                );
              },
            ),
          ),
        ),
    ];

    final source = DownloadedNovelReaderSource(
      ref.read(novelDownloadStoreProvider),
    );
    final volumeGrid = NovelVolumeCatalog(
      key: ValueKey(widget.pathWord),
      groupLabel: l10n.historyModeLocal,
      volumes: [
        for (final volume in volumes)
          NovelVolumeCatalogItem(
            id: volume.id,
            name: volume.name,
            isSelected: _selectedVolumeIds.contains(volume.id),
            isRead: readVolumeIds.contains(volume.id),
            isDownloaded: local.downloaded[volume.id]?.isDownloaded == true,
            subtitle: local.downloaded[volume.id]?.needsRepair == true
                ? l10n.novelDownloadNeedsRepair
                : null,
            trailing:
                local.downloaded[volume.id]?.needsRepair == true &&
                    !_selectionMode
                ? IconButton(
                    tooltip: l10n.retryButton,
                    onPressed: () => unawaited(_retryVolume(volume.id)),
                    icon: const Icon(AppGlyph.refresh, size: AppIconSize.md),
                  )
                : null,
          ),
      ],
      loadDetail: (id) => source.loadVolumeDetail(widget.pathWord, id),
      loadImageBytes: (id, url) =>
          source.loadImageBytes(widget.pathWord, id, url),
      errorMessage: (error) => error is NovelDownloadUnavailableException
          ? l10n.novelDownloadUnavailable
          : novelErrorMessage(error),
      onChapterTap: (id, target, resume) =>
          unawaited(_openVolume(id, target: target, resume: resume)),
      onVolumeTap: _toggleVolumeSelection,
      onVolumeLongPress: _selectVolume,
      lastReadVolumeId: _progress?.volumeId,
      lastReadProgress: _progress,
      locateRevision: _progressRequest,
      selectionMode: _selectionMode,
      enabled: !_opening,
      bottomPadding: _resumeVolumeId == null
          ? AppSpacing.xxl
          : 80 *
                MediaQuery.textScalerOf(
                  context,
                ).scale(1).clamp(1.0, double.infinity),
      gridItemBuilder: (_, item) {
        final volume = volumes.firstWhere((volume) => volume.id == item.id);
        final selected = _selectedVolumeIds.contains(volume.id);
        final info = local.downloaded[volume.id];
        final needsRepair = info?.needsRepair == true;
        final card = ChapterCard(
          name: volume.name,
          subtitle: needsRepair
              ? l10n.novelDownloadNeedsRepair
              : info == null || info.total <= 1
              ? null
              : '${info.completed}/${info.total}',
          isSelected: selected,
          isLastRead: _progress?.volumeId == volume.id,
          isRead: readVolumeIds.contains(volume.id),
          isDownloaded: info?.isDownloaded == true,
          onTap: () => _selectionMode
              ? _toggleVolumeSelection(volume.id)
              : unawaited(_openVolume(volume.id)),
          onLongPress: () => _selectVolume(volume.id),
        );
        if (!needsRepair || _selectionMode) return card;
        // 待修复的卷不能阅读，只能重下；保留卡片角上的明确入口。
        return Stack(
          children: [
            card,
            Positioned(
              left: 0,
              top: 0,
              child: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: l10n.retryButton,
                onPressed: () => unawaited(_retryVolume(volume.id)),
                icon: Icon(
                  AppGlyph.refresh,
                  size: AppIconSize.md,
                  color: cs.primary,
                ),
              ),
            ),
          ],
        );
      },
    );

    final resumeVolumeId = _resumeVolumeId;
    final progress = _progress;
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(
          _selectionMode
              ? l10n.selectedCount(
                  _selectedVolumeIds.length,
                  l10n.novelVolumeUnit,
                )
              : book.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_selectionMode)
            IconButton(
              onPressed: () => context.pushNamed(
                AppRoutes.novelDetail,
                pathParameters: {'pathWord': widget.pathWord},
              ),
              icon: const Icon(AppGlyph.region),
              tooltip: l10n.viewOnlineDetail,
            ),
          if (!_selectionMode)
            IconButton(
              onPressed: () => setState(() => _selectionMode = true),
              icon: const Icon(AppGlyph.checklist),
              tooltip: l10n.novelManageVolumes,
            ),
          if (_selectionMode) ...[
            IconButton(
              onPressed: _deleting
                  ? null
                  : () => setState(() {
                      _selectedVolumeIds
                        ..clear()
                        ..addAll(volumes.map((volume) => volume.id));
                    }),
              icon: const Icon(AppGlyph.selectAll),
              tooltip: l10n.selectAll,
            ),
            IconButton(
              onPressed: _deleting || _selectedVolumeIds.isEmpty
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
                      _selectedVolumeIds.clear();
                    }),
              icon: const Icon(AppGlyph.close),
              tooltip: l10n.cancelButton,
            ),
          ],
        ],
      ),
      body: LocalNovelDetailLayout(
        infoSlivers: infoSlivers,
        volumeSlivers: [volumeGrid],
        resumeButton: resumeVolumeId == null || progress == null
            ? null
            : LocalNovelResumeButton(
                heroTag: 'local_novel_continue_reading',
                locationName:
                    _downloads
                        .localVolumeInfo(widget.pathWord, resumeVolumeId)
                        ?.volume
                        .name ??
                    '',
                progress: progress,
                onPressed: () =>
                    unawaited(_openVolume(resumeVolumeId, resume: true)),
              ),
      ),
    );
  }
}

/// 兼容旧的独立入口：单独打开本地轻小说列表。
class LocalNovelsStandalonePage extends StatelessWidget {
  const LocalNovelsStandalonePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.novelLocalTitle),
      ),
      body: const LocalNovelsPage(),
    );
  }
}
