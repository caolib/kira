part of '../bookshelf_page.dart';

extension _BookshelfToolbar on _BookshelfPageState {
  void _setOrdering(BuildContext context, String ordering) {
    Navigator.pop(context);
    if (ordering == _ordering) {
      unawaited(_load(silent: true, force: true));
      return;
    }
    // 排序和换号统一由 _onUserChanged 淘汰旧请求。
    unawaited(_user.setBookshelfOrdering(ordering));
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
                  BookshelfFilterButton(
                    showUpdateOnly: _showUpdateOnly,
                    showUnread: _showUnread,
                    onUpdateOnlyChanged: _setShowUpdateOnly,
                    onUnreadChanged: _setShowUnread,
                    onOpenRefreshSettings: () =>
                        showBookshelfRefreshSheet(context, _user),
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
    showAppSheet<void>(
      context,
      title: l10n.sortMethod,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
