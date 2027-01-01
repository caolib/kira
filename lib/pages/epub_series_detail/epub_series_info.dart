part of '../epub_series_detail_page.dart';

extension _EpubSeriesInfo on _EpubSeriesDetailState {
  List<Widget> _infoSlivers(EpubBookGroup group, AppLocalizations l10n) {
    final books = group.books;
    final theme = Theme.of(context);
    final byline = epubGroupAuthor(group);
    final publishers = books
        .map((book) => book.publisher?.trim())
        .nonNulls
        .where((publisher) => publisher.isNotEmpty)
        .toSet();
    return [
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
      ?_descriptionSection(group, l10n),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
    ];
  }

  Widget? _descriptionSection(EpubBookGroup group, AppLocalizations l10n) {
    final descriptions = group.books
        .where((book) => book.description?.trim().isNotEmpty == true)
        .toList();
    final descriptionBook =
        descriptions
            .where((book) => book.id == _descriptionBookId)
            .firstOrNull ??
        descriptions.firstOrNull;
    if (descriptionBook == null) return null;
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
            if (group.books.length > 1) ...[
              SectionHeader(
                title: l10n.epubDescriptionTitle,
                icon: AppGlyph.subject,
                titleStyle: tt.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                trailing: _descriptionSource(
                  descriptionBook,
                  descriptions,
                  group,
                  l10n,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            _EpubBookBrief(
              key: ValueKey('epub-description-${descriptionBook.id}'),
              text: descriptionBook.description!.trim(),
              autoExpanded: comicDetailUsesTwoPane(MediaQuery.sizeOf(context)),
            ),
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
    final labelText = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.meta(
        theme.textTheme,
      )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
    if (descriptions.length == 1) {
      return Flexible(
        flex: 2,
        child: Semantics(
          label: l10n.epubVolumeDescription(label),
          excludeSemantics: true,
          child: labelText,
        ),
      );
    }
    return Flexible(
      flex: 2,
      child: PopupMenuButton<String>(
        tooltip: l10n.epubSelectDescriptionVolume,
        initialValue: book.id,
        position: PopupMenuPosition.under,
        onSelected: _selectDescription,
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
                Flexible(child: labelText),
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
