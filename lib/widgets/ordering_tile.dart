import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';

/// 排序方式选择 sheet 的单行选项，漫画/小说书架共用。
class OrderingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const OrderingTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink != null) {
      final tt = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        child: Ink(
          decoration: selected
              ? BoxDecoration(
                  color: ink.paper,
                  border: Border.all(width: 2, color: ink.border),
                  boxShadow: [
                    BoxShadow(color: ink.shadow, offset: const Offset(3, 3)),
                  ],
                )
              : null,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
            ),
            leading: Icon(icon, color: ink.ink),
            title: Text(
              title,
              style: tt.titleSmall?.copyWith(
                color: ink.ink,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: tt.bodySmall?.copyWith(color: ink.secondary),
            ),
            trailing: selected ? Icon(AppGlyph.check, color: ink.ink) : null,
            selectedTileColor: Colors.transparent,
            selected: selected,
            onTap: onTap,
          ),
        ),
      );
    }
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: selected ? cs.primary : null),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: selected ? Icon(AppGlyph.check, color: cs.primary) : null,
      selected: selected,
      onTap: onTap,
    );
  }
}
