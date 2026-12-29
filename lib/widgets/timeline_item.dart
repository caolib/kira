import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// 用右侧内容决定行高，左侧连线随内容伸缩。节点默认居中，也可对齐首行。
class TimelineItem extends StatelessWidget {
  const TimelineItem({
    super.key,
    required this.first,
    required this.last,
    required this.marker,
    required this.child,
    this.markerTop,
    this.railWidth = 32,
  });

  final bool first;
  final bool last;
  final Widget marker;
  final Widget child;
  final double? markerTop;
  final double railWidth;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(
      context,
    ).colorScheme.outlineVariant.withValues(alpha: 0.7);
    Widget line(bool visible) =>
        Container(width: 2, color: visible ? color : Colors.transparent);
    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          width: railWidth,
          top: 0,
          bottom: 0,
          child: Column(
            children: [
              if (markerTop case final top?)
                SizedBox(height: top, child: line(!first))
              else
                Expanded(child: line(!first)),
              marker,
              Expanded(child: line(!last)),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(start: railWidth + AppSpacing.sm),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ],
    );
  }
}
