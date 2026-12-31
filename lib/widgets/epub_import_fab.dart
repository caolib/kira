import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_typography.dart';
import 'fab_frame.dart';

class EpubImportFab extends StatelessWidget {
  const EpubImportFab({
    super.key,
    required this.onPressed,
    this.importing = false,
  });

  static const bottomSlack = 88.0;

  final VoidCallback? onPressed;
  final bool importing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return FabFrame(
      child: FloatingActionButton.extended(
        heroTag: 'epub_import',
        onPressed: onPressed,
        tooltip: importing ? l10n.epubImporting : l10n.epubImportBook,
        icon: importing
            ? SizedBox.square(
                dimension: AppIconSize.lg,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: theme.floatingActionButtonTheme.foregroundColor,
                ),
              )
            : const Icon(AppGlyph.importBooks, size: AppIconSize.lg),
        label: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width / 2,
          ),
          child: Text(
            l10n.epubImportBook,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.themedFabLabel(theme),
          ),
        ),
      ),
    );
  }
}
