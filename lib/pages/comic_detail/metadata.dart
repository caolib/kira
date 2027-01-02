import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../../models/comic.dart' hide Theme;
import '../../routing/route_contracts.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../utils/time_format.dart';
import '../../utils/toast.dart';
import '../../widgets/comic_info_chips.dart';

/// 线上和下载详情共用一行热度和更新时间，只有一项时不保留另一项的空位。
Widget? buildComicDetailStats(BuildContext context, Comic comic) {
  final updated = comic.datetimeUpdated?.trim() ?? '';
  final hasHeat = comic.popular > 0;
  if (!hasHeat && updated.isEmpty) return null;
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final style = theme.textTheme.labelSmall?.copyWith(
    color: cs.onSurfaceVariant,
  );
  Widget label(String text) => Flexible(
    child: Tooltip(
      message: text,
      child: Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
  return Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasHeat) ...[
          Icon(AppGlyph.heat, size: 14, color: cs.primary),
          const SizedBox(width: AppSpacing.xs),
          label(formatPopularCount(context, comic.popular)),
        ],
        if (updated.isNotEmpty) ...[
          if (hasHeat) const SizedBox(width: AppSpacing.sm),
          Icon(AppGlyph.updated, size: 14, color: cs.onSurfaceVariant),
          const SizedBox(width: AppSpacing.xs),
          label(TimeFormat.relativeOf(updated, AppLocalizations.of(context)!)),
        ],
      ],
    ),
  );
}

/// 在线和下载详情共用原页面上下文；两种来源对 status / region 的 display 解码不同。
Widget? buildComicDetailChips(
  BuildContext context,
  Comic comic,
  ColorScheme cs, {
  required String Function(Map<String, dynamic>) displayLabel,
}) {
  void openWorks(String pathWord, String name, {required bool byAuthor}) {
    final path = pathWord.trim();
    if (path.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      showToast(
        context,
        byAuthor
            ? l10n.comicDetailAuthorUnavailable
            : l10n.comicDetailThemeUnavailable,
        isError: true,
      );
      return;
    }

    final trimmed = name.trim();
    final title = trimmed.isEmpty ? path : trimmed;
    context.pushNamed(
      AppRoutes.ranking,
      extra: byAuthor
          ? RankingExtra(authorPathWord: path, authorName: title)
          : RankingExtra(themePathWord: path, themeName: title),
    );
  }

  final chips = <Widget>[
    for (final author in comic.authors)
      if (author.name.trim().isNotEmpty)
        AuthorChip(
          author: author,
          onTap: () => openWorks(author.pathWord, author.name, byAuthor: true),
        ),
    if (comic.status case final status?)
      InfoChip(
        icon: AppGlyph.recent,
        label: displayLabel(status),
        color: cs.primaryContainer,
        textColor: cs.onPrimaryContainer,
      ),
    if (comic.region case final region?)
      InfoChip(
        icon: AppGlyph.region,
        label: displayLabel(region),
        color: cs.secondaryContainer,
        textColor: cs.onSecondaryContainer,
      ),
    for (final theme in comic.themes)
      ThemeChip(
        theme: theme,
        onTap: () => openWorks(theme.pathWord, theme.name, byAuthor: false),
        color: cs.tertiaryContainer,
        textColor: cs.onTertiaryContainer,
      ),
  ];
  return chips.isEmpty
      ? null
      : Wrap(spacing: 6, runSpacing: 6, children: chips);
}
