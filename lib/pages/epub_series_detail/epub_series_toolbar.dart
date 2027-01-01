part of '../epub_series_detail_page.dart';

extension _EpubSeriesToolbar on _EpubSeriesDetailState {
  AppBar _detailAppBar(EpubBookGroup group, AppLocalizations l10n) {
    final books = group.books;
    final selectedCount = books
        .where((book) => _selectedBookIds.contains(book.id))
        .length;
    final allSelected = books.isNotEmpty && selectedCount == books.length;
    return AppBar(
      leading: AppBackButton.implied(context),
      title: Text(
        _manageVolumes
            ? l10n.selectedCount(selectedCount, l10n.novelVolumeUnit)
            : group.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        if (!_manageVolumes) ...[
          _EpubBookmarkButton(books: books, enabled: !_busy),
          IconButton(
            tooltip: l10n.novelManageVolumes,
            onPressed: _busy ? null : _startSelection,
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
                : () => _setAllSelected(books, !allSelected),
            icon: Icon(allSelected ? AppGlyph.deselect : AppGlyph.selectAll),
          ),
          IconButton(
            tooltip: l10n.epubDetachVolumes,
            onPressed:
                _busy ||
                    selectedCount == 0 ||
                    (books.length < 2 && !group.isManual)
                ? null
                : () => unawaited(_detachSelected(group)),
            icon: const Icon(AppGlyph.callSplitOutlined),
          ),
          IconButton(
            tooltip: l10n.deleteButton,
            color: InkTheme.maybeOf(context)?.danger,
            onPressed: _busy || selectedCount == 0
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
