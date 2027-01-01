import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../../models/comic.dart' hide Theme;
import '../../routing/route_contracts.dart';
import '../../theme/app_glyph.dart';
import '../../utils/toast.dart';
import '../../widgets/comic_info_chips.dart';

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
