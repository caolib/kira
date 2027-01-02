import 'package:flutter/material.dart';

import '../theme/app_radius.dart';

/// Low-emphasis outlines for compact controls throughout the app.
Color controlOutlineColor(ColorScheme cs) => cs.outlineVariant;

/// Shared by manga and novel catalogue actions; keep their chrome identical.
ButtonStyle chapterListActionStyle(
  BuildContext context, {
  bool active = false,
}) {
  final cs = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    fixedSize: const Size(38, 38),
    minimumSize: const Size(38, 38),
    maximumSize: const Size(38, 38),
    padding: EdgeInsets.zero,
    backgroundColor: active ? cs.primaryContainer : cs.surfaceContainerHigh,
    foregroundColor: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
    shape: RoundedRectangleBorder(
      borderRadius: AppRadius.resolve(context, AppRadius.mdR),
    ),
    side: active
        ? BorderSide.none
        : BorderSide(color: controlOutlineColor(cs), width: 0.5),
    tapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
  );
}
