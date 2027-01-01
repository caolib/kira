import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../models/novel.dart';
import '../providers/epub_providers.dart';
import '../repositories/epub_library.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/branch_bottom_slack.dart';
import '../widgets/epub_cover.dart';
import '../widgets/epub_import_fab.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/novel_widgets.dart';
import 'epub_library/epub_book_actions.dart';
import 'epub_library/epub_group_actions.dart';

enum _LibraryActivity {
  picking,
  importing,
  confirmingDeletion,
  deleting,
  grouping,
}

class EpubLibraryPage extends ConsumerStatefulWidget {
  const EpubLibraryPage({
    super.key,
    this.shelfBuilder,
    this.sectionExpanded = true,
  });

  /// Places the EPUB sliver and its FAB in the shared bookshelf viewport.
  final Widget Function(BuildContext context, Widget sliver, Widget? fab)?
  shelfBuilder;
  final bool sectionExpanded;

  @override
  ConsumerState<EpubLibraryPage> createState() => _EpubLibraryPageState();
}

class _EpubLibraryPageState extends ConsumerState<EpubLibraryPage> {
  final Set<String> _selectedKeys = {};
  bool _selectionMode = false;
  bool _opening = false;
  _LibraryActivity? _activity;
  int _imported = 0;
  int _importTotal = 0;

  bool get _busy =>
      _activity != null || ref.read(epubBookGroupsProvider).isLoading;

  Future<void> _importBooks() async {
    if (_busy || (_selectionMode && widget.sectionExpanded)) return;
    final l10n = AppLocalizations.of(context)!;
    final invalidate = ref.read(epubLibraryInvalidatorProvider);
    final library = ref.read(epubLibraryProvider);
    final imported = <String>{};
    final failures = <(String, String)>[];
    var picked = const <EpubFileSelection>[];
    setState(() {
      _activity = _LibraryActivity.picking;
      _imported = 0;
      _importTotal = 0;
    });
    try {
      picked = await library.linkedSources.pick(l10n.epubImportBook);
      if (picked.isEmpty || !mounted) return;
      final mode = await chooseEpubImportMode(
        context,
        library.linkedSources.supported,
      );
      if (mode == null || !mounted) return;
      setState(() {
        _activity = _LibraryActivity.importing;
        _importTotal = picked.length;
      });
      for (final file in picked) {
        try {
          if (!file.name.toLowerCase().endsWith('.epub')) {
            failures.add((file.name, l10n.epubUnsupportedFile));
            continue;
          }
          final book = await library.importSelection(
            file,
            linked: mode == EpubImportMode.link,
          );
          if (book == null) {
            failures.add((file.name, l10n.epubSourceFileUnavailable));
            continue;
          }
          imported.add(book.id);
          if (book.isLinked != (mode == EpubImportMode.link)) {
            failures.add((file.name, l10n.epubImportModeConflict));
          }
        } catch (error, stack) {
          _warn(error, stack, 'import');
          failures.add((file.name, epubErrorMessage(error, l10n: l10n)));
        } finally {
          if (mounted) setState(() => _imported++);
        }
      }
    } catch (error, stack) {
      _warn(error, stack, 'pick');
      if (mounted) _showError(error);
    } finally {
      try {
        await library.linkedSources.discardSelection([
          for (final file in picked) ?file.ticket,
        ]);
      } catch (error, stack) {
        _warn(error, stack, 'discard_selection');
      }
      if (imported.isNotEmpty) invalidate(imported);
      if (mounted) setState(() => _activity = null);
    }
    if (mounted && failures.isNotEmpty) {
      await _showBatchFailures(
        AppLocalizations.of(
          context,
        )!.epubImportBatchFailure(picked.length, failures.length),
        failures,
      );
    }
  }

