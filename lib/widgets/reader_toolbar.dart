import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../theme/reader_chrome.dart';
import 'ink_heading.dart';

/// 仅在操作栏内恢复漫绘主题，墨线画在栏内，不占用安全区或改变阅读视口。
class ReaderToolbar extends StatelessWidget {
  const ReaderToolbar({
    super.key,
    required this.style,
    required this.child,
    this.top = false,
  });

  final ReaderToolbarStyle style;
  final Widget child;
  final bool top;

  @override
  Widget build(BuildContext context) {
    final ink = style.ink;
    if (ink == null) return ColoredBox(color: style.surface, child: child);
    final line = BorderSide(color: ink.border, width: 2);
    return Theme(
      data: style.theme,
      child: Material(
        color: ink.paper,
        shape: top ? Border(bottom: line) : Border(top: line),
        child: child,
      ),
    );
  }
}

/// 章标只用标题的剩余空间，长书名仍单行省略，不挤占左右按钮。
class ReaderToolbarTitle extends StatelessWidget {
  const ReaderToolbarTitle(this.title, {super.key, required this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (InkTheme.maybeOf(context) == null) {
      return Text(
        title,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxHeight: kToolbarHeight - AppSpacing.sm,
        ),
        child: InkStamp(title: title, titleStyle: style),
      ),
    );
  }
}
