part of '../chapter_comments_sheet.dart';

double _measureTextWidth(
  String text,
  TextStyle? style,
  TextScaler textScaler,
  double maxWidth,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);
  return painter.size.width;
}

double _estimateMergedCountTagWidth(
  BuildContext context,
  int count,
  double maxWidth, {
  required bool compact,
}) {
  final textTheme = Theme.of(context).textTheme;
  final textScaler = MediaQuery.textScalerOf(context);
  final isHot = _isHotMergedComment(count);
  final label = _formatMergedCount(count);
  final labelWidth = _measureTextWidth(
    label,
    textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
    textScaler,
    maxWidth,
  );
  final minWidth = _mergedCountTagMinWidth(compact: compact, isHot: isHot);
  final horizontalPadding = _mergedCountTagHorizontalPadding(compact: compact);
  final iconWidth = isHot ? _hotCommentTagIconSize(compact: compact) + 4 : 0.0;
  final intrinsicWidth = labelWidth + horizontalPadding + iconWidth;
  return intrinsicWidth < minWidth ? minWidth : intrinsicWidth;
}

String _formatMergedCount(int count) => '$count';

bool _shouldShowMergedCountTag(int count) => count > 1;

bool _isHotMergedComment(int count) => count >= 10;

const _commentCardCornerRadius = 10.0;

/// 评论卡片底色。
///
/// 评论区容器是 [ColorScheme.surfaceContainerLow]（也是弹层底色），卡片必须
/// 比它亮一档，否则卡片和容器糊成一片、看不出层次。[surfaceContainerHigh]
/// 正好高两档：亮色 T92（比全局卡片 surfaceBright T98 稍低，长列表不刺眼），
/// 暗色 T17（比容器 T10 明显亮）。亮暗共用同一令牌，无需按亮度分支。
Color _commentCardColor(ColorScheme cs) => cs.surfaceContainerHigh;

/// 卡片内部的次级色块（头像底衬、图片占位等）：再亮一档，从卡片底上浮起。
Color _commentCardInsetColor(ColorScheme cs) => cs.surfaceContainerHighest;

double _hotCommentTagIconSize({required bool compact}) => compact ? 14.0 : 16.0;

double _mergedCountTagMinWidth({required bool compact, required bool isHot}) {
  if (!isHot) return compact ? 24.0 : 28.0;
  return compact ? 34.0 : 40.0;
}

double _mergedCountTagHorizontalPadding({required bool compact}) =>
    compact ? 12.0 : 16.0;

double _avatarStackWidth(
  int count, {
  required double avatarSize,
  required double overlap,
}) {
  if (count <= 0) return avatarSize;
  return avatarSize + (count - 1) * (avatarSize - overlap);
}

double _avatarInset(double avatarSize) => avatarSize <= 22 ? 1.5 : 2;
