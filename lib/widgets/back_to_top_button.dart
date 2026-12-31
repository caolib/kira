import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import 'fab_frame.dart';

/// 右下角悬浮「回到顶部」按钮。
///
/// 方形 FilledButton：primaryContainer 底 + 零内边距固定 48px，
/// 保证正方形且图标居中。书架、搜索、推荐/榜单等列表页共用。
class BackToTopButton extends StatelessWidget {
  final VoidCallback onPressed;

  final String? tooltip;

  const BackToTopButton({super.key, required this.onPressed, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return floatingToolbarButton(
      context,
      size: 48,
      backgroundColor: cs.primaryContainer,
      foregroundColor: cs.onPrimaryContainer,
      onPressed: onPressed,
      tooltip: tooltip,
      icon: const Icon(AppGlyph.ascending),
    );
  }
}
