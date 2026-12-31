import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';

/// 只替换返回图形，保留 BackButton 的语义、提示和返回行为。
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key});

  /// 非普通返回场景交回 AppBar 处理，避免在根页面或全屏对话框强加返回按钮。
  static Widget? implied(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! PageRoute ||
        route.fullscreenDialog ||
        !route.impliesAppBarDismissal) {
      return null;
    }
    return const AppBackButton();
  }

  @override
  Widget build(BuildContext context) {
    return ActionIconTheme(
      data: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(AppGlyph.back),
      ),
      child: const BackButton(),
    );
  }
}
