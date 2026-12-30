import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';

/// 在主开关与细调项原有的间距内画线，随细调项一起收起。
class ReaderSettingsDivider extends StatelessWidget {
  const ReaderSettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    if (InkTheme.maybeOf(context) == null) {
      return const SizedBox(height: AppSpacing.sm);
    }
    return Divider(
      height: AppSpacing.sm,
      thickness: 1,
      color: Theme.of(context).dividerColor,
    );
  }
}

/// 漫画与看图面板的细调标题。窄屏大字时允许数值移到下一行。
class ReaderSettingsControlLabel extends StatelessWidget {
  const ReaderSettingsControlLabel({
    super.key,
    required this.title,
    this.valueText,
  });

  final String title;
  final String? valueText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = InkTheme.maybeOf(context);
    final tt = theme.textTheme;
    final label = Text(
      title,
      style: ink == null ? tt.bodyMedium : tt.titleSmall,
    );
    final value = valueText;
    if (value == null) return label;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        label,
        Text(
          value,
          style: (ink == null ? tt.bodySmall : tt.labelLarge)?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
