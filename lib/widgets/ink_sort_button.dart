import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';

/// 两类书架共用的排序入口。只倾斜可见按钮，保留矩形触控范围。
class InkSortButton extends StatelessWidget {
  const InkSortButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(AppGlyph.sort, size: AppIconSize.md);
    final ink = InkTheme.maybeOf(context);
    if (ink == null) {
      return ActionChip(avatar: icon, label: Text(label), onPressed: onPressed);
    }

    return TextButton(
      onPressed: onPressed,
      clipBehavior: Clip.none,
      style:
          TextButton.styleFrom(
            foregroundColor: ink.ink,
            minimumSize: const Size.square(kMinInteractiveDimension),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            visualDensity: VisualDensity.standard,
            shape: const RoundedRectangleBorder(),
          ).copyWith(
            foregroundBuilder: (context, states, child) {
              final pressed = states.contains(WidgetState.pressed);
              const offset = Offset(2.5, 2.5);
              return Transform.translate(
                offset: pressed ? offset : Offset.zero,
                child: Transform(
                  transform: Matrix4.skewX(-11 * math.pi / 180),
                  alignment: Alignment.center,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink.paper,
                      border: Border.all(color: ink.border, width: 2),
                      boxShadow: pressed
                          ? null
                          : [BoxShadow(color: ink.shadow, offset: offset)],
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 32),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: ink.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
