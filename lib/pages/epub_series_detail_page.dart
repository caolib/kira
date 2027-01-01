import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/novel/novel_api.dart' show novelErrorMessage;
import '../l10n/app_localizations.dart';
import '../models/novel_reader_rich.dart';
import '../models/novel_reading_progress.dart';
import '../providers/epub_providers.dart';
import '../providers/novel_providers.dart';
import '../repositories/epub_library.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/novel_bookmark_store.dart';
import '../utils/novel_chapter_display.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/book_brief.dart';
import '../widgets/comic_info_chips.dart';
import '../widgets/epub_cover.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/local_novel_detail_layout.dart';
import '../widgets/novel_volume_catalog.dart';
import '../widgets/novel_widgets.dart';
import '../widgets/section_header.dart';
import 'comic_detail_page.dart' show ChapterCard, comicDetailUsesTwoPane;
import 'epub_library/epub_book_actions.dart';
import 'epub_library/epub_group_actions.dart';

enum _EpubGroupAction { rename, reorder }

/// EPUB 作品详情：按卷展示，阅读和删除仍以各自的原始文件 ID 为准。
class EpubSeriesDetailPage extends ConsumerStatefulWidget {
  const EpubSeriesDetailPage({super.key, required this.bookId});

  final String bookId;

  @override
  ConsumerState<EpubSeriesDetailPage> createState() => _EpubSeriesDetailState();
}

class _EpubSeriesDetailState extends ConsumerState<EpubSeriesDetailPage> {
  late String? _lookupBookId = widget.bookId;
  Map<String, NovelReadingProgress?> _progressByBook = const {};
  int _progressRequest = 0;
  bool _opening = false;
  bool _manageVolumes = false;
  bool _deleting = false;
  bool _grouping = false;
  bool get _busy =>
      _deleting || _grouping || ref.read(epubBookGroupsProvider).isLoading;
  final Set<String> _selectedBookIds = {};
  String? _descriptionBookId;

  @override
  void initState() {
    super.initState();
    ref.listenManual(epubBookGroupsProvider, (_, next) {
      if (next.isLoading) return;
      final groups = next.asData?.value;
      if (groups == null) return;
      if (_manageVolumes) _pruneSelection(groups);
      if (_groupFor(groups) case final group?) {
        unawaited(_loadProgress(group.books));
      }
    }, fireImmediately: true);
  }

