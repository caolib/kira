import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/reader_settings.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_icon_sizes.dart';
import '../../widgets/chapter_list_action_style.dart';

Widget buildComicAutoLocateButton(
  ReaderSettings settings,
  ColorScheme cs, {
  required VoidCallback? onPressed,
  Key? buttonKey,
}) => ListenableBuilder(
  listenable: settings,
  builder: (context, _) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = settings.autoLocateLastReadChapter;
    return Tooltip(
      message: enabled
          ? l10n.comicDetailDisableAutoLocate
          : l10n.comicDetailEnableAutoLocate,
      child: Semantics(
        toggled: enabled,
        child: FilledButton.tonal(
          key: buttonKey,
          onPressed: onPressed,
          style: chapterListActionStyle(cs, active: enabled),
          child: Icon(
            enabled ? AppGlyph.locate : AppGlyph.locateOff,
            size: AppIconSize.lg,
          ),
        ),
      ),
    );
  },
);
