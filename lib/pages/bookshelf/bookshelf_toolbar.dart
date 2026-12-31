import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/api_ordering.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/ink_illustration.dart';
import '../../widgets/ink_sort_button.dart';
import '../../widgets/ordering_tile.dart';

/// 两类在线书架共用布局，筛选状态、排序持久化及刷新仍由各自页面负责。
class BookshelfToolbar extends StatelessWidget implements PreferredSizeWidget {
  BookshelfToolbar({
    super.key,
    required BuildContext context,
    required this.horizontalPadding,
    required this.filter,
    required this.cacheLabel,
    required this.ordering,
    required this.onOrderingChanged,
    required this.novel,
  }) : preferredSize = Size.fromHeight(_height(context));

  final double horizontalPadding;
  final Widget filter;
  final String cacheLabel;
  final String ordering;
  final ValueChanged<String> onOrderingChanged;
  final bool novel;

  @override
  final Size preferredSize;

  // SliverAppBar 先读 preferredSize，再布局按钮。大字号时为文字和控件内边距留足空间。
  static double _height(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaled = MediaQuery.textScalerOf(
      context,
    ).scale(style?.fontSize ?? 14);
    final line = scaled * (style?.height ?? 1.5);
    final height = math.max(
      kMinInteractiveDimension,
      line.ceilToDouble() + AppSpacing.xl,
    );
    return AppSpacing.xs + height + AppSpacing.sm;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ink = InkTheme.maybeOf(context);
    final label = switch (ordering) {
      ApiOrdering.datetimeUpdated => l10n.sortByUpdate,
      ApiOrdering.datetimeModifier => l10n.sortByFavorite,
      ApiOrdering.datetimeBrowse => l10n.sortByRead,
      _ => novel ? l10n.sortByFavorite : l10n.sortLabel,
    };
    final filters = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          filter,
          if (cacheLabel.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              cacheLabel,
              maxLines: 1,
              style: theme.textTheme.bodySmall?.copyWith(
                color: ink?.secondary ?? theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        AppSpacing.xs,
        horizontalPadding,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: ink == null
                ? filters
                : LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        // 筛选和时间先占满所需宽度，超出后仍可横滚。
                        ConstrainedBox(
                          constraints: constraints.loosen(),
                          child: filters,
                        ),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: InkIllustration(
                              slot: novel
                                  ? 'bookshelf.novel.toolbar'
                                  : 'bookshelf.comic.toolbar',
                              width: 44,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(width: AppSpacing.sm),
          InkSortButton(
            label: label,
            onPressed: () => _showOrderingSheet(context),
          ),
        ],
      ),
    );
  }

  void _showOrderingSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    void select(String value) {
      Navigator.pop(context);
      onOrderingChanged(value);
    }

    showAppSheet<void>(
      context,
      title: l10n.sortMethod,
      closeIcon: AppGlyph.close,
      illustrationSlot: novel ? 'bookshelf.novel.sort' : 'bookshelf.comic.sort',
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OrderingTile(
              icon: AppGlyph.updated,
              title: l10n.sortByUpdateTime,
              subtitle: l10n.sortByUpdateTimeDesc(
                novel ? l10n.novelTitle : l10n.comicLabel,
              ),
              selected: ordering == ApiOrdering.datetimeUpdated,
              onTap: () => select(ApiOrdering.datetimeUpdated),
            ),
            OrderingTile(
              icon: AppGlyph.heart,
              title: l10n.sortByFavoriteTime,
              subtitle: l10n.sortByFavoriteTimeDesc,
              selected: ordering == ApiOrdering.datetimeModifier,
              onTap: () => select(ApiOrdering.datetimeModifier),
            ),
            OrderingTile(
              icon: AppGlyph.browsed,
              title: l10n.sortByBrowseTime,
              subtitle: l10n.sortByBrowseTimeDesc,
              selected: ordering == ApiOrdering.datetimeBrowse,
              onTap: () => select(ApiOrdering.datetimeBrowse),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
