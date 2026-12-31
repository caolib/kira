import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';

/// Decorative cover marker; the enclosing card owns selection semantics.
class CoverSelectionBadge extends StatelessWidget {
  const CoverSelectionBadge({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.inverseSurface,
          shape: BoxShape.circle,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Icon(
            selected ? AppGlyph.check : AppGlyph.circle,
            size: AppIconSize.sm,
            color: selected ? colors.onPrimary : colors.onInverseSurface,
          ),
        ),
      ),
    );
  }
}
