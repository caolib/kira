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

part 'epub_series_detail/epub_series_info.dart';
part 'epub_series_detail/epub_series_toolbar.dart';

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

  void _selectDescription(String id) => setState(() => _descriptionBookId = id);

  void _startSelection() => setState(() => _manageVolumes = true);

  void _setAllSelected(List<EpubBook> books, bool selected) {
    setState(() {
      _selectedBookIds.clear();
      if (selected) _selectedBookIds.addAll(books.map((book) => book.id));
    });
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
    Widget libraryPage(Widget body) => Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.epubLibraryTitle),
      ),
      body: body,
    );

    if (_lookupBookId != null) {
      if (state.isLoading) {
        return libraryPage(const Center(child: AppLoadingIndicator()));
      }
      if (state.error case final error?) {
        return libraryPage(
          SafeArea(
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
      if (_groupFor(state.asData?.value) case final group?) {
        return _detail(group, l10n);
      }
    }
    return libraryPage(
      SafeArea(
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
  }

  String? _volumeProgressLabel(String id, AppLocalizations l10n) {
    if (!_progressByBook.containsKey(id)) return null;
    final progress = _progressByBook[id];
    if (progress == null) return l10n.epubUnread;
    final percent = localNovelProgressPercent(progress);
    return percent == null ? l10n.epubRead : l10n.epubReadingProgress(percent);
  }

  Widget? _resumeButton(
    EpubBook? book,
    NovelReadingProgress? progress,
    AppLocalizations l10n,
  ) {
    if (book == null || progress == null) return null;
    // 管理模式只隐藏按钮，仍订阅最近卷的章节索引并按段落锚点解析。
    final detail = ref.watch(epubHistoryIndexProvider(book.id)).value;
    final chapter = detail == null
        ? progress.chapterName
        : epubChapterName(
            detail,
            entryIndex: progress.entryIndex,
            paragraphIndex: progress.paragraphIndex,
          );
    final location = novelHistoryLocation(
      bookName: book.title,
      volumeName: book.title,
      chapterName: chapter,
    );
    if (_manageVolumes) return null;
    return LocalNovelResumeButton(
      heroTag: 'epub_series_continue_reading',
      locationName: location.isEmpty ? l10n.novelContinueReading : location,
      progress: progress,
      onPressed: () => unawaited(_openBook(book)),
    );
  }

  Widget _detail(EpubBookGroup group, AppLocalizations l10n) {
    final books = group.books;
    final booksById = {for (final book in books) book.id: book};
    final source = ref.watch(epubReaderSourceProvider);
    final enabled = !_busy && !_opening;
    EpubBook? resumeBook;
    NovelReadingProgress? latestProgress;
    for (final book in books) {
      final progress = _progressByBook[book.id];
      if (progress != null &&
          (latestProgress == null ||
              progress.updatedAt.isAfter(latestProgress.updatedAt))) {
        resumeBook = book;
        latestProgress = progress;
      }
    }
    final resume = _resumeButton(resumeBook, latestProgress, l10n);

    final appBar = _detailAppBar(group, l10n);
    final infoSlivers = _infoSlivers(group, l10n);
    final catalog = NovelVolumeCatalog(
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
      loadDetail: (id) => source.loadVolumeDetail(id, EpubLibrary.volumeId),
      loadImageBytes: (id, url) =>
          source.loadImageBytes(id, EpubLibrary.volumeId, url),
      errorMessage: (error) => epubErrorMessage(error, l10n: l10n),
      onChapterTap: (id, target, resume) =>
          unawaited(_openBook(booksById[id]!, target: target, resume: resume)),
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
    );

    return PopScope<Object?>(
      canPop: !_manageVolumes,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _manageVolumes && !_busy) _clearSelection();
      },
      child: Scaffold(
        appBar: appBar,
        body: SafeArea(
          top: false,
          child: LocalNovelDetailLayout(
            infoSlivers: infoSlivers,
            volumeSlivers: [catalog],
            resumeButton: resume,
          ),
        ),
      ),
    );
  }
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
