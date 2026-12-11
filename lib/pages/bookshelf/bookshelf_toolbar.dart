part of '../bookshelf_page.dart';

extension _BookshelfToolbar on _BookshelfPageState {
  void _setOrdering(BuildContext context, String ordering) {
    Navigator.pop(context);
    _setState(() => _ordering = ordering);
    _user.setBookshelfOrdering(ordering);
    _load(silent: true, force: true);
  }

  double _toolbarContentHeight(BuildContext context) {
    // top/bottom padding + chip 行。
    // FilterChip/ActionChip 在 M3 下实际约 40–48，预留一点防溢出。
    return 4.0 + 48.0 + 8.0;
  }

  Widget _buildToolbar(BuildContext context, double hp) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cacheLabel = _cacheTimeLabel;
    return Padding(
      padding: EdgeInsets.fromLTRB(hp, 4, hp, 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: Text(l10n.hasUpdate),
                    selected: _showUpdateOnly,
                    showCheckmark: false,
                    onSelected: _setShowUpdateOnly,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilterChip(
                    label: Text(l10n.unread),
                    selected: _showUnread,
                    showCheckmark: false,
                    onSelected: _setShowUnread,
                  ),
                  if (cacheLabel.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      cacheLabel,
                      maxLines: 1,
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ActionChip(
            avatar: const Icon(Icons.swap_vert, size: AppIconSize.md),
            label: Text(_BookshelfPageState._orderingLabel(l10n, _ordering)),
            onPressed: () => _showOrderingSheet(context),
          ),
        ],
      ),
    );
  }

  void _showOrderingSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(l10n.sortMethod, style: tt.titleMedium),
            ),
            OrderingTile(
              icon: Icons.update,
              title: l10n.sortByUpdateTime,
              subtitle: l10n.sortByUpdateTimeDesc(l10n.comicLabel),
              selected: _ordering == ApiOrdering.datetimeUpdated,
              onTap: () => _setOrdering(context, ApiOrdering.datetimeUpdated),
            ),
            OrderingTile(
              icon: Icons.favorite_border,
              title: l10n.sortByFavoriteTime,
              subtitle: l10n.sortByFavoriteTimeDesc,
              selected: _ordering == ApiOrdering.datetimeModifier,
              onTap: () => _setOrdering(context, ApiOrdering.datetimeModifier),
            ),
            OrderingTile(
              icon: Icons.history,
              title: l10n.sortByBrowseTime,
              subtitle: l10n.sortByBrowseTimeDesc,
              selected: _ordering == ApiOrdering.datetimeBrowse,
              onTap: () => _setOrdering(context, ApiOrdering.datetimeBrowse),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
