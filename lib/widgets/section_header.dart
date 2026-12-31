import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import 'ink_heading.dart';

/// Unified section header row: primary-tinted leading icon + bold title +
/// optional trailing affordance.
///
/// Home, search and reader-chrome sections used to each hand-roll this row
/// (icon 18 vs 20, title small vs medium). Keep one component so a section
/// reads identically everywhere.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.titleStyle,
    this.icon,
    this.onMore,
    this.trailing,
    this.onTap,
    this.tapEnabled = true,
  });

  final String title;
  final TextStyle? titleStyle;

  /// Leading icon — section headers always lead with a primary-tinted glyph.
  final IconData? icon;

  /// Convenience for the common "更多 ›" affordance.
  final VoidCallback? onMore;

  /// Custom trailing widget (e.g. a rotating expand arrow). Ignored when
  /// [onMore] is set.
  final Widget? trailing;

  /// Makes the whole row tappable (collapsible sections).
  final VoidCallback? onTap;

  /// Temporarily disables taps without shrinking the tappable row's layout.
  final bool tapEnabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ink = InkTheme.maybeOf(context);
    final action = onMore == null
        ? trailing
        : TextButton(
            onPressed: onMore,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.moreButton),
                const Icon(AppGlyph.more, size: AppIconSize.md),
              ],
            ),
          );

    return InkWell(
      onTap: tapEnabled ? onTap : null,
      borderRadius: ink == null ? AppRadius.xsR : BorderRadius.zero,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: onTap == null ? 0 : 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: ink != null
              ? InkHeading(
                  title: title,
                  // Counts in a title can change when a shelf is refreshed.
                  slot:
                      '${ModalRoute.settingsOf(context)?.name}/section/${icon?.codePoint ?? title}',
                  icon: icon,
                  titleStyle: titleStyle,
                  trailing: action,
                )
              : Row(
                  children: [
                    if (icon case final icon?) ...[
                      Icon(icon, size: AppIconSize.lg, color: cs.primary),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            titleStyle ??
                            tt.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    ?action,
                  ],
                ),
        ),
      ),
    );
  }
}
