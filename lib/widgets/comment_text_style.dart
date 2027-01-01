import 'package:flutter/material.dart';

import '../theme/app_typography.dart';

TextStyle? buildCommentUserStyle(
  TextTheme textTheme,
  ColorScheme colorScheme, {
  required bool compact,
}) {
  final metaColor = colorScheme.onSurfaceVariant.withValues(
    alpha: compact ? 0.72 : 0.78,
  );
  return (compact ? textTheme.labelSmall : textTheme.labelMedium)?.copyWith(
    color: metaColor,
    fontWeight: FontWeight.w500,
  );
}

TextStyle? buildCommentTimeStyle(TextTheme textTheme, ColorScheme colorScheme) {
  return textTheme.labelSmall?.copyWith(
    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
    fontWeight: FontWeight.w400,
  );
}

TextStyle? buildCommentBodyStyle(TextTheme textTheme, {required bool compact}) {
  final baseStyle = compact
      ? textTheme.bodyMedium
      : (textTheme.bodyLarge ?? textTheme.bodyMedium);
  final defaultFontSize = defaultCommentFontSizePx(textTheme, compact: compact);

  return baseStyle?.copyWith(
        fontSize: defaultFontSize,
        height: compact ? 1.35 : 1.55,
        fontWeight: FontWeight.w500,
      ) ??
      TextStyle(
        fontSize: defaultFontSize,
        height: compact ? 1.35 : 1.55,
        fontWeight: FontWeight.w500,
      );
}

double defaultCommentFontSizePx(TextTheme textTheme, {required bool compact}) {
  final baseStyle = compact
      ? textTheme.bodyMedium
      : (textTheme.bodyLarge ?? textTheme.bodyMedium);
  final fontSize = baseStyle?.fontSize;
  return fontSize != null && fontSize >= 16 ? fontSize : 16.0;
}

/// 评论字体缩放作用域：把评论字体设置套到子树 [MediaQuery] 的文字缩放上，
/// 使用户名、时间、AI 总结等所有评论内容文本跟随设置缩放，
/// 而不只是评论正文样式。
class CommentFontScaler extends StatelessWidget {
  final double scale;
  final Widget child;

  const CommentFontScaler({
    super.key,
    required this.scale,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mediaQuery.copyWith(
        textScaler: AppTypography.composeTextScaler(
          mediaQuery.textScaler,
          scale,
        ),
      ),
      child: child,
    );
  }
}
