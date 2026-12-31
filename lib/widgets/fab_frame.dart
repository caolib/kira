import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/ink_theme.dart';

/// 墨线 FAB 的实影画在按钮外，不改变布局、点击区域或 Hero。
class FabFrame extends StatelessWidget {
  const FabFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink == null) return child;
    return DecoratedBox(
      decoration: BoxDecoration(boxShadow: AppShadows.hard(ink)),
      child: child,
    );
  }
}

/// 回顶、评论等工具栏的紧凑按钮沿用 FAB 外观，保留原来的尺寸和非墨线配色。
Widget floatingToolbarButton(
  BuildContext context, {
  Key? key,
  required VoidCallback? onPressed,
  required Icon icon,
  Widget? label,
  String? tooltip,
  double size = 52,
  Color? backgroundColor,
  Color? foregroundColor,
}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final fab = theme.floatingActionButtonTheme;
  final ink = InkTheme.maybeOf(context);
  final dimensions = label == null ? Size.square(size) : Size.fromHeight(size);
  final style = FilledButton.styleFrom(
    backgroundColor: ink?.paper ?? backgroundColor ?? colors.secondaryContainer,
    foregroundColor: ink?.ink ?? foregroundColor ?? colors.onSecondaryContainer,
    // 禁用时仍用不透明纸底，避免背后的实影透进按钮。
    disabledBackgroundColor: ink?.paper,
    disabledForegroundColor: ink?.secondary,
    elevation: ink == null ? 6 : 0,
    shadowColor: ink == null
        ? AppShadows.floatingTint(0.22)
        : Colors.transparent,
    textStyle: ink == null ? null : fab.extendedTextStyle,
    shape: ink?.fabShape ?? RoundedRectangleBorder(borderRadius: AppRadius.smR),
    minimumSize: label == null ? dimensions : Size(0, size),
    maximumSize: dimensions,
    fixedSize: dimensions,
    padding: label == null
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 14),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  final button = FabFrame(
    child: label == null
        ? FilledButton(
            key: key,
            style: style,
            onPressed: onPressed,
            child: icon,
          )
        : FilledButton.icon(
            key: key,
            style: style,
            onPressed: onPressed,
            icon: icon,
            label: label,
          ),
  );
  return tooltip == null ? button : Tooltip(message: tooltip, child: button);
}
