import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/cover_brightness_filter.dart';
import 'cover_image.dart';
import 'ink_panel_screen.dart';

/// 漫画、轻小说共用。封面和 Hero 仍由页面持有，横幅只绘制同一封面的局部。
class BookDetailHeader extends StatelessWidget {
  const BookDetailHeader({
    super.key,
    required this.coverUrl,
    required this.cover,
    required this.info,
  });

  final String coverUrl;
  final Widget cover;
  final Widget info;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cover,
          const SizedBox(width: AppSpacing.lg),
          Expanded(child: info),
        ],
      );
    }

    final jacket = Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs, top: AppSpacing.md),
      child: cover,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 在 120 宽的封面旁至少留出六个标题字的宽度。
        final titleSize = MediaQuery.textScalerOf(context).scale(22);
        final stacked = constraints.maxWidth < 140 + 6 * titleSize;
        final bandHeight = stacked ? 148.0 : 64.0;
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: bandHeight,
              child: _CoverPanel(coverUrl: coverUrl, ink: ink),
            ),
            if (stacked)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  jacket,
                  const SizedBox(height: AppSpacing.md),
                  info,
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  jacket,
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: bandHeight + AppSpacing.sm),
                      child: info,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _CoverPanel extends StatelessWidget {
  const _CoverPanel({required this.coverUrl, required this.ink});

  final String coverUrl;
  final InkTheme ink;

  // 黑白印刷效果，稍微拉开明暗。暗色封面亮度在灰度转换之后应用。
  static const _print = ColorFilter.matrix(<double>[
    .25,
    .84,
    .09,
    0,
    -23,
    .25,
    .84,
    .09,
    0,
    -23,
    .25,
    .84,
    .09,
    0,
    -23,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: ink.paper,
            border: Border.all(color: ink.border, width: 2),
          ),
          child: CustomPaint(
            foregroundPainter: InkPanelScreen(ink.ink),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (coverUrl.isNotEmpty)
                  Positioned.fill(
                    left: 108,
                    child: CoverBrightnessFilter(
                      child: ColorFiltered(
                        colorFilter: _print,
                        child: CoverImage(
                          url: coverUrl,
                          placeholder: const SizedBox.expand(),
                          errorWidget: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: -40,
                  width: 184,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.skewX(-.32),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ink.paper,
                        border: Border(
                          right: BorderSide(color: ink.border, width: 3),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