  @override
  void didUpdateWidget(covariant EpubSeriesDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId == widget.bookId) return;
    _lookupBookId = widget.bookId;
    _progressRequest++;
    _progressByBook = const {};
    _manageVolumes = false;
    _selectedBookIds.clear();
    _descriptionBookId = null;
    if (_groupFor(ref.read(epubBookGroupsProvider).asData?.value)
        case final group?) {
      unawaited(_loadProgress(group.books));
    }
  }

  EpubBookGroup? _groupFor(List<EpubBookGroup>? groups) {
    final id = _lookupBookId;
    if (id == null || groups == null) return null;
    return groups
        .where((group) => group.books.any((book) => book.id == id))
        .firstOrNull;
  }

  void _pruneSelection(List<EpubBookGroup> groups) {
    final group = _groupFor(groups);
    if (group == null) return;
    final ids = {for (final book in group.books) book.id};
    if (_selectedBookIds.every(ids.contains)) return;
    setState(() => _selectedBookIds.removeWhere((id) => !ids.contains(id)));
  }

  Future<void> _loadProgress(List<EpubBook> books) async {
    final request = ++_progressRequest;
    try {
      final store = ref.read(novelReadingStoreProvider);
      final records = await Future.wait([
        for (final book in books) store.readProgress(book.id),
      ]);
      if (!mounted || request != _progressRequest) return;
      setState(() {
        _progressByBook = {
          for (final (index, book) in books.indexed) book.id: records[index],
        };
      });
    } catch (error, stack) {
      _warn(error, stack, 'progress');
    }
  }

  Future<void> _openBook(
    EpubBook book, {
    NovelReaderTarget? target,
    bool resume = true,
  }) async {
    if (_opening || _busy) return;
    setState(() => _opening = true);
    try {
      if (target == null) {
        await openEpubBook(context, book);
      } else {
        await context.pushNamed<void>(
          AppRoutes.novelReader,
          pathParameters: {
            'pathWord': book.id,
            'volumeId': EpubLibrary.volumeId,
          },
          extra: NovelReaderExtra(
            name: book.title,
            entryIndex: target.entryIndex,
            initialParagraphIndex: target.paragraphIndex,
            resume: resume,
          ),
        );
      }
      if (!mounted) return;
      if (_groupFor(ref.read(epubBookGroupsProvider).asData?.value)
          case final group?) {
        await _loadProgress(group.books);
      }
    } catch (error, stack) {
      _warn(error, stack, 'open');
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _editGroup(EpubBookGroup group, _EpubGroupAction action) async {
    if (_busy || _opening) return;
    final store = ref.read(epubGroupingStoreProvider);
    setState(() => _grouping = true);
    try {
      switch (action) {
        case _EpubGroupAction.rename:
          final title = await editEpubGroupName(context, groups: [group]);
          if (title == null || !mounted) return;
          await store.renameGroup(group, title);
        case _EpubGroupAction.reorder:
          final ids = await reorderEpubVolumes(context, group);
          if (ids == null || !mounted) return;
          await store.reorderGroup(group, ids);
      }
    } catch (error, stack) {
      _warn(error, stack, 'edit_group');
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _grouping = false);
    }
  }

  Future<void> _detachSelected(EpubBookGroup group) async {
    if (_busy || _opening || _selectedBookIds.isEmpty) return;
    final ids = Set<String>.of(_selectedBookIds);
    final store = ref.read(epubGroupingStoreProvider);
    setState(() => _grouping = true);
    try {
      final confirmed = await confirmEpubVolumesDetach(context, ids.length);
      if (!confirmed || !mounted) return;
      await store.detachBooks(group, ids);
      if (!mounted) return;
      setState(() {
        _lookupBookId =
            group.books
                .where((book) => !ids.contains(book.id))
                .firstOrNull
                ?.id ??
            group.books.first.id;
        _manageVolumes = false;
        _selectedBookIds.clear();
      });
      showToast(
        context,
        AppLocalizations.of(context)!.epubDetachVolumesSuccess(ids.length),
      );
    } catch (error, stack) {
      _warn(error, stack, 'detach');
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _grouping = false);
    }
  }

  Future<void> _deleteSelected(EpubBookGroup group) async {
    if (_busy || _opening) return;
    final selectedIds = Set<String>.of(_selectedBookIds);
    final books = group.books
        .where((book) => selectedIds.contains(book.id))
        .toList();
    if (books.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final invalidate = ref.read(epubLibraryInvalidatorProvider);
    final library = ref.read(epubLibraryProvider);
    final removed = <String>{};
    final failures = <(String, String)>[];
    var confirmed = false;
    setState(() => _deleting = true);
    try {
      final choice = await confirmEpubVolumesDeletion(
        context,
        books.length,
        hasLinks: books.any((book) => book.isLinked),
      );
      if (choice == null || !mounted) return;
      confirmed = true;
      for (final book in books) {
        try {
          await library.deleteBook(
            book.id,
            deleteOriginal:
                book.isLinked && choice == EpubDeletion.withOriginal,
          );
          removed.add(book.id);
        } catch (error, stack) {
          _warn(error, stack, 'delete');
          failures.add((book.title, epubErrorMessage(error, l10n: l10n)));
        }
      }
    } catch (error, stack) {
      _warn(error, stack, 'delete');
      if (mounted) _showError(error);
    } finally {
      if (removed.isNotEmpty) invalidate(removed);
      if (mounted) {
        setState(() {
          _deleting = false;
          if (confirmed) {
            _manageVolumes = false;
            _selectedBookIds.clear();
          }
          // 归组是实时计算的，删掉入口卷后用仍在库中的卷查找当前系列。
          final survivors = group.books
              .where((book) => !removed.contains(book.id))
              .toList();
          if (_lookupBookId == null || removed.contains(_lookupBookId)) {
            _lookupBookId = survivors.firstOrNull?.id;
          }
        });
      }
    }
    if (!mounted || !confirmed) return;
    final currentL10n = AppLocalizations.of(context)!;
    if (failures.isNotEmpty) {
      await showEpubBatchFailures(
        context,
        currentL10n.epubDeleteVolumesBatchFailure(
          books.length,
          failures.length,
        ),
        failures,
      );
    } else if (removed.isNotEmpty) {
      showToast(context, currentL10n.epubDeleteVolumesSuccess(removed.length));
    }
    if (mounted &&
        _lookupBookId == null &&
        ModalRoute.isCurrentOf(context) == true &&
        context.canPop()) {
      context.pop();
    }
  }

  void _showError(Object error) {
    final l10n = AppLocalizations.of(context)!;
    showToast(context, epubErrorMessage(error, l10n: l10n), isError: true);
  }

  void _toggleBook(String id) {
    if (_busy || _opening) return;
    setState(() {
      _manageVolumes = true;
      if (!_selectedBookIds.add(id)) _selectedBookIds.remove(id);
    });
  }

  void _selectBook(String id) {
    if (_busy || _opening) return;
    setState(() {
      _manageVolumes = true;
      _selectedBookIds.add(id);
    });
  }

  void _clearSelection() {
    if (_busy) return;
    setState(() {
      _manageVolumes = false;
      _selectedBookIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(epubBookGroupsProvider);
    if (_lookupBookId == null) return _missingBook(l10n);
    if (state.isLoading) {
      return Scaffold(
        appBar: AppBar(
          leading: AppBackButton.implied(context),
          title: Text(l10n.epubLibraryTitle),
        ),
        body: const Center(child: AppLoadingIndicator()),
      );
    }
    if (state.error case final error?) {
      return Scaffold(
        appBar: AppBar(
          leading: AppBackButton.implied(context),
          title: Text(l10n.epubLibraryTitle),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ErrorRetryView(
              icon: AppGlyph.errorOutline,
              message: epubErrorMessage(error, l10n: l10n),
              onRetry: () => ref.invalidate(epubBookGroupsProvider),
            ),
          ),
        ),
      );
    }
    final group = _groupFor(state.asData?.value);
    return group == null ? _missingBook(l10n) : _detail(group, l10n);
  }

  Widget _missingBook(AppLocalizations l10n) => Scaffold(
    appBar: AppBar(
      leading: AppBackButton.implied(context),
      title: Text(l10n.epubLibraryTitle),
    ),
    body: SafeArea(
      child: NovelEmptyView(
        message: l10n.epubErrorNotFound,
        action: FilledButton.tonal(
          onPressed: () => context.goNamed(
            AppRoutes.bookshelf,
            queryParameters: {'type': 'local'},
          ),
          child: Text(l10n.epubLibraryTitle),
        ),
      ),
    ),
  );

  Widget _infoSection({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
    bool showHeader = true,
  }) {
    final tt = Theme.of(context).textTheme;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader) ...[
              SectionHeader(
                title: title,
                icon: icon,
                titleStyle: tt.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                trailing: trailing,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            child,
          ],
        ),
      ),
    );
  }

  Widget _descriptionSource(
    EpubBook book,
    List<EpubBook> descriptions,
    EpubBookGroup group,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final label = epubVolumeLabel(book, group, l10n);
    final style = AppTypography.meta(
      theme.textTheme,
    )?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (descriptions.length == 1) {
      return Flexible(
        flex: 2,
        child: Semantics(
          label: l10n.epubVolumeDescription(label),
          excludeSemantics: true,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      );
    }
    return Flexible(
      flex: 2,
      child: PopupMenuButton<String>(
        tooltip: l10n.epubSelectDescriptionVolume,
        initialValue: book.id,
        position: PopupMenuPosition.under,
        onSelected: (id) => setState(() => _descriptionBookId = id),
        itemBuilder: (_) => [
          for (final entry in descriptions)
            PopupMenuItem<String>(
              key: ValueKey('epub-description-option-${entry.id}'),
              value: entry.id,
              child: Semantics(
                checked: entry.id == book.id,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(entry.id == book.id ? AppGlyph.check : null),
                  title: Text(
                    epubVolumeLabel(entry, group, l10n),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  AppGlyph.expand,
                  size: AppIconSize.sm,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _volumeProgressLabel(String id, AppLocalizations l10n) {
    if (!_progressByBook.containsKey(id)) return null;
    final progress = _progressByBook[id];
    if (progress == null) return l10n.epubUnread;
    final percent = localNovelProgressPercent(progress);
    return percent == null ? l10n.epubRead : l10n.epubReadingProgress(percent);
  }

  Widget _detail(EpubBookGroup group, AppLocalizations l10n) {
    final books = group.books;
    final booksById = {for (final book in books) book.id: book};
    final source = ref.watch(epubReaderSourceProvider);
    final enabled = !_busy && !_opening;
    final selectedBooks = books
        .where((book) => _selectedBookIds.contains(book.id))
        .toList();
    final allSelected =
        books.isNotEmpty && selectedBooks.length == books.length;
    EpubBook? latest;
    NovelReadingProgress? latestProgress;
    for (final book in books) {
      final progress = _progressByBook[book.id];
      if (progress != null &&
          (latestProgress == null ||
              progress.updatedAt.isAfter(latestProgress.updatedAt))) {
        latest = book;
        latestProgress = progress;
      }
    }
    final byline = epubGroupAuthor(group);
    final descriptions = books
        .where((book) => book.description?.trim().isNotEmpty == true)
        .toList();
    final descriptionBook =
        descriptions
            .where((book) => book.id == _descriptionBookId)
            .firstOrNull ??
        descriptions.firstOrNull;
    final publishers = books
        .map((book) => book.publisher?.trim())
        .nonNulls
        .where((publisher) => publisher.isNotEmpty)
        .toSet();
    final resumeBook = latest;
    var resumeLocation = l10n.novelContinueReading;
    if (resumeBook != null && latestProgress != null) {
      final detail = ref.watch(epubHistoryIndexProvider(resumeBook.id)).value;
      final chapter = detail == null
          ? latestProgress.chapterName
          : epubChapterName(
              detail,
              entryIndex: latestProgress.entryIndex,
              paragraphIndex: latestProgress.paragraphIndex,
            );
      final location = novelHistoryLocation(
        bookName: resumeBook.title,
        volumeName: resumeBook.title,
        chapterName: chapter,
      );
      if (location.isNotEmpty) resumeLocation = location;
    }
    final theme = Theme.of(context);
    final resume =
        !_manageVolumes && resumeBook != null && latestProgress != null
        ? LocalNovelResumeButton(
            heroTag: 'epub_series_continue_reading',
            locationName: resumeLocation,
            progress: latestProgress,
            onPressed: () => unawaited(_openBook(resumeBook)),
          )
        : null;

    return PopScope<Object?>(
      canPop: !_manageVolumes,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _manageVolumes && !_busy) _clearSelection();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: AppBackButton.implied(context),
          title: Text(
            _manageVolumes
                ? l10n.selectedCount(selectedBooks.length, l10n.novelVolumeUnit)
                : group.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (!_manageVolumes) ...[
              _EpubBookmarkButton(books: books, enabled: !_busy),
              IconButton(
                tooltip: l10n.novelManageVolumes,
                onPressed: _busy
                    ? null
                    : () => setState(() => _manageVolumes = true),
                icon: const Icon(AppGlyph.checklist),
              ),
              PopupMenuButton<_EpubGroupAction>(
                icon: const Icon(AppGlyph.moreHorizRounded),
                tooltip: l10n.moreButton,
                enabled: !_busy,
                onSelected: (action) => unawaited(_editGroup(group, action)),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _EpubGroupAction.rename,
                    child: Text(l10n.epubRenameGroup),
                  ),
                  if (books.length > 1)
                    PopupMenuItem(
                      value: _EpubGroupAction.reorder,
                      child: Text(l10n.epubReorderVolumes),
                    ),
                ],
              ),
            ] else ...[
              IconButton(
                tooltip: allSelected
                    ? l10n.downloadQueueDeselectAll
                    : l10n.selectAll,
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _selectedBookIds.clear();
                        if (!allSelected) {
                          _selectedBookIds.addAll(books.map((book) => book.id));
                        }
                      }),
                icon: Icon(
                  allSelected ? AppGlyph.deselect : AppGlyph.selectAll,
                ),
              ),
              IconButton(
                tooltip: l10n.epubDetachVolumes,
                onPressed:
                    _busy ||
                        selectedBooks.isEmpty ||
                        (books.length < 2 && !group.isManual)
                    ? null
                    : () => unawaited(_detachSelected(group)),
                icon: const Icon(AppGlyph.callSplitOutlined),
              ),
              IconButton(
                tooltip: l10n.deleteButton,
                color: InkTheme.maybeOf(context)?.danger,
                onPressed: _busy || selectedBooks.isEmpty
                    ? null
                    : () => unawaited(_deleteSelected(group)),
                icon: const Icon(AppGlyph.delete),
              ),
              IconButton(
                tooltip: l10n.cancelButton,
                onPressed: _busy ? null : _clearSelection,
                icon: const Icon(AppGlyph.close),
              ),
            ],
          ],
        ),
        body: SafeArea(
          top: false,
          child: LocalNovelDetailLayout(
            infoSlivers: [
              SliverToBoxAdapter(
                child: LocalNovelDetailHeader(
                  title: group.title,
                  authors: byline
                      .split('、')
                      .map((name) => name.trim())
                      .where((name) => name.isNotEmpty)
                      .toList(),
                  cover: EpubCover(bookId: books.first.id),
                  metadataTags: [
                    for (final publisher in publishers)
                      Semantics(
                        label: l10n.epubPublisher(publisher),
                        excludeSemantics: true,
                        child: Tooltip(
                          message: l10n.epubPublisher(publisher),
                          excludeFromSemantics: true,
                          child: InfoChip(
                            icon: AppGlyph.businessOutlined,
                            label: publisher,
                            color: theme.colorScheme.primaryContainer,
                            textColor: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (descriptionBook != null)
                _infoSection(
                  title: l10n.epubDescriptionTitle,
                  icon: AppGlyph.subject,
                  showHeader: books.length > 1,
                  trailing: books.length == 1
                      ? null
                      : _descriptionSource(
                          descriptionBook,
                          descriptions,
                          group,
                          l10n,
                        ),
                  child: _EpubBookBrief(
                    key: ValueKey('epub-description-${descriptionBook.id}'),
                    text: descriptionBook.description!.trim(),
                    autoExpanded: comicDetailUsesTwoPane(
                      MediaQuery.sizeOf(context),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
            ],
            volumeSlivers: [
              NovelVolumeCatalog(
                key: ValueKey('epub-volume-catalog-${group.key}'),
                groupLabel: l10n.historyModeLocal,
                volumes: [
                  for (final book in books)
                    NovelVolumeCatalogItem(
                      id: book.id,
                      name: epubVolumeLabel(book, group, l10n),
                      subtitle: _volumeProgressLabel(book.id, l10n),
                      isRead: _progressByBook[book.id] != null,
                      isSelected: _selectedBookIds.contains(book.id),
                    ),
                ],
                loadDetail: (id) =>
                    source.loadVolumeDetail(id, EpubLibrary.volumeId),
                loadImageBytes: (id, url) =>
                    source.loadImageBytes(id, EpubLibrary.volumeId, url),
                errorMessage: (error) => epubErrorMessage(error, l10n: l10n),
                onChapterTap: (id, target, resume) => unawaited(
                  _openBook(booksById[id]!, target: target, resume: resume),
                ),
                lastReadVolumeId: resumeBook?.id,
                lastReadProgress: latestProgress,
                locateRevision: _progressRequest,
                selectionMode: _manageVolumes,
                enabled: enabled,
                onVolumeTap: _manageVolumes ? _toggleBook : null,
                onVolumeLongPress: _selectBook,
                // 留出滚动空间，使末行卷卡可以滚到续读按钮上方。
                bottomPadding: resume == null ? AppSpacing.xxl : 80,
                gridItemBuilder: (_, item) {
                  final book = booksById[item.id]!;
                  return ChapterCard(
                    key: ValueKey(book.id),
                    name: item.name,
                    subtitle: item.subtitle,
                    isSelected: item.isSelected,
                    isLastRead: resumeBook?.id == book.id,
                    isRead: item.isRead,
                    isDownloaded: item.isDownloaded,
                    onTap: !enabled
                        ? null
                        : () {
                            if (_manageVolumes) {
                              _toggleBook(book.id);
                            } else {
                              unawaited(_openBook(book));
                            }
                          },
                    onLongPress: !enabled || _manageVolumes
                        ? null
                        : () => _selectBook(book.id),
                  );
                },
              ),
            ],
            resumeButton: resume,
          ),
        ),
      ),
    );
  }
}

class _EpubBookmarkButton extends ConsumerStatefulWidget {
  const _EpubBookmarkButton({required this.books, required this.enabled});

  final List<EpubBook> books;
  final bool enabled;

  @override
  ConsumerState<_EpubBookmarkButton> createState() =>
      _EpubBookmarkButtonState();
}

class _EpubBookmarkButtonState extends ConsumerState<_EpubBookmarkButton> {
  late final NovelBookmarkStore _store = ref.read(novelBookmarkStoreProvider);
  bool _loading = true;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _store.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      await _store.ensureLoaded();
    } catch (error, stack) {
      _warn(error, stack, 'bookmark_load');
      if (mounted) {
        showToast(context, novelErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (_loading || _updating || !widget.enabled) return;
    final l10n = AppLocalizations.of(context)!;
    final books = List<EpubBook>.of(widget.books);
    final ids = books.map((book) => book.id).toSet();
    setState(() => _updating = true);
    try {
      await _store.ensureLoaded();
      if (!mounted) return;
      final removing = ids.any(_store.hasGroup);
      if (removing) {
        final count = _store.bookmarks
            .where((bookmark) => ids.contains(bookmark.pathWord))
            .length;
        if (count > 0) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(l10n.bookmarkRemove),
              content: Text(l10n.bookmarkRemoveGroupContent(count)),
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
          if (confirmed != true || !mounted) return;
        }
        await _store.removeGroups(ids);
      } else {
        final book = books.first;
        await _store.addGroup(pathWord: book.id, name: book.title);
      }
      if (!mounted || ids.any(_store.hasGroup) == removing) return;
      showToast(context, removing ? l10n.bookmarkRemoved : l10n.bookmarkAdded);
    } catch (error, stack) {
      _warn(error, stack, 'bookmark_update');
      if (mounted) {
        showToast(
          context,
          l10n.bookmarksUpdateFailedDetail(novelErrorMessage(error)),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final grouped = widget.books.any((book) => _store.hasGroup(book.id));
    return IconButton(
      key: const ValueKey('epub_series_bookmark'),
      tooltip: grouped ? l10n.bookmarkRemove : l10n.bookmarkAdd,
      icon: Icon(grouped ? AppGlyph.bookmarkAdded : AppGlyph.bookmarkAdd),
      onPressed: _loading || _updating || !widget.enabled
          ? null
          : () => unawaited(_toggle()),
    );
  }
}

class _EpubBookBrief extends StatefulWidget {
  const _EpubBookBrief({
    super.key,
    required this.text,
    required this.autoExpanded,
  });

  final String text;
  final bool autoExpanded;

  @override
  State<_EpubBookBrief> createState() => _EpubBookBriefState();
}

class _EpubBookBriefState extends State<_EpubBookBrief> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _EpubBookBrief oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _expanded = false;
  }

  @override
  Widget build(BuildContext context) => BookBrief(
    text: widget.text,
    expanded: _expanded || widget.autoExpanded,
    onToggle: () => setState(() => _expanded = !_expanded),
  );
}

void _warn(Object error, StackTrace stack, String action) {
  unawaited(
    AppLogger.instance.recordWarning(
      error,
      stackTrace: stack,
      source: 'epub_series.$action',
    ),
  );
}
