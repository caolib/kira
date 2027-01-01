import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/reader_chrome.dart';
import '../utils/adaptive_motion.dart';
import 'app_loading_indicator/ink_loading_painter.dart';

/// 全主题共用的漫画加载动画，默认沿用所在表面的前景与底色。
class AppLoadingIndicator extends StatefulWidget {
  const AppLoadingIndicator({super.key, this.color, this.backgroundColor})
    : _image = false;

  /// 漫画和插图的占位画布固定为黑色，放大动画，不改变图片预留空间。
  const AppLoadingIndicator.image({
    super.key,
    this.color = ReaderChrome.onSurface,
  }) : backgroundColor = ReaderChrome.surface,
       _image = true;

  final Color? color;
  final Color? backgroundColor;
  final bool _image;

  @override
  State<AppLoadingIndicator> createState() => _AppLoadingIndicatorState();
}

class _AppLoadingIndicatorState extends State<AppLoadingIndicator>
    with SingleTickerProviderStateMixin {
  static final _random = Random();
  static InkLoadingScene? _previous;

  static InkLoadingScene _drawScene() {
    final choices = InkLoadingScene.values
        .where((s) => s != _previous)
        .toList();
    return _previous = choices[_random.nextInt(choices.length)];
  }

  // 只在挂载时抽取。换色、切换减少动画和父级重建都不消耗下一次选择。
  final _scene = _drawScene();
  late final _controller = AnimationController(
    vsync: this,
    duration: _scene.duration,
    // 从试映的首帧开始，短暂加载也能看见分镜里的眼睛。
    value: 370 / _scene.duration.inMilliseconds,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (prefersReducedMotion(context)) {
      // 设置 value 也会停止正在运行的 ticker。
      _controller.value = _scene.stillFrame;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final themeConstraints = widget._image
        ? null
        : ProgressIndicatorTheme.of(context).constraints;
    final painting = RepaintBoundary(
      child: CustomPaint(
        painter: InkLoadingPainter(
          _scene,
          _controller,
          ink: widget.color ?? colors.onSurface,
          paper: widget.backgroundColor ?? colors.surface,
        ),
      ),
    );
    return Semantics(
      label: AppLocalizations.of(context)!.loadingInProgress,
      child: themeConstraints != null
          ? ConstrainedBox(
              constraints: themeConstraints,
              child: AspectRatio(aspectRatio: 1, child: painting),
            )
          : Center(
              widthFactor: 1,
              heightFactor: 1,
              child: CustomSingleChildLayout(
                delegate: _LoadingLayout(widget._image),
                child: painting,
              ),
            ),
    );
  }
}

/// 根据占位区域而非屏幕取短边。用布局代理支持 SliverFillRemaining 的固有尺寸测量。
class _LoadingLayout extends SingleChildLayoutDelegate {
  const _LoadingLayout(this.image);

  final bool image;

  @override
  Size getSize(BoxConstraints constraints) {
    final available = constraints.biggest;
    final shortSide = available.shortestSide;
    // 列表和 Column 的主轴无界，不能把整行宽度当作可用留白。
    final side = !available.isFinite
        ? AppIconSize.display
        : image
        ? (shortSide * .30).clamp(AppIconSize.display, 128.0)
        : (shortSide * .25).clamp(AppIconSize.empty, 112.0);
    return Size.square(min(shortSide, side));
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(getSize(constraints));

  @override
  bool shouldRelayout(_LoadingLayout oldDelegate) => image != oldDelegate.image;
}
