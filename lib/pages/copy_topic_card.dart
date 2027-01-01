import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// 专题列表卡片、详情头部及其骨架共用的封面和正文布局。
class CopyTopicCardFrame extends StatelessWidget {
  const CopyTopicCardFrame({
    super.key,
    required this.cover,
    required this.child,
    this.onTap,
  });

  final Widget cover;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 3.72, child: cover),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            10,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: child,
        ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class CopyTopicSkeleton extends StatelessWidget {
  const CopyTopicSkeleton.list({super.key})
    : _titleHeight = 16,
      _gap = AppSpacing.xs,
      _periodWidth = 0.28,
      _periodHeight = 13;

  const CopyTopicSkeleton.header({super.key})
    : _titleHeight = 18,
      _gap = AppSpacing.sm,
      _periodWidth = 0.32,
      _periodHeight = 14;

  final double _titleHeight;
  final double _gap;
  final double _periodWidth;
  final double _periodHeight;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget line(double widthFactor, double height) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: SizedBox(
        height: height,
        child: ColoredBox(color: color),
      ),
    );

    return CopyTopicCardFrame(
      cover: ColoredBox(color: color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(0.72, _titleHeight),
          SizedBox(height: _gap),
          line(_periodWidth, _periodHeight),
        ],
      ),
    );
  }
}
