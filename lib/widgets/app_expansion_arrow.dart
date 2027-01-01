import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../utils/adaptive_motion.dart';

/// 放在 ExpansionTile.trailing，直接跟随所在分组的展开状态。
class AppExpansionArrow extends StatelessWidget {
  const AppExpansionArrow({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ExpansibleController.of(context);
    return ListenableBuilder(
      listenable: controller,
      child: const Icon(AppGlyph.expand),
      builder: (context, child) => AnimatedRotation(
        turns: controller.isExpanded ? 0.5 : 0,
        duration: adaptiveDuration(context, const Duration(milliseconds: 200)),
        curve: Curves.easeIn,
        child: child,
      ),
    );
  }
}
