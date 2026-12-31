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
    return Semantics(
      label: AppLocalizations.of(context)!.loadingInProgress,
      child: ConstrainedBox(
        constraints: widget._image
            ? const BoxConstraints.tightFor(
                width: AppIconSize.display,
                height: AppIconSize.display,
              )
            : ProgressIndicatorTheme.of(context).constraints ??
                  const BoxConstraints.tightFor(width: 48, height: 48),
        child: AspectRatio(
          aspectRatio: 1,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: InkLoadingPainter(
                _scene,
                _controller,
                ink: widget.color ?? colors.onSurface,
                paper: widget.backgroundColor ?? colors.surface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