  Future<void> _showBatchFailures(
    String title,
    List<(String, String)> failures,
  ) {
    final l10n = AppLocalizations.of(context)!;
    if (!TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) != true) {
      showToast(context, '$title\n${failures.first.$2}', isError: true);
      return Future.value();
    }
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (name, reason) in failures)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text('$name\n$reason'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.closeButton),
          ),
        ],
      ),
    );
  }

  Future<void> _openGroup(EpubBookGroup group) async {
    if (_busy || _opening || _selectionMode) return;
    _opening = true;
    try {
      final book = group.books.first;
      await context.pushNamed<void>(
        AppRoutes.epubSeries,
        pathParameters: {'bookId': book.id},
      );
    } catch (error, stack) {
      _warn(error, stack, 'open');
      if (mounted) _showError(error);
    } finally {
      _opening = false;
    }
  }

  void _clearSelection() {
    _selectionMode = false;
    _selectedKeys.clear();
  }

  void _toggleSelection(String key) {
    if (_busy) return;
    setState(() {
      if (!_selectedKeys.add(key)) _selectedKeys.remove(key);
    });
  }

  void _toggleSelectAll(List<EpubBookGroup> groups, bool allSelected) {
    if (_busy) return;
    setState(() {
      _selectedKeys.clear();
      if (!allSelected) _selectedKeys.addAll(groups.map((group) => group.key));
    });
  }

  Future<void> _mergeWorks(List<EpubBookGroup> works) async {
    if (_busy || _opening || works.length < 2) return;
    final store = ref.read(epubGroupingStoreProvider);
    setState(() => _activity = _LibraryActivity.grouping);
    try {
      final title = await editEpubGroupName(context, groups: works);
      if (title == null || !mounted) return;
      await store.mergeGroups(works, title: title);
      if (!mounted) return;
      setState(_clearSelection);
      showToast(context, AppLocalizations.of(context)!.epubMergeWorksSuccess);
    } catch (error, stack) {
      _warn(error, stack, 'merge');
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _activity = null);
    }
  }

  Future<void> _deleteWorks(List<EpubBookGroup> works) async {
    if (_busy || _opening || works.isEmpty) return;
    // Freeze the exact files before asking for confirmation. A newly imported
    // volume must not be swept into a series deletion already in progress.
    final books = [for (final work in works) ...work.books];
    final removed = <String>{};
    final failures = <(String, String)>[];
    final l10n = AppLocalizations.of(context)!;
    final library = ref.read(epubLibraryProvider);
    final invalidate = ref.read(epubLibraryInvalidatorProvider);
    setState(() => _activity = _LibraryActivity.confirmingDeletion);
    try {
      final choice = await confirmEpubWorksDeletion(
        context,
        works.length,
        hasLinks: books.any((book) => book.isLinked),
      );
      if (choice == null || !mounted) return;
      setState(() => _activity = _LibraryActivity.deleting);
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
    } finally {
      if (removed.isNotEmpty) invalidate(removed);
      if (mounted) {
        setState(() {
          if (_activity == _LibraryActivity.deleting) _clearSelection();
          _activity = null;
        });
      }
    }
    if (!mounted) return;
    final currentL10n = AppLocalizations.of(context)!;
    if (failures.isNotEmpty) {
      await _showBatchFailures(
        currentL10n.epubDeleteBatchFailure(books.length, failures.length),
        failures,
      );
    } else {
      showToast(context, currentL10n.epubDeleteWorksSuccess(works.length));
    }
  }

  void _showError(Object error) => showToast(
    context,
    epubErrorMessage(error, l10n: AppLocalizations.of(context)!),
    isError: true,
  );

  Widget _buildCard(
    EpubBookGroup group, {
    required bool busy,
    required bool reserveSubtitleLine,
  }) {
    final first = group.books.first;
    return NovelBookCard(
      key: ValueKey(group.key),
      book: NovelBook(pathWord: first.id, name: group.title),
      subtitle: epubGroupAuthor(group),
      cover: EpubCover(bookId: first.id, withSurface: true),
      reserveSubtitleLine: reserveSubtitleLine,
      selected: _selectionMode ? _selectedKeys.contains(group.key) : null,
      onTap: busy
          ? null
          : _selectionMode
          ? () => _toggleSelection(group.key)
          : () => unawaited(_openGroup(group)),
      onLongPress: busy || _selectionMode || _opening
          ? null
          : () => setState(() {
              _selectionMode = true;
              _selectedKeys.add(group.key);
            }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(epubBookGroupsProvider);
    ref.listen(epubBookGroupsProvider, (_, next) {
      if (!_selectionMode || next.isLoading || next.asData == null) return;
      final keys = next.requireValue.map((group) => group.key).toSet();
      setState(() {
        if (keys.isEmpty) {
          _clearSelection();
        } else {
          _selectedKeys.removeWhere((key) => !keys.contains(key));
        }
      });
    });
    final groups = state.value ?? const [];
    final reserveSubtitleLine = groups.any(
      (group) => epubGroupAuthor(group).isNotEmpty,
    );
    final busy = state.isLoading || _activity != null;
    final selectedWorks = _selectionMode
        ? groups.where((group) => _selectedKeys.contains(group.key)).toList()
        : const <EpubBookGroup>[];
    final selectedLabel = l10n.selectedItems(selectedWorks.length);
    final allSelected =
        groups.isNotEmpty && selectedWorks.length == groups.length;
    final progressLabel = switch (_activity) {
      _LibraryActivity.importing when _importTotal > 1 =>
        l10n.epubImportBatchProgress(
          (_imported + 1).clamp(1, _importTotal),
          _importTotal,
        ),
      _LibraryActivity.importing => l10n.epubImporting,
      _LibraryActivity.deleting => l10n.epubDeleting,
      _ => null,
    };
    final width = MediaQuery.sizeOf(context).width;
    final hp = ScreenLayout.horizontalPadding(width);
    final selectionActions = <Widget>[
      if (_selectionMode) ...[
        IconButton(
          tooltip: allSelected ? l10n.downloadQueueDeselectAll : l10n.selectAll,
          onPressed: busy || state.hasError || groups.isEmpty
              ? null
              : () => _toggleSelectAll(groups, allSelected),
          icon: Icon(allSelected ? AppGlyph.deselect : AppGlyph.selectAll),
        ),
        IconButton(
          tooltip: l10n.epubMergeWorks,
          onPressed: busy || state.hasError || selectedWorks.length < 2
              ? null
              : () => unawaited(_mergeWorks(selectedWorks)),
          icon: const Icon(AppGlyph.mergeOutlined),
        ),
        IconButton(
          tooltip: l10n.deleteButton,
          color: InkTheme.maybeOf(context)?.danger,
          onPressed: busy || state.hasError || selectedWorks.isEmpty
              ? null
              : () => unawaited(_deleteWorks(selectedWorks)),
          icon: const Icon(AppGlyph.delete),
        ),
        IconButton(
          tooltip: l10n.cancelButton,
          onPressed: _activity != null ? null : () => setState(_clearSelection),
          icon: const Icon(AppGlyph.close),
        ),
      ],
    ];
    final embedded = widget.shelfBuilder != null;
    final fab = !_selectionMode || !widget.sectionExpanded
        ? EpubImportFab(
            onPressed: busy ? null : _importBooks,
            importing: _activity == _LibraryActivity.importing,
          )
        : null;
    Widget statusSliver(Widget child) => embedded
        ? SliverToBoxAdapter(child: child)
        : SliverFillRemaining(hasScrollBody: false, child: child);
    final slivers = <Widget>[
      if (_selectionMode && embedded)
        PinnedHeaderSliver(
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: hp,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  ...selectionActions,
                ],
              ),
            ),
          ),
        ),
      if (progressLabel != null)
        SliverToBoxAdapter(
          child: LinearProgressIndicator(
            value: _activity == _LibraryActivity.importing && _importTotal > 1
                ? _imported / _importTotal
                : null,
            semanticsLabel: progressLabel,
          ),
        ),
      if (state.isLoading && groups.isEmpty && progressLabel == null)
        statusSliver(const Center(child: AppLoadingIndicator()))
      else if (state.error case final error?)
        statusSliver(
          Padding(
            padding: EdgeInsets.symmetric(horizontal: hp),
            child: ErrorRetryView(
              icon: AppGlyph.errorOutline,
              message: epubErrorMessage(
                error,
                l10n: l10n,
                fallback: l10n.loadingFailed,
              ),
              onRetry: () {
                if (!busy) ref.invalidate(epubBookGroupsProvider);
              },
            ),
          ),
        )
      else if (groups.isEmpty)
        statusSliver(
          NovelEmptyView(
            message: l10n.epubEmptyLibrary,
            icon: AppGlyph.libraryBooksOutlined,
          ),
        )
      else ...[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hp, AppSpacing.sm, hp, 0),
          sliver: SliverGrid.builder(
            gridDelegate: novelBookshelfGridDelegate(
              ScreenLayout.cardExtent(width),
            ),
            itemCount: groups.length,
            itemBuilder: (_, index) => _buildCard(
              groups[index],
              busy: busy,
              reserveSubtitleLine: reserveSubtitleLine,
            ),
          ),
        ),
        if (!embedded)
          SliverToBoxAdapter(
            child: BranchBottomSlack(
              extra: fab == null ? AppSpacing.lg : EpubImportFab.bottomSlack,
            ),
          ),
      ],
    ];
    final selectingHere =
        _selectionMode &&
        widget.sectionExpanded &&
        TickerMode.valuesOf(context).enabled;
    Widget guard(Widget child) => PopScope<Object?>(
      canPop: !selectingHere,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selectingHere && _activity == null) {
          setState(_clearSelection);
        }
      },
      child: child,
    );
    if (widget.shelfBuilder case final buildShelf?) {
      return buildShelf(
        context,
        guard(SliverMainAxisGroup(slivers: slivers)),
        fab,
      );
    }
    return guard(
      Scaffold(
        appBar: AppBar(
          leading: AppBackButton.implied(context),
          title: Text(
            _selectionMode ? selectedLabel : l10n.epubLibraryTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: selectionActions,
        ),
        body: SafeArea(top: false, child: CustomScrollView(slivers: slivers)),
        floatingActionButton: fab,
      ),
    );
  }
}

void _warn(Object error, StackTrace stack, String action) {
  unawaited(
    AppLogger.instance.recordWarning(
      error,
      stackTrace: stack,
      source: 'epub_library.$action',
    ),
  );
}
