import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/back_to_top_button.dart';
import '../../widgets/branch_bottom_slack.dart';
import '../../widgets/nav_bar_inset.dart';

/// 结果列表末尾同时让开悬浮底栏和回顶按钮。
const searchTabBottomSlack = SliverToBoxAdapter(
  child: BranchBottomSlack(extra: 72),
);

/// 漫画与小说的固定搜索栏和结果区。焦点、返回处理和滚动监听仍由各页持有。
Widget buildSearchTabBody(
  BuildContext context, {
  required double horizontalPadding,
  required TextEditingController controller,
  required FocusNode focusNode,
  required String hintText,
  required ValueChanged<String> onSubmitted,
  required VoidCallback? onClear,
  required VoidCallback? onScrollToTop,
  required RefreshCallback onRefresh,
  required Widget child,
}) {
  return Stack(
    children: [
      Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: SearchBar(
              controller: controller,
              focusNode: focusNode,
              hintText: hintText,
              leading: const Padding(
                padding: EdgeInsets.only(left: AppSpacing.sm),
                child: Icon(AppGlyph.search),
              ),
              trailing: onClear == null
                  ? null
                  : [
                      IconButton(
                        icon: const Icon(AppGlyph.close),
                        tooltip: AppLocalizations.of(
                          context,
                        )!.searchClearTooltip,
                        onPressed: onClear,
                      ),
                    ],
              onSubmitted: onSubmitted,
            ),
          ),
          Expanded(
            child: RefreshIndicator(onRefresh: onRefresh, child: child),
          ),
        ],
      ),
      if (onScrollToTop != null)
        Positioned(
          right: AppSpacing.lg,
          bottom: AppSpacing.lg + NavBarInset.of(context),
          child: BackToTopButton(onPressed: onScrollToTop),
        ),
    ],
  );
}
